"""Thicket visual review: rooted bark, actual foliage and woody growth.
All layers derive from the posed SDF Mantis; no screen-space painting."""
import numpy as np
import mantis_material_gallery as G

def install_shader():
    old=G.shade
    G.P['living_wood']=G.pal('2a2116','453021','62452d','87633d','a47c4c','c4a36a','e1c98d')
    G.P['leaf_green']=G.pal('1c3520','294b24','3c672e','57873a','80aa45','b2ce65','e1eaa0')
    G.P['root_wood']=G.pal('30231b','493324','6b4a30','8f6540','ab8457','c8a473','f0d9a6')
    G.P['flower']=G.pal('66404b','9a5266','b86d81','d88d9b','eab5b4','f3d6c5','fff0d1')
    def shade(c,mat,overlay='',pattern=''):
        if mat!='living_wood' and overlay!='thicket_growth':
            return old(c,mat,overlay,pattern)
        q=c['q'];u=c['along'];t=c['th'];li=c['li']
        if mat=='living_wood':
            # Deep grooves follow the long axis of the local body surface.
            grain=np.sin(t*5.5+1.35*np.sin(u*.27)+.38*np.sin(u*.8+t*3))
            grain2=np.sin(t*12+u*.12+np.sin(u*.41))
            value=np.clip(li*(.90+.13*grain2),0,1)
            value=np.where(grain>.68,value*.50,value)
            idx=np.clip(np.floor(value*5).astype(int)+2,2,6)
            rgb=G.P['living_wood'][idx].copy()
            # Moss in irregular patches on upper-facing bark.
            moss=(c['n'][:,1]>.38)&(c['cell']>.57)&(c['edge']>.27)
            rgb[moss]=G.P['moss'][idx[moss]]
            return rgb,G.P['living_wood'][1]
        rgb,outline=old(c,mat,'',pattern)
        moss=(c['n'][:,1]>.32)&(c['cell']>.44)&(c['edge']>.21)
        idx=np.clip(np.floor(li*5).astype(int)+2,2,6)
        rgb[moss]=G.P['moss'][idx[moss]]
        return rgb,outline
    G.shade=shade

def foliage(parts,anim,frame,style,full=True):
    shift,pitch,yaw,_=G.pose(anim,frame)
    tail=G.rot_y(-yaw*.45)@G.rot_x(pitch*.36)
    turn=G.rot_y(yaw)@G.rot_x(pitch)
    stems=[]; leaves=[]; moss=[]; flowers=[]
    def leaf(root,d,length,width):
        d=G.norm(d)
        side=G.norm(np.cross(G.v(0,1,.23),d))
        if np.linalg.norm(side)<.1:side=G.v(1,0,0)
        normal=G.norm(np.cross(d,side))
        R=np.stack([side,normal,d],axis=1)
        center=root+d*length*.49
        leaves.append(G.E('leaf',center,(width,.48,length*.54),xform=R,center=center))
        stems.append(G.C('twig',root,root+d*length*.45,.31,.16))
    def sprout(p,axis,size,seed):
        axis=G.norm(axis)
        # Slightly crooked stem with a pair of visible spreading leaves.
        u=G.norm(np.cross(axis,G.v(.1,.2,1)))
        if np.linalg.norm(u)<.1:u=G.v(1,0,0)
        top=p+axis*size
        mid=p+axis*size*.47+u*.65
        stems.extend([G.C('twig',p,mid,.57,.43),G.C('twig',mid,top,.43,.15)])
        for j,s in enumerate((-1,1)):
            root=mid+axis*size*(j*.19)
            leaf(root,u*s+axis*.38+G.v(0,0,.30*(-1)**seed),size*.92,size*.27)
        leaf(top,axis*.9+u*.3,size*.69,size*.21)
        if style=='bloom':
            # Same five-petal blossom at every existing flowering anchor,
            # enlarged so the silhouette remains readable at native scale.
            # Angle the blossom towards the outward-growing stem direction.
            face=G.norm(axis+G.v(0,.5,.38))
            x=G.norm(np.cross(face,G.v(0,0,1)))
            y=G.norm(np.cross(face,x))
            for j in range(5):
                a=2*np.pi*j/5
                radial=x*np.cos(a)+y*np.sin(a)
                tangent=G.norm(np.cross(face,radial))
                center=top+radial*1.85+face*.32
                R=np.stack([tangent,face,radial],axis=1)
                flowers.append(G.E('flower',center,(1.43,.72,1.87),xform=R,center=center))
    for i in ([0,2,4] if full else [1,4]):
        c,r=parts['body'][i].args
        for s in (-1,1):
            p=c+tail@G.v(s*r[0]*.45,r[1]*.82,0)
            for k in range(3):
                moss.append(G.E('moss',p+tail@G.v((k-1)*1.5,.0,(k%2)*1.1),(1.65,1.15,1.7)))
            if (i+s)%2==0 or full:
                sprout(p,tail@G.v(s*.47,1,.3 if i==0 else -.35),3.9 if style=='bloom' else 4.6,i)
    for s in (-1,1):
        arm=parts['arm_left' if s>0 else 'arm_right'];a,b,ra,rb=arm[2].args
        p=b+turn@G.v(s*1.0,-.6,0)
        sprout(p,turn@G.v(s*.65,.9,.12),3.9,2+s)
        if style=='roots':
            # Wrap thick living root around arm and abdomen, tracking
            # the same pose endpoints. It is an independent depth layer.
            a,b,ra,rb=arm[2].args
            ax=G.norm(b-a);u=G.norm(np.cross(ax,G.v(0,0,1)));w=np.cross(ax,u)
            points=[a+(b-a)*t+(u*np.cos(t*7+s)+w*np.sin(t*7+s))*(ra*(1-t)+rb*t+.25) for t in np.linspace(.04,.94,12)]
            for x,z in zip(points,points[1:]):stems.append(G.C('twig',x,z,.73,.61))
            c,r=parts['body'][2].args
            path=[c+tail@G.v(s*r[0]*np.sin(t),r[1]*np.cos(t),-1.4*t) for t in np.linspace(.22,2.30,12)]
            for x,z in zip(path,path[1:]):stems.append(G.C('twig',x,z,.83,.65))
    if full:
        c,r=parts['head'][0].args
        for s in (-1,1):
            p=c+turn@G.v(s*3.8,3.4,-1.8)
            sprout(p,turn@G.v(s*.54,1,-.1),3.4,s)
    groups=[(moss,'moss'),(stems,'root_wood'),(leaves,'leaf_green')]
    if flowers:groups.append((flowers,'flower'))
    return groups

def main(dest):
    from pathlib import Path
    from threadpoolctl import threadpool_limits
    import mantis_compound_study as S
    install_shader()
    parts=G.model('idle',0,anatomy=True)
    yaws=(0,90,-90,180)
    with threadpool_limits(limits=1):
        base={yaw:{name:G.capture(ps,yaw) for name,ps in parts.items()} for yaw in yaws}
        cases=[('A / Living Wood - sprouting leaves','living_wood','', 'leaves',True),
               ('B / Living Wood - intertwined roots','living_wood','','roots',True),
               ('C / Blossoming Thicket','living_wood','','bloom',True),
               ('D / Stone + Thicket','stone','thicket_growth','roots',False)]
        rows=[]
        for label,mat,overlay,style,full in cases:
            groups=foliage(parts,'idle',0,style,full)
            rows.append([G.compose(base[yaw],[(G.capture(ps,yaw),m,1.) for ps,m in groups],mat,overlay) for yaw in yaws])
        for i in (0,2):
            S.board(rows[i:i+2],[c[0] for c in cases[i:i+2]],['Front','Right','Left','Rear'],
                    'MANTIS / THICKET REFINEMENT','Raised foliage and roots - actual model-space render - 3x',
                    str(Path(dest)/f'mantis_thicket_{i//2+1}.png'))
if __name__=='__main__':
    main('.')
