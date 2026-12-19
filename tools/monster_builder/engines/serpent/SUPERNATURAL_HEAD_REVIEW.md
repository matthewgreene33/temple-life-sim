# Great Serpent — supernatural skull review (2026-12-19)
This new review starts from the Shared Ruby combined engine checkpoint. The approved smooth cobra head/hood, independent neck, Colossus foundation, full-body idle/bite, tail-tip layer and body-silhouette layers are preserved. No diffusion or external art.

Four experimental independent heads: Crowned Guardian, River Drake, Abyssal Oracle, Ossuary Skull. The existing hull/neck, head socket, and jaw hinge are unchanged; geometry is implemented in supernatural_heads.py. Two independently styled eyes, fang and tongue geometry follow each new skull. The actual shown specimens are defined in supernatural_review/render_review.py and looks.json; the gold lamellar, jade sail, sapphire frill, and ruby razor accessory layers retain their original profiles and swappable materials. Ruby remains the canonical shared Mantis-derived Ruby. The shared materials directory is included.

Rebuild from engines/serpent:
    python supernatural_review/render_review.py
    python supernatural_review/validate_review.py
    python supernatural_review/make_previews.py

Review renders (RGBA PNGs, normal and emission maps and metadata) in supernatural_review/raw. Enlarged battle -25 degrees and side -90 degrees, plus unscaled battle previews from the same pixels. Show the actual engine images inline, not merely ZIP links. The four new heads are candidates, not yet approved. This review renders only static idle frames and only these four looks; new heads need further animation/art and compatibility review. Do not overwrite live game assets or push this experimental package without Matthew's request.
