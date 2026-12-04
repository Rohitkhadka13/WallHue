"""Generate wall masks with SegFormer-B0 (ADE20K) via ONNX Runtime.

Dev-only helper: install `onnxruntime` (see requirements-dev.txt). The model
(~15 MB) is downloaded on first use and cached in assets/models/.

Usage:
    python -m scripts.auto_mask samples/room.jpg
"""

from __future__ import annotations

import argparse
import urllib.request
from pathlib import Path

import numpy as np
from PIL import Image, ImageFilter, ImageOps

from app.services.renderer import rgb_to_lab

MODEL_URL = (
    "https://huggingface.co/Xenova/segformer-b0-finetuned-ade-512-512"
    "/resolve/main/onnx/model.onnx"
)
MODEL_PATH = (
    Path(__file__).resolve().parent.parent
    / "assets"
    / "models"
    / "segformer_b0_ade.onnx"
)
WALL_CLASS = 0  # ADE20K: 0 = wall
MEAN = np.array([0.485, 0.456, 0.406], dtype=np.float32)
STD = np.array([0.229, 0.224, 0.225], dtype=np.float32)


def ensure_model() -> None:
    if MODEL_PATH.exists():
        return
    MODEL_PATH.parent.mkdir(parents=True, exist_ok=True)
    print(f"downloading model (~15 MB) to {MODEL_PATH} ...")
    urllib.request.urlretrieve(MODEL_URL, MODEL_PATH)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("photo", type=Path)
    parser.add_argument(
        "--seed",
        nargs=2,
        type=float,
        default=None,
        metavar=("X", "Y"),
        help="point on the wall (fractions of width/height) used as the color reference",
    )
    parser.add_argument(
        "--chroma-tolerance",
        type=float,
        default=22.0,
        help="max a/b distance from the reference wall color (default: 22)",
    )
    parser.add_argument("--out", type=Path, default=None)
    args = parser.parse_args()

    ensure_model()

    import onnxruntime as ort

    session = ort.InferenceSession(str(MODEL_PATH), providers=["CPUExecutionProvider"])
    input_name = session.get_inputs()[0].name

    photo = ImageOps.exif_transpose(Image.open(args.photo)).convert("RGB")
    small = photo.resize((512, 512), Image.Resampling.BILINEAR)
    raw = np.asarray(small, dtype=np.float32) / 255.0
    pixels = (raw - MEAN) / STD
    tensor = np.transpose(pixels, (2, 0, 1))[None].astype(np.float32)

    logits = session.run(None, {input_name: tensor})[0]
    labels = logits[0].argmax(axis=0).astype(np.uint8)
    wall_mask_img = Image.fromarray(
        (labels == WALL_CLASS).astype(np.uint8) * 255, "L"
    ).resize((512, 512), Image.Resampling.NEAREST)
    wall_mask = np.asarray(wall_mask_img) > 127

    # The model sometimes labels floors or ceilings as "wall". Keep only
    # pixels whose chroma matches the reference wall color.
    lab = rgb_to_lab(raw)
    if args.seed:
        x = min(int(args.seed[0] * (lab.shape[1] - 1)), lab.shape[1] - 1)
        y = min(int(args.seed[1] * (lab.shape[0] - 1)), lab.shape[0] - 1)
        reference = lab[y, x, 1:]
    elif wall_mask.any():
        reference = np.median(lab[wall_mask][:, 1:], axis=0)
    else:
        reference = None

    if reference is not None:
        chroma_distance = np.sqrt(((lab[..., 1:] - reference) ** 2).sum(axis=-1))
        wall_mask &= chroma_distance < args.chroma_tolerance

    wall = wall_mask.astype(np.uint8) * 255
    mask = Image.fromarray(wall, "L").resize(photo.size, Image.Resampling.BILINEAR)
    mask = mask.point(lambda value: 255 if value > 127 else 0)
    mask = mask.filter(ImageFilter.GaussianBlur(radius=max(1.5, photo.width / 600)))

    out = args.out or args.photo.with_name(f"{args.photo.stem}_mask.png")
    mask.save(out)

    coverage = float((np.asarray(mask) > 127).mean()) * 100
    print(f"mask saved: {out} ({coverage:.1f}% of image)")


if __name__ == "__main__":
    main()
