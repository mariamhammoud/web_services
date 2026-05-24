"""HTTP session helpers for WordPress end-to-end tests."""
from __future__ import annotations

import json
import os
import re
import ssl
import subprocess
import urllib.parse
import urllib.request
from http.cookiejar import CookieJar

from tests._integration_helpers import USER_AGENT, wordpress_site_url

E2E_USER_AGENT = "pytest/wordpress-e2e-check"


class WordPressSession:
    """Cookie-authenticated WordPress admin session."""

    def __init__(self, base_url: str | None = None, *, verify_ssl: bool = False) -> None:
        self.base_url = (base_url or wordpress_site_url()).rstrip("/")
        self.verify_ssl = verify_ssl
        self.cjar = CookieJar()
        context = None if verify_ssl else ssl._create_unverified_context()
        self.opener = urllib.request.build_opener(
            urllib.request.HTTPCookieProcessor(self.cjar),
            urllib.request.HTTPSHandler(context=context),
        )

    def request(
        self,
        url: str,
        *,
        data: bytes | None = None,
        method: str = "GET",
        headers: dict[str, str] | None = None,
    ) -> tuple[int, str, dict[str, str]]:
        req_headers = {"User-Agent": E2E_USER_AGENT}
        if headers:
            req_headers.update(headers)
        request = urllib.request.Request(url, data=data, method=method, headers=req_headers)
        try:
            with self.opener.open(request, timeout=20) as response:
                body = response.read().decode("utf-8", errors="replace")
                resp_headers = {k.lower(): v for k, v in response.headers.items()}
                return response.status, body, resp_headers
        except urllib.error.HTTPError as exc:
            body = exc.read().decode("utf-8", errors="replace")
            resp_headers = {k.lower(): v for k, v in exc.headers.items()} if exc.headers else {}
            return exc.code, body, resp_headers

    def has_auth_cookie(self) -> bool:
        for cookie in self.cjar:
            if cookie.name.startswith("wordpress_logged_in"):
                return True
        return False

    def login(self, username: str, password: str) -> None:
        login_url = f"{self.base_url}/wp-login.php"
        self.request(login_url)
        form = urllib.parse.urlencode(
            {
                "log": username,
                "pwd": password,
                "wp-submit": "Log In",
                "redirect_to": f"{self.base_url}/wp-admin/",
                "testcookie": "1",
            }
        ).encode()
        status, body, _ = self.request(
            login_url,
            data=form,
            method="POST",
            headers={"Content-Type": "application/x-www-form-urlencoded"},
        )
        if not self.has_auth_cookie():
            snippet = body[:300].replace("\n", " ")
            raise AssertionError(
                f"WordPress login failed for user {username!r} (HTTP {status}): {snippet}"
            )

    def get_rest_nonce(self) -> str:
        url = f"{self.base_url}/wp-admin/admin-ajax.php?action=rest-nonce"
        status, body, _ = self.request(url)
        nonce = body.strip()
        if status != 200 or not re.fullmatch(r"[a-f0-9]+", nonce):
            raise AssertionError(f"Unable to fetch REST nonce (HTTP {status}): {body[:120]!r}")
        return nonce

    def create_post(self, title: str, content: str, *, status: str = "publish") -> dict:
        nonce = self.get_rest_nonce()
        url = f"{self.base_url}/index.php?rest_route=/wp/v2/posts"
        payload = json.dumps({"title": title, "content": content, "status": status}).encode()
        http_status, body, _ = self.request(
            url,
            data=payload,
            method="POST",
            headers={"Content-Type": "application/json", "X-WP-Nonce": nonce},
        )
        if http_status not in {200, 201}:
            raise AssertionError(f"Create post failed with HTTP {http_status}: {body[:300]}")
        post = json.loads(body)
        if not isinstance(post, dict) or "id" not in post:
            raise AssertionError(f"Unexpected create post response: {body[:300]}")
        return post

    def delete_post(self, post_id: int) -> None:
        nonce = self.get_rest_nonce()
        route = urllib.parse.quote(f"/wp/v2/posts/{post_id}", safe="/")
        url = f"{self.base_url}/index.php?rest_route={route}&force=true"
        http_status, body, _ = self.request(
            url,
            method="DELETE",
            headers={"X-WP-Nonce": nonce},
        )
        if http_status not in {200, 410}:
            raise AssertionError(f"Delete post {post_id} failed with HTTP {http_status}: {body[:300]}")

    def logout(self) -> None:
        admin_url = f"{self.base_url}/wp-admin/"
        _, body, _ = self.request(admin_url)
        match = re.search(r"action=logout[^\"']*_wpnonce=([a-f0-9]+)", body)
        if not match:
            return
        logout_url = f"{self.base_url}/wp-login.php?action=logout&_wpnonce={match.group(1)}"
        self.request(logout_url)


def admin_credentials() -> tuple[str, str]:
    username = os.environ.get("WORDPRESS_ADMIN_USER", "admin").strip() or "admin"
    password = os.environ.get("WORDPRESS_ADMIN_PASSWORD", "").strip()
    return username, password


def load_admin_password_from_cluster(
    *,
    namespace: str | None = None,
    secret_name: str = "wordpress-helm-credentials",
) -> str | None:
    if os.environ.get("WORDPRESS_ADMIN_PASSWORD", "").strip():
        return os.environ["WORDPRESS_ADMIN_PASSWORD"].strip()

    namespace = namespace or os.environ.get("INTEGRATION_K8S_NAMESPACE", "dev")
    completed = subprocess.run(
        [
            "kubectl",
            "get",
            "secret",
            secret_name,
            "-n",
            namespace,
            "-o",
            "jsonpath={.data.WORDPRESS_ADMIN_PASSWORD}",
        ],
        capture_output=True,
        text=True,
        check=False,
    )
    if completed.returncode != 0 or not completed.stdout.strip():
        return None
    import base64

    return base64.b64decode(completed.stdout.strip()).decode("utf-8")
