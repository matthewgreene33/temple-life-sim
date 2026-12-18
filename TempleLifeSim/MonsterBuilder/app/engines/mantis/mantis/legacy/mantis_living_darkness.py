"""Living Darkness art study. Same posed SDF anatomy, model-space shading
and integrated shadow volumes. No generated or hand-painted sprites."""
import numpy as np
import mantis_material_gallery as G
import mantis_mist_darkness as MD

def install_shader():
    original=G.shade
    G.P['eclipse']=G.pal('15121b','15141e','201d2c','2d273b','473d5a','77718e','b6b7c9')
    G.P['shadow_flow']=G.pal('110f18','191522','241c31','372940','554064','82708d','c0adc8')
    G.P['hollow_night']=G.pal('101018','131520','1e2633','2c384a','45576e','73859c','b3c8dc')
    def shade(c,mat,overlay='',pattern=''):
        if mat not in ('eclipse','shadow_flow','hollow_night'):
            return original(c,mat,overlay,pattern)
        q=c['q'];u=c['along'];theta=c['th'];nc=c['nc']
        facing=np.clip(nc[:,2],0,1)
        rim=(1-facing)**1.6
        light=np.clip(c['li'],0,1)
        if mat=='eclipse':
            # Broad light-swallowing core and narrow, cool reflected rim.
            band=.085+.11*light+.74*rim*(.48+.52*light)
            band=np.where((rim>.62)&(light>.76),1.02,band)
        elif mat=='shadow_flow':
            # Twisting, body-local currents rather than a uniform purple ramp.
            stream=np.sin(theta*2.7+u*.54+1.6*np.sin(q[:,0]*.33+q[:,2]*.29))
            band=.08+.11*light+.34*np.maximum(0,stream)**2+.42*rim
            band=np.where((stream>.90)&(rim>.47)&(light>.65),.92,band)
        else:
            # Inverted lighting: exposed edges catch silver-blue light,
            # while broad surfaces and shadow fractures remain almost black.
            fault=c['edge']<.36
            band=.10+.11*(1-light)+.64*rim
            band=np.where(fault,band*.30,band)
            band=np.where((rim>.70)&(light>.64)&~fault,1.04,band)
        idx=np.clip(np.floor(band*5).astype(int)+2,2,6)
        idx=np.where(band>1,7,idx)
        return G.P[mat][idx],G.P[mat][1]
    G.shade=shade

def main(dest):
    from pathlib import Path
    from threadpoolctl import threadpool_limits
    import mantis_compound_study as S
    install_shader()
    yaws=(0,90,-90,180)
    parts=G.model('idle',0,anatomy=True)
    with threadpool_limits(limits=1):
        base={yaw:{name:G.capture(ps,yaw) for name,ps in parts.items()} for yaw in yaws}
        volumes={yaw:MD.volume_bins(parts,base[yaw],yaw) for yaw in yaws}
        rows=[]
        for label,mat,shadow in [('A / Eclipse','eclipse',.8),
                                 ('B / Flowing shadow','shadow_flow',1.1),
                                 ('C / Hollow night','hollow_night',.95)]:
            rows.append([MD.render(base[yaw],volumes[yaw],mat,0,shadow) for yaw in yaws])
        S.board(rows,['A / Eclipse - black core and cool rim','B / Flowing shadow - twisted surface currents','C / Hollow night - dark fractures and silver-blue rim'],
                ['Front','Right','Left','Rear'],'MANTIS / LIVING DARKNESS',
                'Same posed geometry - three model-space surfaces - 3x game pixels',str(dest))
        rows2=[[MD.render(base[yaw],volumes[yaw],mat,.82,s) for yaw in yaws]
               for mat,s in [('eclipse',.8),('shadow_flow',1.1),('hollow_night',.95)]]
        S.board(rows2,['A / Eclipse + Mist','B / Flowing shadow + Mist','C / Hollow night + Mist'],
                ['Front','Right','Left','Rear'],'MANTIS / DARKNESS + MIST',
                'Independent shadow and mist volumes - 3x game pixels',str(Path(dest).with_name('mantis_living_darkness_mist.png')))
if __name__=='__main__':
    main('mantis_living_darkness.png')
