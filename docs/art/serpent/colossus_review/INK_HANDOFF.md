# Great Serpent — Living Ink correction
Owner noted the random Ink Cobra looked like charcoal. This local review ports the approved Mantis Living Ink B source, on branch claude/great-tortoise:
docs/art/mantis/restored/mantis/legacy/mantis_living_ink.py (blob 41eb6ad39cad06995a940febc7f9fe1e67423311).

- New living_ink.py uses the same seven-color wet palette and exact specular/reflection equation, with the same camera-space light.
- Replace active Ink smoke with physical tapered gravity drips, droplet ellipsoids, and thin ground pools; animated drip length and real 3D parent anchors. Full primary ink coats the hide, horns and spines; secondary Ink coats model-space rivulets with fewer drips/pools.
- Drip dimensions increased slightly for Serpent gameplay readability. Anchors adapted to the head/jaw, hood and raised body, rather than Mantis limbs; pools included as posed render geometry, not a persistent gameplay fluid simulation.
- All original legacy files and published source remain untouched. Old saved looks normalize the ink smoke overlay to new liquid geometry; darkness and mist still use smoke. No changes to approved anatomy, movement, Mantis or Tortoise. No GitHub push.
- The exact prior random cobra parameters are retained for the revised animation: head cobra, material ink, mist eyes, horns, spines, belly_wide. 18 actual battle animation frames plus side idle and two secondary stone+Ink views.
- Run python validate_catalog.py, then python ink_review/render_review.py. No Godot integration is claimed.
- Prior approved foundation and catalog review checkpoints remain authoritative for unchanged code. This package contains the new full Python source with current manifest and review. Do not deploy until approved.
