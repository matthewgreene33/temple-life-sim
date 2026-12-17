# Mantis checkpoint — December 16, 2026

Start here for this session's work. The Claude restored checkpoint remains preserved at c60ea25d0eefa0fd9b1614ccee12e4053a524fb5. Branch: codex/mantis-layers.

- [Active procedural engine and approved material pool](restored/)
- [Approval record](restored/docs/APPROVAL.md)
- [Design decisions, strategies, unapproved experiments and future work](Uncommitted/2026-12-16/STATUS.md)
- [Experimental source and historical animation configurations](Uncommitted/2026-12-16/)
- [Jaw audit, material previews, build breakdowns and archived review files](reviews/2026-12-16/)
- [Archive manifest with original SHA-256 hashes](CHECKPOINT_2026-12-16.json)

All four preservation archives are stored as numbered binary parts to accommodate transfer constraints. Run `python docs/art/mantis/restore_dec16_archives.py` after cloning to concatenate and SHA-256 verify them; the original ZIPs are reconstructed without recompression. Extract only in a scratch directory. Some scripts use original sandbox paths and may need path adjustments.

Approved: 24 primary materials (including Royal Sapphire and Hollow Night), Thousand-Eyed retirement, Domed jaw socket repair. Custom per-accessory override is reserved for a potential builder and has not been added to the active random generator. Spiral eye shader, grooming and shadow animations remain isolated. No gameplay or Godot runtime changes.

Validation: targeted jaw regression passed 2,400 combinations and 4,800 roots/tips; 10,000 current preview seed rolls confirmed 429 Royal Sapphire, 399 Hollow Night, 0 Thousand-Eyed primary. Three intentionally affected historical seed golden hashes were updated after the Domed fix and two added materials got new hashes. Prior hashes and exact deltas are archived. Full 161-render regression suite has not yet been rerun in this checkpoint. Older matrices may describe historical status; use the current approval record and generator rules for current status.
