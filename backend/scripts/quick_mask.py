"""Make a rough wall mask by flood-filling from a seed point.

Usage:
    python -m scripts.quick_mask samples/room.jpg --seed 0.5 0.4 --tolerance 45

Coordinates are fractions of the image (0..1), so the same command works for
any photo size. Increase --tolerance if the fill stops at lighting gradients;
decrease it if the fill leaks into the ceiling or furniture.
"""

from __future__ import annotations

import argparse
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageOps

_SENTINELS = ((255, 0, 255), (0, 255, 0), (0, 255, 255), (255, 255, 0))


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("photo", type=Path)
    parser.add_argument(
        "--seed",
        nargs=2,
        type=float,
        action="append",
        metavar=("X", "Y"),
        help="seed point as fractions of width/height; repeat for multiple fills",
    )
    parser.add_argument("--tolerance", type=int, default=45)
    parser.add_argument("--out", type=Path, default=None)
    args = parser.parse_args()

    seeds = args.seed or [[0.5, 0.4]]
    for seed in seeds:
        if not (0 <= seed[0] <= 1 and 0 <= seed[1] <= 1):
            raise SystemExit("--seed values must be between 0 and 1")

    photo = ImageOps.exif_transpose(Image.open(args.photo)).convert("RGB")
    full_size = photo.size

    work = photo.copy()
    work.thumbnail((640, 640), Image.Resampling.LANCZOS)

    arr = np.asarray(work)
    sentinel = next(
        (
            candidate
            for candidate in _SENTINELS
            if not np.any(np.all(arr == np.array(candidate, dtype=np.uint8), axis=-1))
        ),
        None,
    )
    if sentinel is None:
        raise SystemExit("Could not find an unused sentinel color")

    sentinel_arr = np.array(sentinel, dtype=np.uint8)
    filled = np.zeros((work.height, work.width), dtype=bool)
    for seed in seeds:
        x = int(seed[0] * (work.width - 1))
        y = int(seed[1] * (work.height - 1))
        trial = work.copy()
        ImageDraw.floodfill(trial, (x, y), sentinel, thresh=args.tolerance)
        filled |= np.all(np.asarray(trial) == sentinel_arr, axis=-1)

    mask = Image.fromarray((filled * 255).astype(np.uint8), "L")
    mask = mask.resize(full_size, Image.Resampling.NEAREST)
    mask = mask.filter(ImageFilter.GaussianBlur(radius=max(1.5, full_size[0] / 500)))

    out = args.out or args.photo.with_name(f"{args.photo.stem}_mask.png")
    mask.save(out)

    coverage = float((np.asarray(mask) > 127).mean()) * 100
    print(f"mask saved: {out} ({coverage:.1f}% of image)")
    if coverage > 85:
        print("warning: mask covers most of the photo — lower --tolerance")
    elif coverage < 1:
        print("warning: mask is almost empty — raise --tolerance or move --seed")


if __name__ == "__main__":
    main()
