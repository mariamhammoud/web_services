"""End-to-end tests for WordPress admin and publishing flows."""
from __future__ import annotations

import os
import time
import uuid

import pytest

from tests._e2e_helpers import WordPressSession, admin_credentials, load_admin_password_from_cluster
from tests._integration_helpers import fetch_response, skip_or_fail, wordpress_site_url

pytestmark = pytest.mark.e2e


@pytest.fixture(scope="module")
def admin_password():
    password = load_admin_password_from_cluster()
    if password:
        os.environ["WORDPRESS_ADMIN_PASSWORD"] = password
    _, configured = admin_credentials()
    if not configured:
        skip_or_fail("WORDPRESS_ADMIN_PASSWORD not set (env or cluster secret wordpress-helm-credentials)")
    return configured


@pytest.fixture
def admin_session(admin_password):
    username, _ = admin_credentials()
    session = WordPressSession()
    session.login(username, admin_password)
    yield session
    session.logout()


def test_admin_login_reaches_dashboard(admin_session):
    status, body, _ = admin_session.request(f"{wordpress_site_url()}/wp-admin/")
    assert status == 200, f"wp-admin returned HTTP {status}"
    assert admin_session.has_auth_cookie(), "Expected authenticated session cookie after login"
    assert "Dashboard" in body or "wp-admin-bar" in body, "Admin dashboard markup missing"


def test_admin_publishes_post_visible_on_site(admin_session):
    suffix = uuid.uuid4().hex[:8]
    title = f"E2E test post {suffix}"
    content = f"<p>Created by pytest e2e at {int(time.time())}</p>"

    post = admin_session.create_post(title, content, status="publish")
    post_id = post["id"]
    link = post.get("link", "")

    try:
        assert link, "Published post missing link"
        status, body, _, _ = fetch_response(link, verify_ssl=False)
        assert status == 200, f"Published post URL returned HTTP {status}: {link}"
        assert title in body, f"Post title not found on public page {link}"
        assert "Created by pytest e2e" in body, f"Post content not found on public page {link}"
    finally:
        admin_session.delete_post(post_id)


def test_admin_logout_ends_session(admin_password):
    username, _ = admin_credentials()
    session = WordPressSession()
    session.login(username, admin_password)
    assert session.has_auth_cookie()

    session.logout()
    assert not session.has_auth_cookie(), "Expected auth cookie to be cleared after logout"
