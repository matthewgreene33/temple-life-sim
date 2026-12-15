"""Make an alternate Mantis shading study from the original review sheet."""
from pathlib import Path
from shutil import copyfile

import numpy as np
from PIL import Image

from sdf3d import index_to_grey, normal_to_rgb


def build():
    source = Path(__file__).resolve().parents[1] / "generated/beasts/mantis_preview"
    dest = source.with_name("mantis_flat_preview")
    dest.mkdir(parents=True, exist_ok=True)
    indices = np.asarray(Image.open(source / "body.png"))[..., 0] // 16
    # Three broad tone bands. Preserve transparent, outline and special slots.
    ramp = np.arange(16, dtype=np.uint8)
    ramp[2:7] = [3, 3, 5, 5, 6]
    Image.fromarray(index_to_grey(ramp[indices])).save(dest / "body.png")

    # Soften the relief under the diorama lights without changing the silhouette.
    normals = np.asarray(Image.open(source / "body_n.png"))[..., :3] / 127.5 - 1
    normals *= .32
    normals[..., 2] += .68
    normals /= np.linalg.norm(normals, axis=-1, keepdims=True)
    Image.fromarray(normal_to_rgb(normals, indices > 0)).save(dest / "body_n.png")
    copyfile(source / "sheet.json", dest / "sheet.json")


if __name__ == "__main__":
    build()
