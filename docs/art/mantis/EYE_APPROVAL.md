# Mantis eye reconstruction — art approval

2026-12-15: The user approved all four targeted refinements ("These all pass"): Bloodshot, Spiral (Swirl), Star Pupil, and Ringed, as shown in the original / previous / new front and side comparisons. Use `source/mantis_eye_fit_v2.py` at commit e03993046278d8a28ec48ccac452da22ce65921a for these four styles. The other 20 styles delegate unchanged to `source/mantis_eye_fit.py` at commit 0d02f148747b910b880292b6dd28a4ebaa164f94, with `eye_rules.b64` preserved at dca8496dc87041db6fc778de65c0b9433d8b1931. User specifically praised Cross Pupil and its 3D appearance. Preserve the rounded eye geometry, protected outlines and eye-local markings; do not revert to the rejected melting-eye reconstruction. Treat the 24-style eye catalogue as the accepted art baseline. This is static art approval, not full animation or Godot integration verification. Approved head geometry remains unchanged.

## Final session correction
Amber Mosaic is pending explicit reapproval. Exclude it from randomized generation until the user approves it. Preserve its source for comparison. Do not imply approval of this style.
