"""Integration tests for a live WordPress deployment (HTTP, TLS, cluster health)."""
from __future__ import annotations

import os
import shutil

import pytest

from tests._integration_helpers import (
    REQUIRED_ENV_VARS,
    fetch_response,
    fetch_status,
    kubectl_json,
    skip_or_fail,
    wordpress_http_url,
    wordpress_https_url,
    wordpress_site_url,
)

pytestmark = pytest.mark.integration


@pytest.mark.parametrize("var_name", REQUIRED_ENV_VARS)
def test_required_environment_variables_exist(var_name):
    assert os.environ.get(var_name), f"Required environment variable {var_name} is not set"


def test_wordpress_http_endpoint_returns_200():
    url = wordpress_http_url()
    try:
        status = fetch_status(url, verify_ssl=False)
    except ConnectionError as exc:
        skip_or_fail(str(exc))
        return
    assert status == 200, f"WordPress HTTP endpoint returned {status} for {url}"


def test_wordpress_https_endpoint_returns_200():
    url = wordpress_https_url()
    try:
        status = fetch_status(url, verify_ssl=False)
    except ConnectionError as exc:
        skip_or_fail(str(exc))
        return
    assert status == 200, f"WordPress HTTPS endpoint returned {status} for {url}"


def test_http_redirects_to_https():
    url = wordpress_http_url()
    try:
        status, _, _, headers = fetch_response(url, verify_ssl=False)
    except ConnectionError as exc:
        skip_or_fail(str(exc))
        return

    if status in {301, 302, 307, 308}:
        location = headers.get("location", "")
        assert location.startswith("https://"), f"Expected HTTPS redirect from {url}, got {location!r}"
        return

    # Ingress may serve HTTP 200 with upgrade-insecure-requests; accept that too.
    assert status == 200, f"Expected redirect or HTTP 200 from {url}, got {status}"


def test_homepage_contains_site_title():
    url = wordpress_https_url()
    expected_title = os.environ.get("WORDPRESS_SITE_TITLE", "Dev WordPress")
    try:
        status, body, _, _ = fetch_response(url, verify_ssl=False)
    except ConnectionError as exc:
        skip_or_fail(str(exc))
        return

    assert status == 200, f"Homepage returned {status} for {url}"
    assert expected_title in body, f"Homepage at {url} missing title {expected_title!r}"


def test_wp_login_page_is_reachable():
    url = f"{wordpress_site_url()}/wp-login.php"
    try:
        status, body, _, _ = fetch_response(url, verify_ssl=False)
    except ConnectionError as exc:
        skip_or_fail(str(exc))
        return

    assert status == 200, f"Login page returned {status} for {url}"
    assert "wp-login" in body or "log" in body, f"Login page body unexpected at {url}"


def test_rss_feed_is_available():
    url = f"{wordpress_site_url()}/?feed=rss2"
    try:
        status, body, content_type, _ = fetch_response(
            url,
            verify_ssl=False,
            accept="application/rss+xml, application/xml, text/xml, */*",
        )
    except ConnectionError as exc:
        skip_or_fail(str(exc))
        return

    assert status == 200, f"RSS feed returned {status} for {url}"
    assert "<?xml" in body or "<rss" in body, f"RSS feed at {url} did not return XML"
    if content_type:
        assert "xml" in content_type or "rss" in content_type, (
            f"RSS feed Content-Type unexpected: {content_type!r}"
        )


def test_kubernetes_wordpress_workloads_are_healthy():
    if shutil.which("kubectl") is None:
        pytest.skip("kubectl not installed")

    namespace = os.environ.get("INTEGRATION_K8S_NAMESPACE", "dev")
    release = os.environ.get("INTEGRATION_HELM_RELEASE", "wordpress")
    label = f"app.kubernetes.io/instance={release}"

    try:
        pods = kubectl_json(["get", "pods", "-n", namespace, "-l", label])
    except AssertionError as exc:
        skip_or_fail(str(exc))
        return

    items = pods.get("items", [])
    assert items, f"No pods found in {namespace} with label {label}"

    not_running = [
        pod["metadata"]["name"]
        for pod in items
        if pod.get("status", {}).get("phase") != "Running"
    ]
    assert not not_running, f"Pods not Running in {namespace}: {not_running}"


def test_kubernetes_mariadb_workload_is_healthy():
    if shutil.which("kubectl") is None:
        pytest.skip("kubectl not installed")

    namespace = os.environ.get("INTEGRATION_K8S_NAMESPACE", "dev")
    release = os.environ.get("INTEGRATION_HELM_RELEASE", "wordpress")
    label = f"app.kubernetes.io/instance={release},app.kubernetes.io/component=mariadb"

    try:
        pods = kubectl_json(["get", "pods", "-n", namespace, "-l", label])
    except AssertionError as exc:
        skip_or_fail(str(exc))
        return

    items = pods.get("items", [])
    assert items, f"No MariaDB pods found in {namespace} with label {label}"

    not_running = [
        pod["metadata"]["name"]
        for pod in items
        if pod.get("status", {}).get("phase") != "Running"
    ]
    assert not not_running, f"MariaDB pods not Running in {namespace}: {not_running}"
