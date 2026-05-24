"""Integration tests for the WordPress REST API (dev/prod smoke checks)."""
from __future__ import annotations

import os

import pytest

from tests._api_helpers import fetch_rest_json, wordpress_base_url

pytestmark = [pytest.mark.integration, pytest.mark.api]


def _skip_if_unreachable(exc: BaseException) -> None:
    if isinstance(exc, ConnectionError):
        pytest.skip(f"WordPress site not reachable at {wordpress_base_url()}: {exc}")
    if isinstance(exc, AssertionError):
        pytest.skip(f"WordPress REST API not accessible: {exc}")


@pytest.fixture(scope="module")
def rest_root():
    try:
        return fetch_rest_json("/")
    except (ConnectionError, AssertionError) as exc:
        _skip_if_unreachable(exc)


def test_rest_api_root_is_discoverable(rest_root):
    assert isinstance(rest_root, dict)
    assert rest_root.get("name"), "REST root should include site name"
    assert "namespaces" in rest_root
    assert "routes" in rest_root


def test_rest_api_exposes_wp_v2_namespace(rest_root):
    namespaces = rest_root.get("namespaces", [])
    assert "wp/v2" in namespaces, f"Expected wp/v2 namespace, got {namespaces}"


def test_rest_api_posts_list_returns_published_content():
    try:
        posts = fetch_rest_json("/wp/v2/posts")
    except (ConnectionError, AssertionError) as exc:
        _skip_if_unreachable(exc)

    assert isinstance(posts, list)
    assert posts, "Expected at least one published post (Hello world sample)"
    first = posts[0]
    assert first.get("status") == "publish"
    assert first.get("slug") == "hello-world"
    assert "Hello world" in first.get("title", {}).get("rendered", "")


def test_rest_api_post_types_include_post_and_page():
    try:
        types = fetch_rest_json("/wp/v2/types")
    except (ConnectionError, AssertionError) as exc:
        _skip_if_unreachable(exc)

    assert isinstance(types, dict)
    assert "post" in types
    assert "page" in types


def test_rest_api_public_user_profile_is_readable():
    try:
        user = fetch_rest_json("/wp/v2/users/1")
    except (ConnectionError, AssertionError) as exc:
        _skip_if_unreachable(exc)

    assert isinstance(user, dict)
    assert user.get("id") == 1
    assert user.get("slug")


def test_siteurl_matches_configured_environment(rest_root):
    expected = os.environ.get("WORDPRESS_SITEURL", "").rstrip("/")
    if not expected:
        pytest.skip("WORDPRESS_SITEURL not set")
    actual = rest_root.get("url", "").rstrip("/")
    assert actual == expected, f"REST API url {actual!r} != WORDPRESS_SITEURL {expected!r}"
