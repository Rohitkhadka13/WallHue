"""Generate seamless wall textures for the texture renderer.

All tiles are procedural originals released under CC0 (public domain), so the
project ships with no licensing strings attached.

Usage:
    python -m scripts.make_textures
"""

from __future__ import annotations

import json
from pathlib import Path

import numpy as np
from PIL import Image

SIZE = 512
OUT_DIR = Path(__file__).resolve().parent.parent / "assets" / "textures"


def periodic_noise(
    rng: np.random.Generator,
    size: int,
    cutoff_x: float,
    cutoff_y: float,
    octaves: int = 3,
) -> np.ndarray:
    """Band-limited noise on a periodic FFT domain, so the tile is seamless."""
    noise = rng.standard_normal((size, size))
    spectrum = np.fft.fft2(noise)
    fy = np.fft.fftfreq(size)[:, None]
    fx = np.fft.fftfreq(size)[None, :]

    result = np.zeros((size, size))
    amplitude = 1.0
    for octave in range(octaves):
        cx = cutoff_x * (2**octave)
        cy = cutoff_y * (2**octave)
        lowpass = np.exp(-((fx / cx) ** 2 + (fy / cy) ** 2))
        layer = np.real(np.fft.ifft2(spectrum * lowpass))
        layer /= layer.std() + 1e-9
        result += layer * amplitude
        amplitude *= 0.55

    result -= result.mean()
    result /= result.std() + 1e-9
    return result


def grain(rng: np.random.Generator, size: int, amount: float) -> np.ndarray:
    return rng.standard_normal((size, size)) * amount


def make_plaster(rng: np.random.Generator) -> np.ndarray:
    base = np.array([214, 205, 190], dtype=np.float32)
    detail = periodic_noise(rng, SIZE, 0.045, 0.045, octaves=4) * 4.0
    fine = grain(rng, SIZE, 1.1)
    return base[None, None, :] + (detail + fine)[..., None]


def make_linen(rng: np.random.Generator) -> np.ndarray:
    base = np.array([216, 208, 194], dtype=np.float32)
    coords = np.arange(SIZE)
    weave = np.sin(2 * np.pi * coords / 8.0)
    cross = weave[None, :] * weave[:, None] * 4.2
    slub = periodic_noise(rng, SIZE, 0.015, 0.22, octaves=3) * 2.4
    fine = grain(rng, SIZE, 0.9)
    return base[None, None, :] + (cross + slub + fine)[..., None]


def make_concrete(rng: np.random.Generator) -> np.ndarray:
    base = np.array([188, 184, 176], dtype=np.float32)
    mottle = periodic_noise(rng, SIZE, 0.07, 0.07, octaves=4) * 5.2
    fine = grain(rng, SIZE, 1.6)
    return base[None, None, :] + (mottle + fine)[..., None]


def make_grasscloth(rng: np.random.Generator) -> np.ndarray:
    base = np.array([203, 188, 158], dtype=np.float32)
    # Long horizontal correlation, fine vertical detail = horizontal fibers.
    fibers = periodic_noise(rng, SIZE, 0.012, 0.30, octaves=3) * 4.6
    coords = np.arange(SIZE)
    thread = np.sin(2 * np.pi * coords / 3.0)[:, None] * 1.6
    fine = grain(rng, SIZE, 1.0)
    return base[None, None, :] + (fibers + thread + fine)[..., None]


def save_tile(name: str, array: np.ndarray) -> tuple[str, str]:
    pixels = np.clip(array, 0, 255).astype(np.uint8)
    image = Image.fromarray(pixels, "RGB")

    tile_path = OUT_DIR / f"{name}.jpg"
    image.save(tile_path, "JPEG", quality=90, optimize=True)

    thumb = image.resize((192, 192), Image.Resampling.LANCZOS)
    thumb_path = OUT_DIR / f"{name}_thumb.jpg"
    thumb.save(thumb_path, "JPEG", quality=88, optimize=True)

    average = pixels.reshape(-1, 3).mean(axis=0).round().astype(int)
    avg_hex = "#{:02X}{:02X}{:02X}".format(*average)
    return tile_path.name, avg_hex


def main() -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    rng = np.random.default_rng(20261121)

    specs = [
        ("lime-plaster", "Lime plaster", "plaster", make_plaster, 1.0),
        ("washed-linen", "Washed linen", "fabric", make_linen, 1.0),
        ("soft-concrete", "Soft concrete", "concrete", make_concrete, 1.2),
        ("grasscloth", "Grasscloth", "natural", make_grasscloth, 0.9),
    ]

    textures = []
    for texture_id, name, category, builder, default_scale in specs:
        file_name, avg_hex = save_tile(texture_id, builder(rng))
        textures.append(
            {
                "id": texture_id,
                "name": name,
                "category": category,
                "file": file_name,
                "thumb": f"{texture_id}_thumb.jpg",
                "avg_color": avg_hex,
                "default_scale": default_scale,
            }
        )
        print(f"{texture_id}: {avg_hex}")

    manifest = {"version": 1, "textures": textures}
    (OUT_DIR / "manifest.json").write_text(
        json.dumps(manifest, indent=2) + "\n", encoding="utf-8"
    )

    (OUT_DIR / "LICENSE.txt").write_text(
        "The textures in this folder were generated procedurally for Wallhue\n"
        "and are released under CC0 1.0 (public domain dedication).\n"
        "https://creativecommons.org/publicdomain/zero/1.0/\n",
        encoding="utf-8",
    )
    print(f"manifest: {OUT_DIR / 'manifest.json'}")


if __name__ == "__main__":
    main()
