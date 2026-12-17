"""Render the complete Mantis review gallery. No game assets are replaced."""
import sys
from pathlib import Path
from threadpoolctl import threadpool_limits
import mantis_material_gallery as G
from mantis_compound_refine import eye_geometry

PAGES = [('01 / ELEMENTAL HIDES',
  [('Living Ice', 'Faceted ice and small icicles', 'ice', '', '', ('frost',)),
   ('Living Flame', 'Molten facets and focused flames', 'fire', '', '', ('fire',)),
   ('Thunder', 'Pale violet hide and electric arcs', 'thunder', '', '', ('thunder',)),
   ('Thicket', 'Bark grooves, moss and sprouts', 'thicket', 'thicket', '', ('thicket',)),
   ('Mist', 'Pale hide and drifting vapor', 'mist', '', '', ('mist',)),
   ('Plague', 'Mottled hide and raised boils', 'plague', 'plague', '', ('plague',)),
   ('Ink', 'Glossy dark hide and dark vapor', 'ink', '', '', ('ink',)),
   ('Darkness', 'Deep violet-black with shadows', 'darkness', '', '', ('darkness',))]),
 ('02 / ELEMENTAL OVERLAYS',
  [('Chitin + Frost', 'Ice crust and hanging icicles', 'natural', 'frost', '', ('frost',)),
   ('Chitin + Fire', 'Four concentrated flame clusters', 'natural', 'fire', '', ('fire',)),
   ('Chitin + Thunder', 'Short, separate electrical arcs', 'natural', 'thunder', '', ('thunder',)),
   ('Chitin + Thicket', 'Moss patches and living sprouts', 'natural', 'thicket', '', ('thicket',)),
   ('Chitin + Mist', 'Vapor over unchanged green hide', 'natural', '', '', ('mist',)),
   ('Chitin + Plague', 'Local infected patches and boils', 'natural', 'plague', '', ('plague',)),
   ('Chitin + Ink', 'Dark streaks and vapor', 'natural', 'ink', '', ('ink',)),
   ('Chitin + Darkness', 'Shadow clouds over green chitin', 'natural', '', '', ('darkness',))]),
 ('03 / PRECIOUS & SOLID MATERIALS',
  [('Stone', 'Large weathered cells and seams', 'stone', '', '', ()),
   ('Jade', 'Green mineral clouding', 'jade', '', '', ()),
   ('Gold', 'Warm polished metal', 'gold', '', '', ()),
   ('Bronze', 'Copper-brown reflections', 'bronze', '', '', ()),
   ('Silver', 'Cold metallic highlights', 'silver', '', '', ()),
   ('Ruby', 'Red gemstone facets', 'ruby', '', '', ()),
   ('Sapphire', 'Blue gemstone facets', 'sapphire', '', '', ()),
   ('Amethyst', 'Violet gemstone facets', 'amethyst', '', '', ())]),
 ('04 / COVERINGS & SPECIAL EFFECTS',
  [('Stone Covering', 'Raised stone on natural chitin', 'natural', '', '', ('stone',)),
   ('Bone Covering', 'External curved abdominal ribs', 'natural', '', '', ('bone',)),
   ('Gilded Chitin', 'Gold inlay over the green body', 'natural', 'gilt', '', ()),
   ('Thousand-Eyed Hide', 'Raised golden compound eyes', 'void', '', '', ('eyes_full',)),
   ('Chitin + Thousand-Eyed', 'Reduced eye density', 'natural', '', '', ('eyes_sparse',)),
   ('Stone + Thousand-Eyed', 'Compound eyes in a stone body', 'stone', '', '', ('eyes_sparse',))]),
 ('05 / MATERIAL COMBINATIONS',
  [('Stone + Frost', 'Ice in cracks and on exposed edges', 'stone', 'frost', '', ('frost',)),
   ('Stone + Fire', 'Hot seams and sparse flames', 'stone', 'fire', '', ('fire',)),
   ('Stone + Thunder', 'Charged seams and lightning arcs', 'stone', 'thunder', '', ('thunder',)),
   ('Stone + Thicket', 'Moss and sprouts on rock', 'stone', 'thicket', '', ('thicket',)),
   ('Jade + Gold', 'Gold mineral inlay', 'jade', 'gilt', '', ()),
   ('Ruby + Frost', 'Ice crust over red gemstone', 'ruby', 'frost', '', ('frost',)),
   ('Amethyst + Mist', 'Violet gemstone and pale vapor', 'amethyst', '', '', ('mist',)),
   ('Bone + Plague', 'Infected ivory surface and boils', 'bone', 'plague', '', ('plague',))]),
 ('06 / BODY PATTERNS',
  [('Natural Chitin', 'Control: no markings', 'natural', '', '', ()),
   ('Banded', 'Dark bands along body segments', 'natural', '', 'bands', ()),
   ('Spotted', 'Irregular dark mineral-cell spots', 'natural', '', 'spots', ()),
   ('Dorsal Stripes', 'Longitudinal dark markings', 'natural', '', 'dorsal', ()),
   ('Veined', 'Sickly lines over amethyst', 'amethyst', '', 'veins', ()),
   ('Gold Inlay', 'Fine gold lines over sapphire', 'sapphire', '', 'inlay', ())])]

EXTRA_VARIANTS = [('Living Bone', 'Open rib cage and segmented spine', 'bone', '', '', (), True, False),
 ('Ghost', 'Translucent spectral body', 'ghost', '', '', (), False, True),
 ('Vampire', 'Blood-red hide and visible veins', 'vampire', 'vampire', '', (), False, False),
 ('Chitin + Vampire', 'Blood-red veins on natural hide', 'natural', 'vampire', '', (), False, False),
 ('Stone + Mist', 'Pale vapor around the stone', 'stone', '', '', ('mist',), False, False),
 ('Stone + Plague', 'Infected stone and raised boils', 'stone', 'plague', '', ('plague',), False, False),
 ('Stone + Ink', 'Black streaks and dark vapor', 'stone', 'ink', '', ('ink',), False, False),
 ('Stone + Darkness', 'Dark vapor, stone remains visible', 'stone', '', '', ('darkness',), False, False),
 ('Stone + Vampire', 'Blood-red veins through rock', 'stone', 'vampire', '', (), False, False),
 ('Living Bone + Plague', 'Infected open rib cage', 'bone', 'plague', '', ('plague',), True, False)]

def main(output_dir):
    output_dir=Path(output_dir)
    output_dir.mkdir(parents=True,exist_ok=True)
    parts=G.model('idle',0,anatomy=True)
    yaws=(0,90)
    with threadpool_limits(limits=1):
        surfaces={yaw:{name:G.capture(ps,yaw) for name,ps in parts.items()} for yaw in yaws}
        effects={}
        for typ in ('fire','frost','thunder','thicket','plague','mist','darkness','ink','stone','bone'):
            groups=G.effects_refined(parts,'idle',0,typ)
            for yaw in yaws:
                effects[typ,yaw]=[(G.capture(prs,yaw),mat,alpha) for name,prs,mat,alpha in groups]
        for full in (True,False):
            for yaw in yaws:
                cam=G.Camera(G.W,G.H,G.PIVOT,yaw=yaw,pitch=24,scale=G.SCALE,ss=2)
                sockets,eyes=eye_geometry(parts,'idle',0,full,-cam.fwd)
                effects['eyes_full' if full else 'eyes_sparse',yaw]=[(G.capture(sockets,yaw),'void' if full else 'natural',1.),(G.capture(eyes,yaw),'eye',1.)]
        for i,(title,variants) in enumerate(PAGES,1):
            rows=[]
            for name,desc,mat,ov,pat,types in variants:
                ims=[]
                for yaw in yaws:
                    extras=[e for typ in types for e in effects[typ,yaw]]
                    if any(t.startswith('eyes_') for t in types):
                        extras=[(c,mat if j==0 else m,alpha) for j,(c,m,alpha) in enumerate(extras)]
                    ims.append(G.compose(surfaces[yaw],extras,mat,ov,pat))
                rows.append((name,desc,ims))
            G.gallery(rows,'MANTIS / '+title,'Front & right • model-space SDF render • 3× game pixels',output_dir/f'mantis_gallery_{i:02d}.png')
            print(f'Gallery {i}: {len(rows)} studies',flush=True)

        skeletal=G.skeleton_parts(parts,'idle',0)
        bone_surfaces={yaw:{**surfaces[yaw],'body':G.capture(skeletal['body'],yaw)} for yaw in yaws}
        rows=[]
        for name,desc,mat,ov,pat,types,bone,ghost in EXTRA_VARIANTS:
            ims=[]
            for yaw in yaws:
                extras=[e for typ in types for e in effects[typ,yaw]]
                rgb=G.compose((bone_surfaces if bone else surfaces)[yaw],extras,mat,ov,pat)
                ims.append(G.ghostify(rgb) if ghost else rgb)
            rows.append((name,desc,ims))
        G.gallery(rows,'MANTIS / 07 / REMAINING MATERIALS','Front & right • model-space SDF render • 3× game pixels',output_dir/'mantis_gallery_07.png')
        print(f'Gallery 7: {len(rows)} studies',flush=True)

if __name__=='__main__':
    main(sys.argv[1] if len(sys.argv)>1 else 'gallery')
