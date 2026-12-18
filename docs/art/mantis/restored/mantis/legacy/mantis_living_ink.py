"""Living Ink: art-only SDF surface and solid liquid overlay study.
All fluid shapes and wet shading are evaluated on actual model-space geometry.
"""
import numpy as np
import mantis_material_gallery as G

def install_shader():
    previous=G.shade
    G.P['wet_ink']=G.pal('10151b','101820','192832','29414b','46646c','86a4ab','e0edf0')
    def shade(c,mat,overlay='',pattern=''):
        if mat!='wet_ink' and overlay!='wet_ink':
            return previous(c,mat,overlay,pattern)
        n=c['nc'];q=c['q'];theta=c['th'];u=c['along']
        # A narrow white-blue specular reflection, not the flowing violet
        # surface currents used for Living Darkness.
        half=G.norm(np.asarray(G.LIGHT)+np.array([0.,0.,1.]))
        spec=np.maximum(0,n@half)
        reflection=np.maximum(0,n[:,1]*.68+n[:,2]*.73)
        shade_value=.075+.25*np.clip(c['li'],0,1)+.37*reflection**5+.39*spec**13
        idx=np.clip(np.floor(shade_value*5).astype(int)+2,2,6)
        idx=np.where(spec>.963,7,idx)
        wet=G.P['wet_ink'][idx]
        if mat=='wet_ink':
            return wet,G.P['wet_ink'][1]
        rgb,outline=previous(c,mat,'',pattern)
        # Long, uneven rivulets follow each primitive's local coordinates.
        streak=np.sin(theta*3.2+.50*np.sin(u*.28+q[:,1]*.4)+.6)
        mask=(streak>.57)&(np.sin(u*.25+theta) > -.52)
        rgb[mask]=wet[mask]
        return rgb,outline
    G.shade=shade

def liquid_geometry(parts,anim,frame,full):
    shift,pitch,yaw,_=G.pose(anim,frame)
    tail=G.rot_y(-yaw*.45)@G.rot_x(pitch*.36)
    turn=G.rot_y(yaw)@G.rot_x(pitch)
    phase=2*np.pi*frame/6
    drops=[]; pools=[]
    def hang(p,length,r,offset):
        # Attached fluid narrows into a neck, then widens into a droplet.
        l=length*(1+.13*np.sin(phase+offset))
        mid=p+G.v(.12*np.sin(offset),-l*.56,0)
        tip=p+G.v(.25*np.sin(offset),-l,0)
        drops.append(G.C('ink',p,mid,r*1.10,r*.43))
        drops.append(G.C('ink',mid,tip,r*.43,r*.65))
        drops.append(G.E('ink',tip,(r*.77,r*1.01,r*.74)))
    for s in (-1,1):
        for i in ([1,3,5] if full else [2,5]):
            c,r=parts['body'][i].args
            p=c+tail@G.v(s*r[0]*.73,-r[1]*.61,0)
            hang(p,(5.6,7.2,4.5)[i%3] if full else 4.9,1.15 if full else 1.03,i+s)
        arm=parts['arm_left' if s>0 else 'arm_right']
        a,b,ra,rb=arm[3].args
        p=a+(b-a)*.68+turn@G.v(s*1.15,-.7,0)
        hang(p,6.4 if full else 4.5,1.12,s)
        if full:
            a,b,ra,rb=arm[1].args
            p=a+(b-a)*.18+turn@G.v(s*1.25,-.9,0)
            hang(p,4.2,.85,s+2)
    # Thin pools are independent ground-plane geometry, not a painted shadow.
    # Sparse and staggered so the feet and ground contact remain readable.
    for s,z,r in [(-1,-14,4.6),(1,-21,3.3),(-1,11,2.5)]:
        if not full and z==11:continue
        c=G.v(s*6.2,.15,z)+G.v(shift[0]*.3,0,shift[2]*.3)
        pools.append(G.E('pool',c,(r,.27,r*.66),xform=G.rot_y(s*23),center=c))
        if full:
            pools.append(G.E('pool',c+G.v(s*r*.83,0,r*.42),(r*.43,.20,r*.36)))
    return drops,pools

def main(dest):
    from pathlib import Path
    from threadpoolctl import threadpool_limits
    import mantis_compound_study as S
    install_shader()
    yaws=(0,90,-90,180)
    parts=G.model('idle',0,anatomy=True)
    with threadpool_limits(limits=1):
        base={yaw:{name:G.capture(ps,yaw) for name,ps in parts.items()} for yaw in yaws}
        rows=[]
        for mat,overlay,full,ground in [('wet_ink','',True,False),('wet_ink','',True,True),('natural','wet_ink',False,True),('stone','wet_ink',False,True)]:
            drops,pools=liquid_geometry(parts,'idle',0,full)
            ims=[]
            for yaw in yaws:
                extras=[(G.capture(drops,yaw),'wet_ink',1.)]
                if ground:extras.insert(0,(G.capture(pools,yaw),'wet_ink',1.))
                ims.append(G.compose(base[yaw],extras,mat,overlay))
            rows.append(ims)
        S.board(rows[:2],['A / Living Ink - viscous drips','B / Living Ink - drips and pooling'],
                ['Front','Right','Left','Rear'],'MANTIS / LIVING INK',
                'Wet specular surface and physical liquid geometry - 3x game pixels',str(dest))
        S.board(rows[2:],['C / Natural chitin + Ink','D / Stone + Ink'],
                ['Front','Right','Left','Rear'],'MANTIS / INK OVERLAYS',
                'Same liquid effect over independent materials - 3x game pixels',str(Path(dest).with_name('mantis_ink_overlays.png')))
if __name__=='__main__':
    main('mantis_living_ink.png')
