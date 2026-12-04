"""Render a wall color or texture from the command line.

Usage:
    python -m scripts.render_demo samples/room.jpg samples/room_mask.png --color "#7C8F6B"
    python -m scripts.render_demo samples/room.jpg samples/room_mask.png \
        --texture assets/textures/plaster.jpg --scale 1.5
"""

from __future__ import annotations

import argparse
from pathlib import Path

from app.services import renderer


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("photo", type=Path)
    parser.add_argument("mask", type=Path)
    parser.add_argument("--color", default="#7C8F6B")
    parser.add_argument("--strength", type=float, default=1.0)
    parser.add_argument("--texture", type=Path, default=None)
    parser.add_argument("--scale", type=float, default=1.0)
    parser.add_argument("--texture-strength", type=float, default=0.55)
    parser.add_argument("--tint", default=None)
    parser.add_argument("--out", type=Path, default=None)
    args = parser.parse_args()

    if args.texture:
        image = renderer.render_texture(
            args.photo,
            args.mask,
            args.texture,
            scale=args.scale,
            strength=args.texture_strength,
            tint=args.tint,
        )
    else:
        image = renderer.render_color(
            args.photo, args.mask, args.color, strength=args.strength
        )

    out = args.out or args.photo.with_name(f"{args.photo.stem}_render.jpg")
    image.save(out, quality=92)
    print(f"render saved: {out}")


if __name__ == "__main__":
    main()
