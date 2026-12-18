"""Reproduce the accepted larger-blossom board, including golden centers."""
from pathlib import Path
import numpy as np
from threadpoolctl import threadpool_limits
import mantis_material_gallery as G
import mantis_compound_study as S
import mantis_thicket_large_blossoms as T

def blossom_centers(flowers):
    result=[]
    for i in range(0,len(flowers),5):
        cs=np.array([pr.args[0] for pr in flowers[i:i+5]])
        c=cs.mean(0)
        result.append(G.E('center',c,(1.16,.85,1.16)))
    return result

def main(dest):
    T.install_shader()
    G.P['flower_center']=G.pal('795035','9a6537','bf8642','e2ac55','f0c86c','ffe49c','fff1bf')
    parts=G.model('idle',0,anatomy=True)
    yaws=(0,90,-90,180)
    groups=T.foliage(parts,'idle',0,'bloom',True)
    groups.append((blossom_centers(groups[-1][0]),'flower_center'))
    sparse=T.foliage(parts,'idle',0,'bloom',False)
    sparse.append((blossom_centers(sparse[-1][0]),'flower_center'))
    with threadpool_limits(limits=1):
        base={yaw:{name:G.capture(ps,yaw) for name,ps in parts.items()} for yaw in yaws}
        rows=[]
        for mat,overlay,gs in [('living_wood','',groups),('stone','thicket_growth',sparse)]:
            rows.append([G.compose(base[yaw],[(G.capture(ps,yaw),m,1.) for ps,m in gs],mat,overlay) for yaw in yaws])
    S.board(rows,['C / Blossoming Thicket - larger flowers','Stone + Blossoming Thicket - secondary covering'],['Front','Right','Left','Rear'],'MANTIS / BLOSSOMING THICKET','Larger five-petal blossoms • unchanged anchor count • 3×',str(dest))
if __name__=='__main__':
    main('mantis_blossoming_large.png')
