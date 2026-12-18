"""Build a self-contained in-conversation preview from real rendered PNG/GIF files.

This is presentation only. It never generates, modifies or substitutes creature
anatomy. Input files must already be actual project SDF renders. The output is
an HTML fragment, to be included with the conversation's inline preview feature,
not a link the viewer has to download or open. Verify that the viewer sees it.
"""
from pathlib import Path
import argparse, base64, html, io, json
from PIL import Image


def build(items, output):
    # Embed original rendered file bytes; CSS alone controls the display size.
    # No remote assets, no external dependencies in the preview itself.
    fragments = ['''<div id="serpent-sdf-preview"><style>
#serpent-sdf-preview {display:grid; gap:16px; width:100%;}
#serpent-sdf-preview figure {margin:0;min-width:0;display:flex;flex-direction:column;align-items:center;gap:6px;}
#serpent-sdf-preview img {display:block;max-width:100%;height:auto;image-rendering:pixelated;}
#serpent-sdf-preview canvas {display:block;max-width:100%;height:auto;image-rendering:pixelated;}
</style>''']
    fallbacks = []
    for idx,(label, path) in enumerate(items):
        path=Path(path); raw=path.read_bytes()
        with Image.open(io.BytesIO(raw)) as im:
            fmt=im.format.lower(); w,h=im.size
            if fmt not in ('png','gif'):raise ValueError(f'expected rendered PNG/GIF: {path}')
            im.verify()
        label=html.escape(label,quote=True)
        data=base64.b64encode(raw).decode('ascii')
        fragments.append(f'<figure><figcaption>{label}</figcaption><img id="sdf-picture-{idx}" src="data:image/{fmt};base64,{data}" alt="{label}" width="{w}" height="{h}">')
        # Lossless canvas fallback for palette-sized images/animations in clients
        # which reject inline image URLs. Never quantize or redraw the artwork.
        # Prepared only when its exact colors fit a 256-entry palette and the
        # complete fragment remains reasonably small.
        if fmt=='png':
            with Image.open(io.BytesIO(raw)) as im:
                rgba=im.convert('RGBA'); colors=rgba.getcolors(256)
                if colors is not None and w*h<=100000:
                    pal=[list(c) for _,c in colors]; ids={tuple(c):n for n,c in enumerate(pal)}
                    encoded=base64.b64encode(bytes(ids[c] for c in rgba.getdata())).decode('ascii')
                    fallbacks.append((idx,w,h,pal,encoded))
                    fragments.append(f'<canvas id="sdf-canvas-{idx}" width="{w}" height="{h}" hidden role="img" aria-label="{label}"></canvas>')
        fragments.append('</figure>')
    if fallbacks:
        script='''<script>
for(const [i,w,h,pal,data] of DATA){const im=document.getElementById('sdf-picture-'+i);const canvas=document.getElementById('sdf-canvas-'+i);function fallback(){const raw=atob(data),ctx=canvas.getContext('2d'),p=ctx.createImageData(w,h);for(let n=0;n<raw.length;n++)p.data.set(pal[raw.charCodeAt(n)],n*4);ctx.putImageData(p,0,0);im.hidden=true;im.style.display='none';canvas.hidden=false;}im.addEventListener('error',fallback,{once:true});if(im.complete&&!im.naturalWidth)fallback();}
</script>'''
        fragments.append(script.replace('DATA',json.dumps(fallbacks,separators=(',',':')),1))
    fragments.append('</div>')
    result='\n'.join(fragments)
    if len(result.encode('utf-8'))>1_000_000:raise ValueError('Preview exceeds 1 MB; split the views into multiple separate inline previews. Do not reduce or substitute the artwork.')
    output=Path(output);output.parent.mkdir(parents=True,exist_ok=True);output.write_text(result,encoding='utf-8')
    return output

if __name__=='__main__':
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--item',action='append',nargs=2,required=True,metavar=('LABEL','PNG_OR_GIF'));p.add_argument('--out',required=True,type=Path);a=p.parse_args();print(build(a.item,a.out))
