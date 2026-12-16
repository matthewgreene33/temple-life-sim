# Accepted restored checkpoint (15 December 2026)

This is the exact user-supplied Mantis_Restored_Checkpoint (1).zip, split into 13 binary parts for transport. All 1,563 regular files are preserved, including galleries and tests. SHA-256 of the original ZIP: e6d36eade8b9d2b82ce4bf7e05265eaa69469d4d9b11476d0dcfbbfc92fbfef1 (25,491,171 bytes).

Run python restore.py from this directory. It reconstructs and verifies the archive and extracts it into a new directory without overwriting the original reference archive. The directly browsable source at ../../restored is the same supplied code, but the full extracted package includes all galleries and fixtures.

Matthew accepted this package as the authoritative Mantis art development baseline. See docs/APPROVAL.md and docs/OUTSTANDING.md inside the restored package. No changes to the original package, game runtime or gameplay; no merge. Original reference boards and earlier checkpoint history are retained. No diffusion, image generation, mirrored facings or static substitutes. Amber Mosaic and Viper head remain excluded from default randomization; Fire/Frost study materials excluded. Only Matthew approves art.

Verification in chat: 23 tests passed, 0 failed; 151 golden renders matched. To repeat: pip install -r requirements.txt; python tests/run_tests.py; python generate.py --preset ruby_duelist --out out.
