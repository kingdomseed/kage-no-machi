#!/usr/bin/env python3
"""Compose high-contrast multi-panel comparison sheets for Tsuma 2D review.

Example:
  uv run --with pillow python3 tools/tsuma_2d_pipeline/compose_review_sheet.py \
    --mode hero \
    --title "Q1 · magistrate_main_hall (29.0 × 10.8 m)" \
    --out /tmp/sheet_magistrate_main_hall.png \
    --panel "Concept Front=/path/front.png" \
    --panel "2D Ext 0°=/path/ext_0.png"
"""

from __future__ import annotations

import argparse
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont, ImageOps


def _load_font(size: int, bold: bool = False) -> ImageFont.FreeTypeFont | ImageFont.ImageFont:
    candidates = (
        [
            "/System/Library/Fonts/Supplemental/Georgia Bold.ttf",
            "/System/Library/Fonts/Supplemental/Arial Bold.ttf",
            "/System/Library/Fonts/Helvetica.ttc",
        ]
        if bold
        else [
            "/System/Library/Fonts/Supplemental/Georgia.ttf",
            "/System/Library/Fonts/Supplemental/Arial.ttf",
            "/System/Library/Fonts/Helvetica.ttc",
        ]
    )
    for path in candidates:
        if Path(path).exists():
            try:
                return ImageFont.truetype(path, size=size)
            except OSError:
                continue
    return ImageFont.load_default()


def compose_sheet(
    mode: str,
    title: str,
    panels: list[tuple[str, Path]],
    out_path: Path,
) -> None:
    if not panels:
        raise SystemExit("At least one --panel argument is required.")

    cols = 2 if len(panels) <= 4 else 3
    if mode == "quadrant" and len(panels) <= 2:
        cols = len(panels)
    rows = (len(panels) + cols - 1) // cols

    cell_w = 640 if cols == 3 else 760
    cell_h = 520 if cols == 3 else 580
    pad = 22
    header_h = 68
    label_h = 38

    sheet_w = pad + cols * (cell_w + pad)
    sheet_h = header_h + pad + rows * (cell_h + label_h + pad)

    canvas = Image.new("RGB", (sheet_w, sheet_h), (24, 22, 19))
    draw = ImageDraw.Draw(canvas)
    title_font = _load_font(26, bold=True)
    label_font = _load_font(18, bold=True)
    missing_font = _load_font(16, bold=False)

    draw.rectangle([0, 0, sheet_w, header_h], fill=(35, 31, 26))
    draw.line([(0, header_h - 1), (sheet_w, header_h - 1)], fill=(198, 166, 98), width=2)
    draw.text((pad, 20), title, fill=(244, 236, 214), font=title_font)

    for idx, (label, img_path) in enumerate(panels):
        row = idx // cols
        col = idx % cols
        x0 = pad + col * (cell_w + pad)
        y0 = header_h + pad + row * (cell_h + label_h + pad)

        draw.rectangle(
            [x0, y0, x0 + cell_w, y0 + label_h + cell_h],
            fill=(42, 38, 33),
            outline=(116, 102, 82),
            width=2,
        )
        draw.rectangle(
            [x0 + 1, y0 + 1, x0 + cell_w - 1, y0 + label_h],
            fill=(52, 46, 39),
        )
        draw.text((x0 + 12, y0 + 9), label, fill=(238, 225, 196), font=label_font)

        if not img_path.exists():
            draw.text(
                (x0 + 20, y0 + label_h + 24),
                f"MISSING: {img_path}",
                fill=(235, 95, 85),
                font=missing_font,
            )
            continue

        with Image.open(img_path) as src:
            rgb = src.convert("RGB")
            fitted = ImageOps.contain(rgb, (cell_w - 12, cell_h - 12), Image.Resampling.LANCZOS)
            paste_x = x0 + (cell_w - fitted.width) // 2
            paste_y = y0 + label_h + (cell_h - fitted.height) // 2
            canvas.paste(fitted, (paste_x, paste_y))

    out_path.parent.mkdir(parents=True, exist_ok=True)
    canvas.save(out_path, format="PNG")
    print(f"Wrote {out_path} ({sheet_w}x{sheet_h}, {len(panels)} panels)")


def main() -> None:
    parser = argparse.ArgumentParser(description="Compose Tsuma 2D Judge review sheets.")
    parser.add_argument("--mode", choices=["waterwheel", "hero", "quadrant"], required=True)
    parser.add_argument("--title", required=True)
    parser.add_argument("--out", required=True, type=Path)
    parser.add_argument(
        "--panel",
        action="append",
        required=True,
        help="Labeled image pair formatted as 'Label=/abs/path.png'",
    )
    args = parser.parse_args()

    parsed_panels: list[tuple[str, Path]] = []
    for raw in args.panel:
        if "=" not in raw:
            raise SystemExit(f"Invalid --panel value (expected Label=Path): {raw}")
        label, path_str = raw.split("=", 1)
        parsed_panels.append((label.strip(), Path(path_str.strip())))

    compose_sheet(args.mode, args.title, parsed_panels, args.out)


if __name__ == "__main__":
    main()
