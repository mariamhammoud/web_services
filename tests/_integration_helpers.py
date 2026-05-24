"""Shared helpers for live deployment integration tests."""
from __future__ import annotations

import os
import ssl
import subprocess
from urllib.error import HTTPError, URLError
from urllib.request import Request, urlopen

USER_AGENT = "pytest/wordpress-integration-check"

REQUIRED_ENV_VARS = (
    "WORDPRESS_DB_NAME",
    "WORDPRESS_DB_USER",
    "WORDPRESS_DB_PASSWORD",
    "WORDPRESS_DB_HOST",
    "WORDPRESS_HOME",
    "WORDPRESS_SITEURL",
)


def integration_strict() -> bool:
    """When true, unreachable services fail the run instead of skipping."""
    return os.environ.get("INTEGRATION_TESTS_STRICT", "").lower() in {"1", "true", "yes"}


def wordpress_site_url() -> str:
    for key in ("WORDPRESS_SITEURL", "WORDPRESS_HTTPS_URL", "WORDPRESS_HTTP_URL"):
        value = os.environ.get(key, "").strip()
        if value:
            return value.rstrip("/")
    return "https://localhost"


def wordpress_http_url() -> str:
    return os.environ.get("WORDPRESS_HTTP_URL", f"http://{wordpress_site_url().split('://', 1)[-1]}/")


def wordpress_https_url() -> str:
    return os.environ.get("WORDPRESS_HTTPS_URL", f"{wordpress_site_url()}/")


def skip_or_fail(reason: str) -> None:
    import pytest

    if integration_strict():
        pytest.fail(reason)
    pytest.skip(reason)


def fetch_response(
    url: str,
    *,
    verify_ssl: bool = False,
    accept: str = "*/*",
    method: str = "GET",
) -> tuple[int, str, str | None, dict[str, str]]:
    request = Request(
        url,
        headers={"User-Agent": USER_AGENT, "Accept": accept},
        method=method,
    )
    context = None if verify_ssl else ssl._create_unverified_context()
    try:
        with urlopen(request, timeout=15, context=context) as response:
            headers = {k.lower(): v for k, v in response.headers.items()}
            body = response.read().decode("utf-8", errors="replace")
            content_type = response.headers.get("Content-Type")
            return response.status, body, content_type, headers
    except HTTPError as exc:
        headers = {k.lower(): v for k, v in exc.headers.items()} if exc.headers else {}
        body = exc.read().decode("utf-8", errors="replace")
        content_type = exc.headers.get("Content-Type") if exc.headers else None
        return exc.code, body, content_type, headers
    except URLError as exc:
        if integration_strict():
            raise AssertionError(f"Unable to connect to {url}: {exc}") from exc
        raise ConnectionError(f"Unable to connect to {url}: {exc}") from exc


def fetch_status(url: str, *, verify_ssl: bool = False) -> int:
    status, _, _, _ = fetch_response(url, verify_ssl=verify_ssl)
    return status


def kubectl_json(args: list[str]) -> object:
    import json

    completed = subprocess.run(
        ["kubectl", *args, "-o", "json"],
        capture_output=True,
        text=True,
        check=False,
    )
    if completed.returncode != 0:
        raise AssertionError(
            "kubectl failed: kubectl {}\nexit code: {}\nstderr:\n{}".format(
                " ".join(args),
                completed.returncode,
                completed.stderr.strip(),
            )
        )
    return json.loads(completed.stdout)
