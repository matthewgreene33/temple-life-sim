"""Natural head candidates, defined in head-local geometry units."""
def H(title, skull, muzzle, jaw, tip, eye, mouth, edge, *, hook=0, lid=.65, extras=(), fleshy=False):
    # Center and radius per shape. Broad rear cranium maintains neck connection.
    sx,sy,sz=skull; mx,my,mz,mp=muzzle; jx,jy,jz,jp=jaw; tx,ty,tz,tp=tip; ex,ey,ez,erx,ery,erz=eye
    # Seat the eye into the actual skull/muzzle envelope, rather than leaving a bulb perched outside.
    ey,ez,erx,ery,erz=ey-.40,ez+.65,erx*.88,ery*.92,erz*1.08
    def cross(rx,ry,rz,cy,cz):
        return rx*max(0,1-((ey-cy)/ry)**2-((ez-cz)/rz)**2)**.5
    surface=max(cross(sx,sy,sz,.3,-1.8),cross(mx,my,mz,-.3,mp))+.40
    ex=surface-erx*.40
    return dict(title=title,natural=True,skull=((0,.3,-1.8),skull),muzzle=((0,-.3,mp),(mx,my,mz)),jaw_shape=((0,mouth-1.,jp),(jx,jy,jz)),tip=((0,-.5 if not fleshy else .2,tp),(tx,ty,tz)),eye=((ex,ey,ez),(erx,ery,erz)),mouth=mouth,edge=edge,nostril=(min(tx*.45,1.4),.65,tp+tz*.75),browline=(0.,0.),hook=hook,lid=lid,extras=extras,fleshy=fleshy)
NATURAL_HEADS={
 'giant':H('Giant Tortoise',(6.4,5.6,7.2),(5.1,4.,5.9,4.),(5.1,2.4,7.,2.),(3.8,2.5,2.6,8.2),(5.15,1.45,2.8,1.9,2.2,2.45),-2.,7.3,lid=.53),
 'snapper':H('Alligator Snapper',(8.1,6.5,8.),(6.4,4.5,6.5,4.1),(6.6,3.4,7.3,2.1),(4.5,3.2,3.1,9.),(6.6,2.,3.2,1.9,2.,2.3),-2.7,6.8,hook=3.7,lid=.37,extras=(((0,3.8,-3.9),(4.8,2.3,5.2)),)),
 'bighead':H('Chinese Bighead',(7.3,5.5,7.3),(5.1,3.9,6.,3.8),(5.5,2.6,6.6,1.2),(3.15,3.4,3.3,8.3),(5.8,1.9,3.2,1.8,2.15,2.3),-2.4,6.1,hook=3.9,lid=.49),
 'matamata':H('Mata Mata',(7.6,3.05,7.4),(5.5,2.2,6.8,4.1),(6.3,1.3,7.4,2.),(1.3,1.1,3.1,10.5),(6.2,1.25,2.8,1.6,1.5,1.8),-1.6,30.,fleshy=True,lid=.78,extras=(((5.8,-.8,-4.4),(2.2,1.8,3.2)),((-5.8,-.8,-4.4),(2.2,1.8,3.2)))),
 'pignose':H('Pig Nose',(6.3,5.,6.3),(4.6,3.8,4.5,4.),(4.45,2.,5.7,2.8),(2.7,2.,2.7,8.45),(5.2,1.85,2.9,2.1,2.25,2.45),-2.05,30.,fleshy=True,lid=.83,extras=(((0,1.1,10.2),(2.45,1.55,1.)),)),
 'softshell':H('Softshell',(5.,3.5,6.2),(3.6,2.5,6.3,4.),(3.8,1.65,7.1,2.2),(1.7,1.55,4.2,9.2),(4.25,1.6,2.8,1.65,1.85,2.05),-1.6,30.,fleshy=True,lid=.76,extras=(((0,-.1,12.3),(1.05,1.,2.)),)),
 'hawksbill':H('Hawksbill',(5.7,4.6,6.8),(3.9,3.45,6.1,3.7),(4.1,2.15,6.8,1.7),(2.7,2.65,3.8,8.3),(4.75,1.4,2.7,1.7,2.05,2.2),-2.05,6.2,hook=3.4,lid=.57),
 'loggerhead':H('Loggerhead',(7.2,5.7,7.3),(6.,4.45,5.7,3.8),(6.5,3.2,6.,2.3),(4.7,3.5,2.7,7.7),(6.05,1.5,2.9,1.9,2.1,2.3),-2.5,6.6,lid=.5),
 'snakehead':H('Snakehead',(5.2,3.4,6.4),(4.1,2.8,6.,3.9),(4.5,1.65,6.9,2.),(3.,1.9,2.25,8.65),(4.35,2.2,2.2,1.7,1.85,2.05),-1.4,7.8,lid=.76),
}
def build_head(f,E,C,EYE):
    E(*f['skull'],blend=2.5); E(*f['muzzle'],blend=1.65); E(*f['jaw_shape'],own='jaw',blend=.85); E(*f['tip'],own='head' if f['fleshy'] else 'beak',blend=.65)
    if f['hook']:
        z=f['tip'][0][2]+f['tip'][1][2]*.64; C((0,-1.1,z),(0,-1.1-f['hook'],z+.65),1.6,.55,own='beak',blend=.6)
    for c,r in f['extras']: E(c,r,blend=.85)
    # Eyelids are resolved on the eye surface; avoid protruding brow lobes.
    e,er=f['eye']
    for s in (1,-1):
        E((e[0]*s,e[1],e[2]),er,own='eyes',grp=EYE)
        if 'gaze' in f:
            # Narrow actual flesh shelves cap the spherical eye; not screen-space paint.
            rx,ry,rz=er
            E((s*(e[0]-.34*rx),e[1]+.78*ry,e[2]-.08*rz),
              (.77*rx,.26*ry,.83*rz),own='eyelid',blend=.42)
            E((s*(e[0]-.30*rx),e[1]-.82*ry,e[2]-.08*rz),
              (.76*rx,.20*ry,.82*rz),own='eyelid',blend=.35)

