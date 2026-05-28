#!/usr/bin/env python3
"""Render docs/images/application-components.png (+ SVG wrapper)."""
from __future__ import annotations

import base64
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

REPO_ROOT = Path(__file__).resolve().parents[1]
OUT_PNG = REPO_ROOT / "docs/images/application-components.png"
OUT_SVG = REPO_ROOT / "docs/images/application-components.svg"

MARGIN = 36
PAD_X = 28
PAD_Y = 20
GAP = 22
ARROW_GAP = 14

# Large fonts so labels stay readable when GitHub scales the image.
FONT_TITLE = 54
FONT_BOX = 88
FONT_SUB = 64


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


def measure(draw: ImageDraw.ImageDraw, text: str, font, spacing: int = 12) -> tuple[int, int]:
    bb = draw.multiline_textbbox((0, 0), text, font=font, spacing=spacing, align="center")
    return bb[2] - bb[0], bb[3] - bb[1]


def box_from_text(
    draw: ImageDraw.ImageDraw, x: int, y: int, text: str, font, spacing: int = 12
) -> tuple[tuple[int, int, int, int], int, int]:
    tw, th = measure(draw, text, font, spacing)
    w, h = int(tw + 2 * PAD_X), int(th + 2 * PAD_Y)
    return (x, y, x + w, y + h), w, h


def render() -> tuple[int, int]:
    tmp = Image.new("RGB", (10, 10))
    m = ImageDraw.Draw(tmp)
    f_title = load_font(FONT_TITLE, True)
    f_box = load_font(FONT_BOX, True)
    f_sub = load_font(FONT_SUB)

    items_top = [
        ("Users / API\nHTTPS", "#f8fafc", "#334155"),
        ("Ingress + TLS\ncert-manager\nnginx ingress", "#ecfdf5", "#059669"),
        ("WordPress\nnginx + PHP\nPVC files", "#eff6ff", "#2563eb"),
        ("MariaDB\nStatefulSet", "#fef3c7", "#d97706"),
    ]

    x, y = MARGIN, 88
    top_boxes = []
    for text, fill, outline in items_top:
        xy, _, _ = box_from_text(m, x, y, text, f_box)
        top_boxes.append((xy, text, fill, outline))
        x = xy[2] + GAP + ARROW_GAP

    content_left = top_boxes[0][0][0]
    content_right = top_boxes[-1][0][2]
    row_w = content_right + MARGIN
    row_h = max(b[0][3] - b[0][1] for b in top_boxes)
    arrow_y = top_boxes[0][0][1] + row_h // 2

    y2 = top_boxes[0][0][3] + GAP + 12
    dev_text = "dev\nWordPress + MariaDB (wordpress)"
    prod_text = "prod\nWordPress (wordpress_prod)"
    _, dev_w, dev_h = box_from_text(m, 0, 0, dev_text, f_box)
    _, prod_w, prod_h = box_from_text(m, 0, 0, prod_text, f_box)
    inner_total = dev_w + GAP + prod_w
    inner_x0 = content_left + (content_right - content_left - inner_total) // 2
    dev_xy = (inner_x0, y2 + 58, inner_x0 + dev_w, y2 + 58 + dev_h)
    prod_xy = (dev_xy[2] + GAP, dev_xy[1], dev_xy[2] + GAP + prod_w, dev_xy[3])
    ns_outer = (content_left - 10, y2, content_right + 10, max(dev_xy[3], prod_xy[3]) + 18)

    y3 = ns_outer[3] + GAP + 10
    git_text = "Argo CD Applications\nwordpress-dev / wordpress-prod\nsync helm/wordpress"
    sec_text = "Kubernetes Secrets\nwordpress-helm-credentials\nghcr-credentials"
    _, git_w, git_h = box_from_text(m, 0, 0, git_text, f_box)
    _, sec_w, sec_h = box_from_text(m, 0, 0, sec_text, f_box)
    row_h3 = max(git_h, sec_h)
    pair_gap = 44
    pair_total = git_w + pair_gap + sec_w
    pair_x0 = content_left + (content_right - content_left - pair_total) // 2
    git_xy = (pair_x0, y3, pair_x0 + git_w, y3 + row_h3)
    sec_xy = (git_xy[2] + pair_gap, y3, git_xy[2] + pair_gap + sec_w, y3 + row_h3)

    y4 = git_xy[3] + GAP + 6
    foot_text = "Images: app/docker (WordPress) - db/ (MariaDB) - GHCR"
    foot_tw, foot_th = measure(m, foot_text, f_sub)
    foot_w, foot_h = int(foot_tw + 2 * PAD_X), int(foot_th + 2 * PAD_Y)
    foot_x0 = pair_x0 + (pair_total - foot_w) // 2
    foot_xy = (foot_x0, y4, foot_x0 + foot_w, y4 + foot_h)

    w, h = row_w, foot_xy[3] + MARGIN
    img = Image.new("RGB", (w, h), "white")
    draw = ImageDraw.Draw(img)

    def rounded_box(xy, fill, outline):
        draw.rounded_rectangle(xy, radius=12, fill=fill, outline=outline, width=3)

    def center_text(xy, text, font, fill="#222222", spacing=12):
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

    draw.text((w // 2, 16), "Application Components", font=f_title, fill="#111111", anchor="mt")

    for xy, text, fill, outline in top_boxes:
        rounded_box(xy, fill, outline)
        center_text(xy, text, f_box)

    for i in range(len(top_boxes) - 1):
        x0, x1 = top_boxes[i][0][2], top_boxes[i + 1][0][0]
        draw.line([(x0 + 5, arrow_y), (x1 - 5, arrow_y)], fill="#64748b", width=4)
        draw.polygon([(x1 - 5, arrow_y), (x1 - 20, arrow_y - 9), (x1 - 20, arrow_y + 9)], fill="#64748b")

    draw.rounded_rectangle(ns_outer, radius=12, outline="#334155", width=3)
    draw.text((w // 2, ns_outer[1] + 8), "Namespaces", font=f_box, fill="#222222", anchor="mt")

    for xy, text in ((dev_xy, dev_text), (prod_xy, prod_text)):
        rounded_box(xy, "#eff6ff", "#2563eb")
        center_text(xy, text, f_box)

    for xy, text in ((git_xy, git_text), (sec_xy, sec_text)):
        rounded_box(xy, "#f8fafc", "#334155")
        center_text(xy, text, f_box)

    mid_y = (git_xy[1] + git_xy[3]) // 2
    draw.line([(git_xy[2] + 6, mid_y), (sec_xy[0] - 6, mid_y)], fill="#64748b", width=4)
    draw.polygon([(sec_xy[0] - 6, mid_y), (sec_xy[0] - 22, mid_y - 9), (sec_xy[0] - 22, mid_y + 9)], fill="#64748b")
    draw.text(((git_xy[2] + sec_xy[0]) // 2, mid_y - 34), "reconcile", font=f_sub, fill="#444444", anchor="mm")

    rounded_box(foot_xy, "#f8fafc", "#334155")
    center_text(foot_xy, foot_text, f_sub)

    return w, h, img


def write_svg(width: int, height: int, png_bytes: bytes) -> None:
    data_uri = "data:image/png;base64," + base64.standard_b64encode(png_bytes).decode("ascii")
    OUT_SVG.write_text(
        f'''<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" '''
        f'''viewBox="0 0 {width} {height}" width="{width}" height="{height}" role="img" '''
        f'''aria-label="Application components">\n'''
        f'''  <title>Application components</title>\n'''
        f'''  <image xlink:href="{data_uri}" href="{data_uri}" '''
        f'''x="0" y="0" width="{width}" height="{height}"/>\n'''
        f'''</svg>\n''',
        encoding="utf-8",
    )


def main() -> None:
    w, h, img = render()
    OUT_PNG.parent.mkdir(parents=True, exist_ok=True)
    img.save(OUT_PNG, "PNG", optimize=True)
    write_svg(w, h, OUT_PNG.read_bytes())
    print(f"wrote {OUT_PNG} ({w}x{h}) and {OUT_SVG}")


if __name__ == "__main__":
    main()
