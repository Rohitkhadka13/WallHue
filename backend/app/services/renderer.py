"""Luminance-preserving wall recolor and texture rendering.

The wall's L channel (shadows, lighting, texture) is kept. Chromaticity (a/b)
is replaced with the target paint color, and the lightness is scaled so the
painted wall matches the target color's lightness while preserving contrast.
"""

from __future__ import annotations

import math
from pathlib import Path

import numpy as np
from PIL import Image, ImageColor, ImageFilter

from ..config import MASK_FEATHER_RATIO

# --- color space -----------------------------------------------------------

_RGB_TO_XYZ = np.array(
    [
        [0.4124564, 0.3575761, 0.1804375],
        [0.2126729, 0.7151522, 0.0721750],
        [0.0193339, 0.1191920, 0.9503041],
    ],
    dtype=np.float32,
)
_XYZ_TO_RGB = np.linalg.inv(_RGB_TO_XYZ).astype(np.float32)
_WHITE = np.array([0.95047, 1.0, 1.08883], dtype=np.float32)
_DELTA = 6.0 / 29.0


def srgb_to_linear(rgb: np.ndarray) -> np.ndarray:
    return np.where(rgb <= 0.04045, rgb / 12.92, ((rgb + 0.055) / 1.055) ** 2.4)


def linear_to_srgb(rgb: np.ndarray) -> np.ndarray:
    rgb = np.clip(rgb, 0.0, 1.0)
    return np.where(
        rgb <= 0.0031308,
        rgb * 12.92,
        1.055 * np.power(rgb, 1.0 / 2.4) - 0.055,
    )


def rgb_to_lab(rgb: np.ndarray) -> np.ndarray:
    """float32 HxWx3 sRGB in [0, 1] -> float32 HxWx3 CIELAB."""
    linear = srgb_to_linear(rgb)
    xyz = (linear @ _RGB_TO_XYZ.T) / _WHITE
    f = np.where(xyz > _DELTA**3, np.cbrt(xyz), xyz / (3 * _DELTA**2) + 4.0 / 29.0)
    lightness = 116.0 * f[..., 1] - 16.0
    a = 500.0 * (f[..., 0] - f[..., 1])
    b = 200.0 * (f[..., 1] - f[..., 2])
    return np.stack([lightness, a, b], axis=-1).astype(np.float32)


def lab_to_rgb(lab: np.ndarray) -> np.ndarray:
    """float32 HxWx3 CIELAB -> float32 HxWx3 sRGB in [0, 1]."""
    lightness, a, b = lab[..., 0], lab[..., 1], lab[..., 2]
    fy = (lightness + 16.0) / 116.0
    fx = fy + a / 500.0
    fz = fy - b / 200.0
    f = np.stack([fx, fy, fz], axis=-1)
    xyz = np.where(f > _DELTA, f**3, 3.0 * _DELTA**2 * (f - 4.0 / 29.0)) * _WHITE
    linear = xyz @ _XYZ_TO_RGB.T
    return np.clip(linear_to_srgb(linear), 0.0, 1.0).astype(np.float32)


def hex_to_lab(value: str) -> np.ndarray:
    rgb = np.array(ImageColor.getrgb(value)[:3], dtype=np.float32) / 255.0
    return rgb_to_lab(rgb.reshape(1, 1, 3))[0, 0]


# --- image helpers ---------------------------------------------------------


def load_photo(photo_path: Path) -> np.ndarray:
    with Image.open(photo_path) as img:
        rgb = np.asarray(img.convert("RGB"), dtype=np.float32) / 255.0
    return rgb


def load_mask(mask_path: Path, size: tuple[int, int]) -> np.ndarray:
    with Image.open(mask_path) as img:
        mask = img.convert("L")
    if mask.size != size:
        mask = mask.resize(size, Image.Resampling.NEAREST)
    radius = max(1.5, size[0] * MASK_FEATHER_RATIO)
    mask = mask.filter(ImageFilter.GaussianBlur(radius=radius))
    return np.asarray(mask, dtype=np.float32) / 255.0


def _to_image(rgb: np.ndarray) -> Image.Image:
    data = (np.clip(rgb, 0.0, 1.0) * 255.0 + 0.5).astype(np.uint8)
    return Image.fromarray(data, "RGB")


def _scale_lightness(
    lab: np.ndarray,
    mask: np.ndarray,
    target_l: float,
    strength: float,
    headroom: float = 0.0,
) -> np.ndarray:
    """Shift the wall's lightness toward the target while keeping its shading.

    The wall's 2nd-98th percentile lightness range is remapped so it fits
    between 2 and 98 (minus any headroom reserved for texture detail). That
    keeps shadows and highlights readable instead of clipping a light paint to
    pure white.
    """
    core = mask > 0.5
    if not core.any():
        core = mask > 0.05
    if not core.any():
        return lab

    values = lab[..., 0][core]
    mean_l = float(values.mean())
    low = float(np.percentile(values, 2))
    high = float(np.percentile(values, 98))

    floor = 2.0 + headroom
    ceiling = 98.0 - headroom
    target = float(np.clip(target_l, floor, ceiling))

    scale = 1.0
    if target > mean_l and high > mean_l:
        scale = (ceiling - target) / (high - mean_l)
    elif target < mean_l and mean_l > low:
        scale = (target - floor) / (mean_l - low)
    scale = float(np.clip(scale, 0.15, 1.0))

    remapped = target + (lab[..., 0] - mean_l) * scale
    out = lab.copy()
    out[..., 0] = np.clip(
        lab[..., 0] * (1.0 - strength) + remapped * strength, 0.0, 100.0
    )
    return out


def _composite(rgb: np.ndarray, recolored: np.ndarray, mask: np.ndarray) -> Image.Image:
    m = mask[..., None]
    return _to_image(rgb * (1.0 - m) + recolored * m)


# --- public renderers ------------------------------------------------------


def render_color(
    photo_path: Path,
    mask_path: Path,
    color: str,
    strength: float = 1.0,
) -> Image.Image:
    rgb = load_photo(photo_path)
    height, width = rgb.shape[:2]
    mask = load_mask(mask_path, (width, height))
    lab = rgb_to_lab(rgb)
    target = hex_to_lab(color)

    adjusted = _scale_lightness(lab, mask, float(target[0]), strength)
    adjusted[..., 1] = lab[..., 1] * (1.0 - strength) + target[1] * strength
    adjusted[..., 2] = lab[..., 2] * (1.0 - strength) + target[2] * strength

    return _composite(rgb, lab_to_rgb(adjusted), mask)


def render_texture(
    photo_path: Path,
    mask_path: Path,
    tile_path: Path,
    scale: float = 1.0,
    strength: float = 0.55,
    tint: str | None = None,
    tint_strength: float = 1.0,
) -> Image.Image:
    rgb = load_photo(photo_path)
    height, width = rgb.shape[:2]
    mask = load_mask(mask_path, (width, height))
    lab = rgb_to_lab(rgb)

    tile_size = max(64, int(round(width * 0.10 * max(scale, 0.01))))
    with Image.open(tile_path) as img:
        tile = img.convert("L").resize((tile_size, tile_size), Image.Resampling.LANCZOS)
        tile_rgb = img.convert("RGB").resize((1, 1), Image.Resampling.BOX)

    detail = np.asarray(tile, dtype=np.float32) / 255.0
    detail -= detail.mean()
    std = float(detail.std())
    detail = detail / (std if std > 1e-6 else 1.0) * 0.5

    reps_y = math.ceil(height / tile_size)
    reps_x = math.ceil(width / tile_size)
    tiled = np.tile(detail, (reps_y, reps_x))[:height, :width]

    if tint:
        base = hex_to_lab(tint)
    else:
        base_rgb = np.asarray(tile_rgb, dtype=np.float32) / 255.0
        base = rgb_to_lab(base_rgb.reshape(1, 1, 3))[0, 0]

    adjusted = _scale_lightness(
        lab, mask, float(base[0]), tint_strength, headroom=12.0 * strength + 1.0
    )
    adjusted[..., 0] = np.clip(adjusted[..., 0] + tiled * (12.0 * strength), 0.0, 100.0)
    adjusted[..., 1] = lab[..., 1] * (1.0 - tint_strength) + base[1] * tint_strength
    adjusted[..., 2] = lab[..., 2] * (1.0 - tint_strength) + base[2] * tint_strength

    return _composite(rgb, lab_to_rgb(adjusted), mask)
