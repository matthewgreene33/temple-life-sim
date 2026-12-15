"""Regression checks for the generated Serpent eyes. Run with Python unittest."""
import unittest
from pathlib import Path

import numpy as np
from PIL import Image

import beast_snake as snake


class SerpentEyes(unittest.TestCase):
    def test_eye_sheets_follow_the_skull(self):
        # Compare complete slot maps, not just alpha. A solid yellow iris
        # with a missing slit still has exactly the expected silhouette.
        anchors = {}
        for row, (anim, facing) in enumerate((a, d) for a in snake.ANIMS for d in snake.FACINGS):
            cam = snake.Camera(snake.W, snake.H, snake.PIVOT, yaw=snake.FACINGS[facing],
                               pitch=24, scale=snake.SCALE, ss=2)
            for frame in range(snake.NF):
                pts, pose = snake.spine(anim, frame, facing)
                skull = pts[-1][0] + snake.V(pose['sway'] * 0.6, 2.2, 3.4)
                sx, sy, _ = cam.to_cam(skull)
                anchors[row, frame] = np.floor(snake.PIVOT + snake.V(sx, -sy) * snake.SCALE).astype(int)

        for layer in snake.EYES:
            count = int(layer.split('__')[0].split('_')[1])
            indices = np.asarray(Image.open(Path(snake.OUT) / (layer + '.png')))
            normal = np.asarray(Image.open(Path(snake.OUT) / (layer + '_n.png')))
            np.testing.assert_array_equal(indices[..., 3], normal[..., 3])
            reference = {}
            for (row, frame), anchor in anchors.items():
                facing = list(snake.FACINGS)[row % len(snake.FACINGS)]
                y, x = row * snake.H, frame * snake.W
                slots = indices[y:y+snake.H, x:x+snake.W, 0] // 16
                with self.subTest(layer=layer, row=row, frame=frame):
                    if facing == 'up':
                        self.assertFalse(slots.any())
                        continue
                    # Each contiguous vertical run of slot 9 is one pupil.
                    pupils = slots == 9
                    starts = pupils & ~np.roll(pupils, 1, axis=0)
                    expected = count if facing == 'down' else (count + 1) // 2
                    self.assertEqual(int(starts.sum()), expected)
                    # Every eye has a dark rim, an iris, a slit and a shine.
                    self.assertTrue({3, 8, 9, 14}.issubset(np.unique(slots)))
                    v, u = np.nonzero(slots)
                    local = list(zip(u - anchor[0], v - anchor[1], slots[v, u]))
                    self.assertEqual(local, reference.setdefault(facing, local))


if __name__ == '__main__':
    unittest.main()
