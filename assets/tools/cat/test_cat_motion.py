"""Pose checks for the Great Cat that run without ray marching or opening Godot."""
import unittest

import numpy as np

import beast_cat as cat

LEGS = [(kind, s) for kind in ("front", "rear") for s in (1, -1)]


def paw(anim, f, key):
    return cat.rig(anim, f)["legs"][key][3]


class CatMotion(unittest.TestCase):
    def test_leg_bones_keep_their_length(self):
        for anim in cat.ANIMS:
            for f in range(cat.NF):
                for key in LEGS:
                    hip, knee, ankle, _ = cat.rig(anim, f)["legs"][key]
                    L = cat.LEGS[key[0]]
                    self.assertAlmostEqual(np.linalg.norm(knee - hip), L["l1"], 4, (anim, f, key))
                    self.assertAlmostEqual(np.linalg.norm(ankle - knee), L["l2"], 4, (anim, f, key))

    def test_planted_paws_stay_put(self):
        rest = {k: paw("idle", 0, k) for k in LEGS}
        planted = {"idle": range(6), "bite": range(6), "claws": range(6), "pounce": range(3)}
        for anim, frames in planted.items():
            for f in frames:
                for k in LEGS:
                    if anim == "claws" and k == ("front", 1):
                        continue      # the striking paw
                    np.testing.assert_allclose(paw(anim, f, k), rest[k], err_msg=f"{anim} {f} {k}")

    def test_walk_paws_travel_evenly_while_down(self):
        for k in LEGS:
            down = 0
            for f in range(cat.NF):
                a, b = paw("move", f, k), paw("move", (f + 1) % cat.NF, k)
                if np.isclose(a[1], cat.LEGS[k[0]]["paw"][1]) and np.isclose(b[1], cat.LEGS[k[0]]["paw"][1]):
                    self.assertAlmostEqual(a[2] - b[2], 3.0, 4)
                    down += 1
            self.assertEqual(down, 3, f"{k} is planted for four frames")

    def test_pounce_gathers_then_leaps(self):
        body = np.array([cat.body_pose("pounce", f)["shift"] for f in range(cat.NF)])
        self.assertLess(body[1, 1], body[0, 1], "crouch")
        self.assertLess(body[2, 1], body[0, 1], "held crouch")
        reach = np.array([paw("pounce", f, ("front", 1)) for f in range(cat.NF)])
        step = np.linalg.norm(np.diff(reach, axis=0), axis=1)
        self.assertGreater(step[2], 3 * max(step[:2].max(), 1e-3), "the leap is the big move")
        self.assertEqual(reach[:, 2].argmax(), 3, "paws reach furthest in the air")
        self.assertLess(reach[4, 1], reach[3, 1], "lands after the leap")

    def test_claws_wind_up_strike_and_follow_through(self):
        tip = np.array([paw("claws", f, ("front", 1)) for f in range(cat.NF)])
        self.assertLess(tip[1, 2], tip[0, 2], "paw drawn back")
        self.assertGreater(tip[2, 1], tip[0, 1], "paw raised")
        step = np.linalg.norm(np.diff(tip, axis=0), axis=1)
        self.assertGreater(step[2], 1.4 * max(step[:2]), "the rake is the big move")
        self.assertEqual(tip[:, 2].argmax(), 3)
        self.assertLess(tip[4, 1], tip[3, 1], "follow-through comes down")
        self.assertGreater(tip[3, 2], tip[4, 2])
        self.assertGreater(tip[4, 2], tip[5, 2])

    def test_bite_draws_back_then_lunges(self):
        skull = np.array([cat.rig("bite", f)["skull"] for f in range(cat.NF)])
        gape = [cat.body_pose("bite", f)["gape"] for f in range(cat.NF)]
        self.assertLess(skull[2, 2], skull[0, 2], "head drawn back")
        self.assertEqual(skull[:, 2].argmax(), 3)
        self.assertEqual(int(np.argmax(gape)), 3, "jaws widest on the bite")
        self.assertLess(gape[4], 0.2, "jaws snap shut")


if __name__ == "__main__":
    unittest.main()
