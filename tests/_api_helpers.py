"""Helpers for WordPress REST API integration tests."""
from __future__ import annotations

import json
from urllib.parse import quote

from tests._integration_helpers import fetch_response, wordpress_site_url

USER_AGENT = "pytest/wordpress-api-check"


def wordpress_base_url() -> str:
    return wordpress_site_url()


def _fetch(url: str, *, verify_ssl: bool = False) -> tuple[int, str, str | None]:
    status, body, content_type, _ = fetch_response(
        url,
        verify_ssl=verify_ssl,
        accept="application/json",
    )
    return status, body, content_type


def _looks_like_json(body: str, content_type: str | None) -> bool:
    if content_type and "json" in content_type.lower():
        return True
    stripped = body.lstrip()
    return stripped.startswith("{") or stripped.startswith("[")


def rest_url(base: str, route: str, *, style: str) -> str:
    route = route if route.startswith("/") else f"/{route}"
    if style == "query":
        return f"{base}/index.php?rest_route={quote(route, safe='/')}"
    return f"{base}/wp-json{route}"


def fetch_rest_json(
    route: str,
    *,
    base: str | None = None,
    style: str = "auto",
    verify_ssl: bool = False,
) -> object:
    """Fetch a WordPress REST route and return parsed JSON."""
    site = (base or wordpress_base_url()).rstrip("/")
    styles = ("pretty", "query") if style == "auto" else (style,)

    last_error: str | None = None
    for candidate in styles:
        url = rest_url(site, route, style=candidate)
        try:
            status, body, content_type = _fetch(url, verify_ssl=verify_ssl)
        except ConnectionError:
            raise

        if status != 200:
            last_error = f"{url} returned HTTP {status}"
            continue
        if not _looks_like_json(body, content_type):
            last_error = f"{url} did not return JSON (Content-Type: {content_type!r})"
            continue
        try:
            return json.loads(body)
        except json.JSONDecodeError as exc:
            last_error = f"{url} returned invalid JSON: {exc}"
            continue

    raise AssertionError(last_error or f"Unable to fetch REST route {route!r} from {site}")
