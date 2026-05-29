#!/usr/bin/env python3
"""Render docs/images/infrastructure.png (readable on GitHub file preview)."""
from __future__ import annotations

from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

REPO_ROOT = Path(__file__).resolve().parents[1]
OUT_PNG = REPO_ROOT / "docs/images/infrastructure.png"

MARGIN = 48
PAD_X = 28
PAD_Y = 22
GAP = 20

FONT_TITLE = 56
FONT_BOX = 48
FONT_SUB = 38
FONT_FOOT = 36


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

    internet_text = "Internet\n51.158.200.91 (vmbr0)"
    proxmox_text = "Proxmox hypervisor\nDNAT · MASQUERADE · vmbr0 / vmbr1"
    lan_label = "Private LAN (vmbr1) — 192.168.100.0/24"

    vms = [
        "k8s-master\n192.168.100.10\nk3s server",
        "k8s-worker-mariadb\n192.168.100.11",
        "k8s-worker-wordpress\n192.168.100.12\nedge nginx",
        "k8s-worker-cicd\n192.168.100.20\nArgo CD + runner",
        "k8s-worker-monitoring\n192.168.100.30\nPrometheus + Grafana",
    ]
    tf_text = "terraform-runner\n192.168.100.40\nTerraform state · off-site backups"
    foot_text = "IaC: terraform/ · Guest netplan: docs/setup.md"

    net_w, net_h = box_size(m, internet_text, f_sub, spacing=10)
    pve_w, pve_h = box_size(m, proxmox_text, f_sub, spacing=10)
    vm_sizes = [box_size(m, t, f_sub, spacing=10) for t in vms]
    tf_w, tf_h = box_size(m, tf_text, f_sub, spacing=10)

    vm_row_w = sum(w for w, _ in vm_sizes) + GAP * (len(vms) - 1)
    w = max(net_w, pve_w, vm_row_w, tf_w) + 2 * MARGIN
    vm_row_h = max(h for _, h in vm_sizes)

    lan_pad = 36
    lan_inner_h = 40 + vm_row_h + GAP + tf_h + lan_pad
    h = (
        MARGIN
        + 70
        + net_h
        + 40
        + pve_h
        + GAP
        + lan_inner_h
        + GAP
        + 50
        + MARGIN
    )

    img = Image.new("RGB", (w, h), "white")
    draw = ImageDraw.Draw(img)

    def rounded_box(xy, fill, outline, width=4, radius=14):
        draw.rounded_rectangle(xy, radius=radius, fill=fill, outline=outline, width=width)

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

    def arrow_v(x, y0, y1):
        draw.line([(x, y0), (x, y1)], fill="#64748b", width=5)
        draw.polygon([(x, y1), (x - 10, y1 - 18), (x + 10, y1 - 18)], fill="#64748b")

    draw.text((w // 2, MARGIN), "Infrastructure — Proxmox & network", font=f_title, fill="#111", anchor="mt")

    y = MARGIN + 70
    net_xy = ((w - net_w) // 2, y, (w + net_w) // 2, y + net_h)
    rounded_box(net_xy, "#f8fafc", "#334155")
    center_text(net_xy, internet_text, f_sub, spacing=10)

    arrow_v(w // 2, net_xy[3] + 6, net_xy[3] + 34)

    y = net_xy[3] + 40
    pve_xy = ((w - pve_w) // 2, y, (w + pve_w) // 2, y + pve_h)
    rounded_box(pve_xy, "#ede9fe", "#7c3aed")
    center_text(pve_xy, proxmox_text, f_sub, spacing=10)

    y = pve_xy[3] + GAP
    lan_xy = (MARGIN, y, w - MARGIN, y + lan_inner_h)
    rounded_box(lan_xy, "#ecfdf5", "#059669", width=5, radius=16)
    draw.text((w // 2, y + 16), lan_label, font=f_box, fill="#065f46", anchor="mt")

    y_vm = y + 48
    x = (w - vm_row_w) // 2
    for text, (bw, bh) in zip(vms, vm_sizes):
        xy = (x, y_vm + (vm_row_h - bh) // 2, x + bw, y_vm + (vm_row_h - bh) // 2 + bh)
        rounded_box(xy, "#f8fafc", "#334155")
        center_text(xy, text, f_sub, spacing=10)
        x += bw + GAP

    y_tf = y_vm + vm_row_h + GAP
    tf_xy = ((w - tf_w) // 2, y_tf, (w + tf_w) // 2, y_tf + tf_h)
    rounded_box(tf_xy, "#ede9fe", "#7c3aed")
    center_text(tf_xy, tf_text, f_sub, spacing=10)

    draw.text((w // 2, lan_xy[3] + GAP + 8), foot_text, font=f_foot, fill="#475569", anchor="mt")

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
