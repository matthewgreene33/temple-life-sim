"""Pose checks that run without ray marching or opening Godot."""
import unittest

import numpy as np

import beast_mantis as mantis


class MantisMotion(unittest.TestCase):
    def test_anticipation_release_and_follow_through(self):
        for anim in ("scythe", "praying"):
            poses = [mantis.model(anim, i) for i in range(mantis.NF)]
            for arm in ("arm_left", "arm_right") if anim == "praying" else ("arm_left",):
                wrist = np.array([p[arm][2].args[1] for p in poses])
                tips = np.array([p[arm][4].args[1] for p in poses])
                distance = np.linalg.norm(np.diff(tips, axis=0), axis=1)
                self.assertLess(wrist[1, 2], wrist[0, 2], anim)
                self.assertLess(wrist[2, 2], wrist[0, 2], anim)
                self.assertGreater(distance[2], 3 * max(distance[:2]), anim)
                self.assertEqual(tips[:, 2].argmax(), 3, anim)
                self.assertGreater(tips[3, 2], tips[4, 2])
                self.assertGreater(tips[4, 2], tips[5, 2])
                self.assertLess(tips[4, 1], tips[3, 1], "follow through below contact")

    def test_feet_and_leg_lengths(self):
        for sign in (-1, 1):
            for rear in (False, True):
                def joints(anim, f):
                    return mantis.leg(sign, rear, mantis.pose(anim, f)[0], anim, f)

                def lengths(points):
                    return np.linalg.norm(np.diff(points, axis=0), axis=1)

                rest = joints("idle", 0)
                for anim in mantis.ANIMS:
                    for f in range(mantis.NF):
                        links = joints(anim, f)
                        np.testing.assert_allclose(lengths(links), lengths(rest))
                        if anim != "move":
                            np.testing.assert_array_equal(links[-1], rest[-1])
                        else:
                            foot = links[-1]
                            nxt = joints(anim, (f+1) % mantis.NF)[-1]
                            if foot[1] == nxt[1] == 1:
                                self.assertAlmostEqual(foot[2] - nxt[2], 4)


if __name__ == "__main__":
    unittest.main()
