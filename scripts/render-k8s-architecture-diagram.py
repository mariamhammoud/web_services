#!/usr/bin/env python3
"""Render docs/images/k8s-architecture.png (readable on GitHub file preview)."""
from __future__ import annotations

from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

REPO_ROOT = Path(__file__).resolve().parents[1]
OUT_PNG = REPO_ROOT / "docs/images/k8s-architecture.png"

MARGIN = 48
PAD_X = 28
PAD_Y = 22
GAP = 24

FONT_TITLE = 56
FONT_BOX = 50
FONT_SUB = 40
FONT_FOOT = 38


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


def measure(draw: ImageDraw.ImageDraw, text: str, font, spacing: int = 8) -> tuple[int, int]:
    bb = draw.multiline_textbbox((0, 0), text, font=font, spacing=spacing, align="center")
    return bb[2] - bb[0], bb[3] - bb[1]


def box_size(draw: ImageDraw.ImageDraw, text: str, font, spacing: int = 8) -> tuple[int, int]:
    tw, th = measure(draw, text, font, spacing)
    return int(tw + 2 * PAD_X), int(th + 2 * PAD_Y)


def render() -> Image.Image:
    tmp = Image.new("RGB", (10, 10))
    m = ImageDraw.Draw(tmp)
    f_title = load_font(FONT_TITLE, True)
    f_box = load_font(FONT_BOX, True)
    f_sub = load_font(FONT_SUB)
    f_foot = load_font(FONT_FOOT)

    cp_text = "k8s-master — control plane\nAPI :6443 · etcd (embedded) · scheduler"
    workers = [
        ("k8s-worker-mariadb\nrole=mariadb", "#f1f5f9", "#475569"),
        ("k8s-worker-wordpress\nrole=wordpress", "#f1f5f9", "#475569"),
        ("k8s-worker-cicd\nrole=cicd", "#f1f5f9", "#475569"),
        ("k8s-worker-monitoring\nrole=monitoring", "#f1f5f9", "#475569"),
    ]
    ns_boxes = [
        ("dev\nWordPress + MariaDB", "#eff6ff", "#2563eb"),
        ("prod\nWordPress", "#eff6ff", "#2563eb"),
        ("argocd\nArgo CD server", "#f5f3ff", "#7c3aed"),
        ("monitoring\nPrometheus · Grafana", "#ecfdf5", "#059669"),
    ]
    cert_text = "cert-manager"
    storage_text = "Storage: local-path (RWO PVCs) · Ingress: nginx"
    foot_text = (
        "Public: dev.wp.cloud-ip.cc · wp.cloud-ip.cc · "
        "argocd.wp.cloud-ip.cc · grafana.wp.cloud-ip.cc"
    )

    cp_w, cp_h = box_size(m, cp_text, f_sub, spacing=10)
    worker_sizes = [box_size(m, t, f_sub, spacing=10) for t, _, _ in workers]
    ns_sizes = [box_size(m, t, f_sub, spacing=10) for t, _, _ in ns_boxes]
    cert_w, cert_h = box_size(m, cert_text, f_box)
    stor_w, stor_h = box_size(m, storage_text, f_sub)

    worker_row_w = sum(w for w, _ in worker_sizes) + GAP * (len(workers) - 1)
    ns_row_w = sum(w for w, _ in ns_sizes) + GAP * (len(ns_sizes) - 1)
    bottom_row_w = cert_w + GAP + stor_w

    w = max(worker_row_w, ns_row_w, bottom_row_w, cp_w) + 2 * MARGIN
    h = (
        MARGIN
        + 70  # title
        + cp_h
        + GAP
        + max(h for _, h in worker_sizes)
        + GAP
        + 50  # ns label
        + max(h for _, h in ns_sizes)
        + GAP
        + max(cert_h, stor_h)
        + GAP
        + 60  # footer
        + MARGIN
    )

    img = Image.new("RGB", (w, h), "white")
    draw = ImageDraw.Draw(img)

    def rounded_box(xy, fill, outline, width=4, radius=14):
        draw.rounded_rectangle(xy, radius=radius, fill=fill, outline=outline, width=width)

    def dashed_rounded_box(xy, outline="#94a3b8", width=3, radius=14):
        x0, y0, x1, y1 = xy
        draw.rounded_rectangle(xy, radius=radius, outline=outline, width=width)
        dash, gap_d = 12, 8
        for side in (
            ((x0 + radius, y0), (x1 - radius, y0)),
            ((x0 + radius, y1), (x1 - radius, y1)),
            ((x0, y0 + radius), (x0, y1 - radius)),
            ((x1, y0 + radius), (x1, y1 - radius)),
        ):
            (sx, sy), (ex, ey) = side
            length = int(((ex - sx) ** 2 + (ey - sy) ** 2) ** 0.5)
            if length <= 0:
                continue
            dx, dy = (ex - sx) / length, (ey - sy) / length
            pos = 0.0
            while pos < length:
                end = min(pos + dash, length)
                draw.line(
                    [(sx + dx * pos, sy + dy * pos), (sx + dx * end, sy + dy * end)],
                    fill=outline,
                    width=width,
                )
                pos += dash + gap_d

    def center_text(xy, text, font, fill="#1e293b", spacing=8):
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

    draw.text((w // 2, MARGIN), "Kubernetes (k3s) architecture", font=f_title, fill="#111", anchor="mt")

    y = MARGIN + 70
    cp_x0 = (w - cp_w) // 2
    cp_xy = (cp_x0, y, cp_x0 + cp_w, y + cp_h)
    rounded_box(cp_xy, "#dbeafe", "#2563eb")
    center_text(cp_xy, cp_text, f_sub, spacing=10)

    y = cp_xy[3] + GAP
    row_h = max(h for _, h in worker_sizes)
    x = (w - worker_row_w) // 2
    for (text, fill, outline), (bw, bh) in zip(workers, worker_sizes):
        xy = (x, y + (row_h - bh) // 2, x + bw, y + (row_h - bh) // 2 + bh)
        rounded_box(xy, fill, outline)
        center_text(xy, text, f_sub, spacing=10)
        x += bw + GAP

    y = y + row_h + GAP
    ns_outer_h = (
        44
        + max(h for _, h in ns_sizes)
        + GAP
        + max(cert_h, stor_h)
        + 28
    )
    ns_outer = (MARGIN, y, w - MARGIN, y + ns_outer_h)
    dashed_rounded_box(ns_outer)
    draw.text((w // 2, y + 14), "Namespaces & workloads", font=f_box, fill="#222", anchor="mt")

    y_ns = y + 44
    ns_row_h = max(h for _, h in ns_sizes)
    x = (w - ns_row_w) // 2
    for (text, fill, outline), (bw, bh) in zip(ns_boxes, ns_sizes):
        xy = (x, y_ns + (ns_row_h - bh) // 2, x + bw, y_ns + (ns_row_h - bh) // 2 + bh)
        rounded_box(xy, fill, outline)
        center_text(xy, text, f_sub, spacing=10)
        x += bw + GAP

    y_bot = y_ns + ns_row_h + GAP
    bot_h = max(cert_h, stor_h)
    x = (w - bottom_row_w) // 2
    cert_xy = (x, y_bot + (bot_h - cert_h) // 2, x + cert_w, y_bot + (bot_h - cert_h) // 2 + cert_h)
    rounded_box(cert_xy, "#f1f5f9", "#475569")
    center_text(cert_xy, cert_text, f_box)
    stor_xy = (cert_xy[2] + GAP, y_bot + (bot_h - stor_h) // 2, cert_xy[2] + GAP + stor_w, y_bot + (bot_h - stor_h) // 2 + stor_h)
    rounded_box(stor_xy, "#f1f5f9", "#475569")
    center_text(stor_xy, storage_text, f_sub)

    foot_y = ns_outer[3] + GAP + 8
    draw.text((w // 2, foot_y), foot_text, font=f_foot, fill="#475569", anchor="mt")

    return img


def main() -> None:
    img = render()
    scale = 2
    w, h = img.size
    img = img.resize((w * scale, h * scale), Image.Resampling.LANCZOS)
    OUT_PNG.parent.mkdir(parents=True, exist_ok=True)
    img.save(OUT_PNG, "PNG", optimize=True)
    print(f"wrote {OUT_PNG} ({img.size[0]}x{img.size[1]})")


if __name__ == "__main__":
    main()
