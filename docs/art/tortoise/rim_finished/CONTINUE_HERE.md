# Continue Great Tortoise — Review 17, eye foundation correction pending

Current source: this directory on branch claude/great-tortoise. Read EYE_DIAGNOSTICS_HANDOFF.md and EYE_REVIEW_17.md first; REVIEW_16_HANDOFF.md preserves the previous anatomy/material decisions. START_HERE.md and older reviews are historical. Disciple design discussion is separate (docs/disciple-stat-review.md); no gameplay changes were made.

The art director returned to eyes and supplied the original nine-head Amber Round comparison. Eyes are their own layer. Ten natural styles must be finalized before supernatural eyes. Current ten candidates are NOT approved. No eye geometry correction has been completed. Start with a single Amber Round style across every natural head, individually fit eye sockets and gaze, improve geometric eyelid curvature and native pupil readability without making all eyes huge. Compare battle, side, and front views; use genuine SDF captures, show inline enlarged nearest-neighbor and native scale. Preserve other approved layers.

Reproduction: from this directory run `python eye_review.py` for the ten styles on Loggerhead, or `python eye_baseline.py` for nine heads in three views and metrics. Use `--heads loggerhead` for a quick baseline smoke test. This new script is a comparable baseline recreation, not the exact historic diagnostic-overlay script. It counts visible eye geometry and exact iris-palette pixels, not hidden geometry. Smoke test passed on Loggerhead, three views. Full matrix remains pending.

Source verification: all 22 non-PNG files in the locally restored Review 17 engine match Git blob hashes at 15cf160527d056be4dea5718d3f9ea9ab3e2e200. Earlier archives remain intact. This checkpoint adds a tested baseline reproduction script and updated resumption notes; historical local PNGs and ZIPs have not all been transferred. No gameplay or generator geometry edits in this checkpoint.

No diffusion. Matthew remains final art approver. Legs, claws and shared walk remain preserved; full animated clearance is outstanding. Next after eyes: tails, fantasy heads, additional skin relief, plastron, accessories and animations, subject to direction.

## Animation Review 21
Read [ATTACK_REVIEW_21_HANDOFF.md](ATTACK_REVIEW_21_HANDOFF.md) for the experimental bite, mirrored foreleg swipes, scratch and exact five presets. Preserve it as a prototype only; no art approval, decapitation implementation or gameplay integration. Eye foundation remains pending.
