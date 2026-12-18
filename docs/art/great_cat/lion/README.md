# Lion body study

Study 11 awaits art direction. The earlier A, B and C studies did not pass the initial review. All revisions remain available. Nothing here is registered for gameplay.

[Body at 6×](review/Lion.png) · [Level silhouette](review/Silhouette.png) · [Four game facings plus quarter view](review/Facings.png) · [Game size preview](review/Sizes.png)

## What to look for

One unmaned adult lion pauses in a long step. The chest sits low between the forearms. The shoulder blade rolls forward into the reaching limb. The haunch stays broad down through the stifle, with the heel set back and raised. The two middle toes project past the outer pair. A short dark tuft finishes the tail. The brows and sockets are part of the skull. There are no eyes, eye shaders or mane layers.

The large plate uses lower inspection cameras. The first panel is 6° off a pure side view, at 9° elevation, to show how the feet are staggered. The silhouette uses a separate level 90° view. The game plate uses the original Mantis pitch of 24° and independently marches yaw 0°, −90°, +90°, 180° and −51°. Looking from above, the hindquarters rise behind the head and some legs occlude one another. The game sizes are nearest-pixel previews using the existing 1.35, 1.8 and 2.4 multipliers at unit viewport zoom. These are offline renders. The 160 × 128 cell leaves room for the long tail. There is no change to game clearance or scale.

## Study history

| Folder | Reason for keeping the study |
| --- | --- |
| 05_stride | First section-based lion. The rough contact sheet clips some panels. The individual sprites have full margins. |
| 06_weight | Greater wrist and toe mass. The positive three-quarter angle hid the far legs. |
| 07_prowl | Lower neck and more reach. The opposite review camera separates the limbs. |
| 08_lion | Raised chin, rounded paws, smoother back. The tail overlapped a hind leg in the rear view. |
| 09_stride | Wider stance and revised hind leg. The tail curled too tightly in projection. |
| 10_lion | Rebalanced the tail in space. The upper ear rims blended into the torso from above. |
| 11_ear_rim | Widened the ear cups and adjusted the edge of the lip. Current study. |

## Rebuild from the lion directory

Use Python 3.12 and the packages in requirements.txt. Each study contains a complete source snapshot, pose.json, original camera buffers and native images. Use a fresh destination so the original captures remain available.

```sh
python 11_ear_rim/capture.py ../lion-rebuild
python 11_ear_rim/ink.py ../lion-rebuild
python boards.py --src ../lion-rebuild --out ../lion-plates
python check.py --rebuilt ../lion-rebuild
```

For an earlier study, use its own capture.py and ink.py in the first two commands. Each ink.py also generates its original proof.png. The individual sprites, not the proof layout, define each capture. The last two commands above target study 11. Plate typography uses Georgia and Segoe UI on Windows with a fallback elsewhere. Font changes affect captions only.

## How it works

The Mantis camera, raymarcher, normal calculation, smooth union and image encoders come from the project’s unchanged sdf3d.py. The model in sculpt.py and lion.py defines the shape in three dimensions. Signed fields for continuous elliptical cross-sections, angular cheek and shoulder volumes, subtracted ear cups, pads and a curved taper are combined on a quarter-unit grid in field.py. The distance estimate is approximate around changes in cross-section. The marcher takes reduced steps and samples the field by trilinear interpolation. All ten cameras use the same field, pose and light convention.

Each NPZ stores the hit map for nine samples per pixel and the corresponding hit positions, depths, normals, material region IDs, occlusion and light. The ID map records the dominant contributing region. These are useful landmarks for later layer work. They do not provide independent hidden surfaces or animation. ink.py resolves shades, contact shadows, overlapping forms and a small palette. Each view has a color PNG, a grey index PNG ending in _i and a camera normal PNG ending in _n. The four boards use only native sprites, nearest-pixel enlargement and alpha silhouettes.

check.py verifies the archive hashes, masks, camera settings, normals, margins and separate ground contacts. It can compare every stored array and native sprite against a fresh capture. These checks describe a static pose only. They do not test gait or establish approval.

## Observation references

The design follows the [original Mantis body](https://github.com/matthewgreene33/temple-life-sim/commit/78fe4a2bf298bb207782ca48233f87e9e3073682). The landmark references were [a male lion walking](https://commons.wikimedia.org/wiki/File:Lion_%28Panthera_leo%29_%2852496506685%29.jpg) and [a lioness seen from the front](https://commons.wikimedia.org/wiki/File:Lioness_%28Panthera_leo%29_%2852738180803%29.jpg) by Bernard Dupont, plus [a side profile by Derek Keats](https://commons.wikimedia.org/wiki/File:African_lion,_Panthera_leo_at_Krugersdorp_Game_Park,_South_Africa_%2830933135570%29.jpg). The photographs were viewed for proportions. No photograph is used as render input or distributed in the archive.
