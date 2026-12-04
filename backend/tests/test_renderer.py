import numpy as np
from PIL import Image

from app.services.renderer import render_color


def _fixture(tmp_path):
    width, height = 160, 120
    arr = np.zeros((height, width, 3), dtype=np.uint8)
    arr[:, :80] = (210, 205, 195)
    arr[:, 80:] = (120, 60, 40)
    photo = tmp_path / "photo.jpg"
    Image.fromarray(arr).save(photo, quality=100)

    mask_arr = np.zeros((height, width), dtype=np.uint8)
    mask_arr[:, :80] = 255
    mask = tmp_path / "mask.png"
    Image.fromarray(mask_arr).save(mask)
    return photo, mask


def test_color_changes_only_the_masked_region(tmp_path):
    photo, mask = _fixture(tmp_path)
    rendered = np.asarray(render_color(photo, mask, "#2F6B4F", 1.0), dtype=np.int16)
    original = np.asarray(Image.open(photo), dtype=np.int16)

    r, g, b = rendered[20, 20]
    assert g > r + 10, "wall should turn green"
    assert g > b + 5
    assert g < 160, "dark green paint should darken the wall"

    # The unmasked object stays untouched away from the feathered edge.
    assert np.allclose(rendered[60, 130], original[60, 130], atol=1)

    # The mask edge is feathered, not a hard cut.
    assert not np.allclose(rendered[60, 79], original[60, 79], atol=2)


def test_zero_strength_is_identity(tmp_path):
    photo, mask = _fixture(tmp_path)
    rendered = np.asarray(render_color(photo, mask, "#2F6B4F", 0.0))
    original = np.asarray(Image.open(photo))
    assert np.allclose(rendered, original, atol=1)
