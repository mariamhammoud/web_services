#!/usr/bin/env python3
"""Render docs/images/cicd-pipeline.png (readable on GitHub file preview)."""
from __future__ import annotations

from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

REPO_ROOT = Path(__file__).resolve().parents[1]
OUT_PNG = REPO_ROOT / "docs/images/cicd-pipeline.png"

MARGIN = 48
PAD_X = 32
PAD_Y = 24
GAP = 28
ARROW = 16

# Large fonts — GitHub scales images down; match application-components approach.
FONT_TITLE = 56
FONT_BOX = 72
FONT_SUB = 48
FONT_FOOT = 42


def load_font(size: int, bold: bool = False) -> ImageFont.FreeTypeFont | ImageFont.ImageFont:
    paths = [
        "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"
        if bold
        else "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf",
        "/usr/share/fonts/truetype/liberation/LiberationSans-Bold.ttf"
        if bold
        else "/usr/share/fonts/truetype/liberation/LiberationSans-Regular.ttf",
    ]
    for path in paths:
        try:
            return ImageFont.truetype(path, size)
        except OSError:
            continue
    return ImageFont.load_default()


def measure(draw: ImageDraw.ImageDraw, text: str, font, spacing: int = 10) -> tuple[int, int]:
    bb = draw.multiline_textbbox((0, 0), text, font=font, spacing=spacing, align="center")
    return bb[2] - bb[0], bb[3] - bb[1]


def box_size(draw: ImageDraw.ImageDraw, text: str, font, spacing: int = 10) -> tuple[int, int]:
    tw, th = measure(draw, text, font, spacing)
    return int(tw + 2 * PAD_X), int(th + 2 * PAD_Y)


def render() -> tuple[int, int, Image.Image]:
    tmp = Image.new("RGB", (10, 10))
    m = ImageDraw.Draw(tmp)
    f_title = load_font(FONT_TITLE, True)
    f_box = load_font(FONT_BOX, True)
    f_sub = load_font(FONT_SUB)
    f_foot = load_font(FONT_FOOT)

    push_text = "Git push"
    ci_text = "GitHub Actions (CI)\ntest · Trivy IaC/images · build · push GHCR · apply secrets"
    argo_text = "Argo CD sync"
    k3s_text = "k3s workloads"
    dev_text = (
        "dev branch\ndeploy-dev → wordpress-dev\n"
        "integration-test-dev (HTTP, TLS, E2E)\nstops — no prod deploy"
    )
    main_text = (
        "main branch\ndeploy-dev + integration-test-dev\n"
        "deploy-prod after GitHub Environment approval"
    )
    runner_text = "Self-hosted runner\nk8s-worker-cicd (.20)"
    prod_env_text = "production env\nrequired reviewers"
    foot_text = (
        "Workflow: .github/workflows/ci-cd.yml · GitOps: helm/wordpress · "
        "No helm upgrade in deploy jobs"
    )

    push_w, push_h = box_size(m, push_text, f_box)
    ci_w, ci_h = box_size(m, ci_text, f_sub, spacing=12)
    argo_w, argo_h = box_size(m, argo_text, f_box)
    k3s_w, k3s_h = box_size(m, k3s_text, f_box)
    dev_w, dev_h = box_size(m, dev_text, f_sub, spacing=12)
    main_w, main_h = box_size(m, main_text, f_sub, spacing=12)
    runner_w, runner_h = box_size(m, runner_text, f_sub, spacing=12)
    prod_w, prod_h = box_size(m, prod_env_text, f_sub, spacing=12)

    row1_h = max(push_h, ci_h, argo_h)
    row2_h = max(dev_h, main_h)
    row3_h = max(runner_h, prod_h)

    content_w = push_w + GAP + ARROW + ci_w + GAP + ARROW + max(argo_w, k3s_w)
    content_w = max(content_w, dev_w + GAP + main_w, runner_w + GAP + prod_w)
    w = content_w + 2 * MARGIN

    y_title = 12
    y1 = 88
    y2 = y1 + row1_h + GAP + k3s_h + 24
    y3 = y2 + row2_h + GAP + 20
    foot_tw, foot_th = measure(m, foot_text, f_foot)
    foot_h = int(foot_th + 2 * PAD_Y)
    h = y3 + row3_h + GAP + foot_h + MARGIN

    img = Image.new("RGB", (w, h), "white")
    draw = ImageDraw.Draw(img)

    def rounded_box(xy, fill, outline):
        draw.rounded_rectangle(xy, radius=14, fill=fill, outline=outline, width=4)

    def center_text(xy, text, font, fill="#1e293b", spacing=10):
        tw, th = measure(draw, text, font, spacing)
        x0, y0, x1, y1 = xy
        draw.multiline_text(
            (x0 + (x1 - x0 - tw) / 2, y0 + (y1 - y0 - th) / 2),
            text,
            font=font,
            fill=fill,
            align="center",
            spacing=spacing,
        )

    def arrow_h(x0, y, x1):
        draw.line([(x0, y), (x1, y)], fill="#64748b", width=5)
        draw.polygon([(x1, y), (x1 - 18, y - 10), (x1 - 18, y + 10)], fill="#64748b")

    def arrow_v(x, y0, y1):
        draw.line([(x, y0), (x, y1)], fill="#64748b", width=5)
        draw.polygon([(x, y1), (x - 10, y1 - 18), (x + 10, y1 - 18)], fill="#64748b")

    draw.text((w // 2, y_title), "CI/CD pipeline — GitHub Actions + Argo CD", font=f_title, fill="#111", anchor="mt")

    x = MARGIN
    cy1 = y1 + row1_h // 2

    push_xy = (x, y1, x + push_w, y1 + push_h)
    rounded_box(push_xy, "#dbeafe", "#2563eb")
    center_text(push_xy, push_text, f_box)
    x = push_xy[2] + ARROW
    arrow_h(push_xy[2], cy1, x + GAP)

    x += GAP
    ci_xy = (x, y1 + (row1_h - ci_h) // 2, x + ci_w, y1 + (row1_h - ci_h) // 2 + ci_h)
    rounded_box(ci_xy, "#fef3c7", "#d97706")
    center_text(ci_xy, ci_text, f_sub, spacing=12)
    x = ci_xy[2] + ARROW
    arrow_h(ci_xy[2], cy1, x + GAP)
    draw.text((x + (GAP + ARROW) // 2, cy1 - 36), "argocd app set", font=f_sub, fill="#475569", anchor="mm")

    x += GAP
    argo_xy = (x, y1 + (row1_h - argo_h) // 2, x + argo_w, y1 + (row1_h - argo_h) // 2 + argo_h)
    rounded_box(argo_xy, "#ede9fe", "#7c3aed")
    center_text(argo_xy, argo_text, f_box)

    k3s_y = argo_xy[3] + GAP
    k3s_xy = (
        argo_xy[0] + (argo_w - k3s_w) // 2,
        k3s_y,
        argo_xy[0] + (argo_w - k3s_w) // 2 + k3s_w,
        k3s_y + k3s_h,
    )
    arrow_v((argo_xy[0] + argo_xy[2]) // 2, argo_xy[3], k3s_xy[1])
    rounded_box(k3s_xy, "#dbeafe", "#2563eb")
    center_text(k3s_xy, k3s_text, f_box)

    pair_w = dev_w + GAP + main_w
    pair_x = MARGIN + (w - 2 * MARGIN - pair_w) // 2
    dev_xy = (pair_x, y2, pair_x + dev_w, y2 + dev_h)
    main_xy = (dev_xy[2] + GAP, y2, dev_xy[2] + GAP + main_w, y2 + main_h)
    rounded_box(dev_xy, "#fffbeb", "#d97706")
    center_text(dev_xy, dev_text, f_sub, spacing=12)
    rounded_box(main_xy, "#fffbeb", "#d97706")
    center_text(main_xy, main_text, f_sub, spacing=12)

    row3_w = runner_w + GAP + prod_w
    row3_x = MARGIN + (w - 2 * MARGIN - row3_w) // 2
    runner_xy = (row3_x, y3, row3_x + runner_w, y3 + runner_h)
    prod_xy = (runner_xy[2] + GAP, y3, runner_xy[2] + GAP + prod_w, y3 + prod_h)
    rounded_box(runner_xy, "#dbeafe", "#2563eb")
    center_text(runner_xy, runner_text, f_sub, spacing=12)
    rounded_box(prod_xy, "#fee2e2", "#dc2626")
    center_text(prod_xy, prod_env_text, f_sub, spacing=12)

    foot_y = y3 + row3_h + GAP
    foot_xy = (MARGIN, foot_y, w - MARGIN, foot_y + foot_h)
    rounded_box(foot_xy, "#f8fafc", "#94a3b8")
    center_text(foot_xy, foot_text, f_foot, spacing=8)

    return w, h, img


def main() -> None:
    w, h, img = render()
    # 2× export so GitHub file preview keeps text readable.
    scale = 2
    img = img.resize((w * scale, h * scale), Image.Resampling.LANCZOS)
    w, h = img.size
    OUT_PNG.parent.mkdir(parents=True, exist_ok=True)
    img.save(OUT_PNG, "PNG", optimize=True)
    print(f"wrote {OUT_PNG} ({w}x{h})")


if __name__ == "__main__":
    main()
