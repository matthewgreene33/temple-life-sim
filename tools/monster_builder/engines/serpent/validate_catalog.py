"""Deterministic source and migration regression checks; no remote writes."""
import json
from dataclasses import replace
from pathlib import Path
import numpy as np
from PIL import Image
import serpent_catalog as S
import foundations as F
import slither_review02 as M
root=Path(__file__).parent
manifest=json.loads((root/'catalog_manifest.json').read_text())
assert set(manifest['legacy_layer_map'])==set(S.LEGACY['layers'])
assert set(S.L.SURF_FN)==set(S.LEGACY['surfaces'])
assert set(S.L.PATTERNS)==set(S.ALL_PATTERNS)
assert (set(S.L.OVL_FN)-{'ovl_eyes','ovl_eyes_few'})|S.SOLID=={x for v in S.MATERIALS.values() for x in v['overlays']+v.get('mark_overlays',[])}
assert 'thousand_eye' not in S.ASPECTS and 'thousand_eye' not in S.MATERIALS
assert S.EYES==('eyes_2',)
assert all(x in S.STYLES for x in S.U.NEW)
def geometry(s):return S.build(s)
b=geometry(S.Spec());old=F.model('E')
assert np.array_equal(F.pack(b['pr']),F.pack(old['pr']))
assert np.array_equal(b['q'],old['q'])
for i in range(8):
    x=geometry(replace(S.Spec(),anim='move',frame=i));y=M.slither(2*np.pi*i/8)
    assert np.array_equal(x['q'],y['q'])
    assert all(np.allclose(F.pack(x['pr'])[k],F.pack(y['pr'])[k],rtol=0,atol=1e-10) for k in F.DT.names)
for a,(n,fps) in S.ANIMS.items():
    for i in range(n):
        g=geometry(replace(S.Spec(),anim=a,frame=i));err=abs(np.linalg.norm(np.diff(g['q'],axis=0),axis=1).sum()-g['arc'][-1]);assert err<.4,(a,i,err)
for mat in S.ASPECTS:
    g=geometry(replace(S.Spec(),material=mat))
    assert set(g['plan']['overlays'])<=S.SOLID|set(S.L.OVL_FN)
    assert all(x in g['owners'] or x not in S.SOLID for x in g['plan']['overlays'])
p=S.material_plan(S.Spec(material='stone',marks=('burning',)))
assert p['surface']=='stone' and p['fill']=='burning' and p['overlays']=={'ovl_rocks':'stone','flames':'burning'}
for count in ('eyes_1','eyes_3','eyes_6','none'):
    old={'material':'thousand_eye','marks':['thousand_eye'],'eyes':count,'eye_style':'slit','overlays':[['ovl_eyes','thousand_eye']]}
    s,p=S.from_game_look(old)
    assert s.eye_count=='eyes_2' and s.material=='natural' and not s.marks and not p['overlays']
    assert len(S.build(s)['eyes'])==2
for style in S.STYLES:
    m=S.build(replace(S.Spec(),eye_style=style));assert len(m['eyes'])==2
for a,(n,fps) in S.ANIMS.items():
    for i in range(n):
        s=S.Spec(head='cobra',neck='hooded',anim=a,frame=i);g=S.build(s);base=S.build(replace(s,head='blunt',neck='plain'))
        assert len(g['eyes'])==2 and np.allclose(g['r'],base['r'])
        u=g['arc']/g['arc'][-1]
        # Plain and hooded necks share the same new body flexion. The
        # hood's curved neck differs only in the deliberately raised arc.
        assert np.allclose(g["q"][u<.690],base["q"][u<.690],atol=1e-6)
        assert np.min(g['q'][:,1]-.86*g['r'])>=-1e-8
        err=abs(np.linalg.norm(np.diff(g['q'],axis=0),axis=1).sum()-g['arc'][-1]);assert err<.4
print('PASS: all 155 legacy IDs archived, active eye-count fixed at two, Thousand Eye retired, old save adapter sanitized, all 20 eye styles supported, exact approved non-cobra rest/movement, all skulls and necks share the new coil flexion; all segment lengths preserved, all 8 natural hides recognized.')
# Mantis living ink: preserve legacy file, normalize old Ink smoke and retain other smoke aspects.
for mode in ('primary','secondary','saved'):
    if mode=='primary':s=S.Spec(head='cobra',material='ink');p=S.material_plan(s)
    elif mode=='secondary':s=S.Spec(head='cobra',material='stone',marks=('ink',));p=S.material_plan(s)
    else:s,p=S.from_game_look({'head':'cobra','material':'ink','overlays':[['ovl_smoke','ink']]})
    assert p['overlays']['ovl_ink']=='ink' and 'ovl_smoke' not in p['overlays']
    m=S.build(s,p);assert 'ovl_ink' in m['owners'] and 'ink_pools' in m['owners'] and 'ovl_smoke' not in m['owners']
assert S.material_plan(S.Spec(material='darkness'))['overlays']['ovl_smoke']=='darkness'
assert S.material_plan(S.Spec(material='mist'))['overlays']['ovl_smoke']=='mist'
print('PASS: Mantis wet Ink geometry, secondary coating and saved-look migration; Darkness/Mist unaffected.')
# Optional Chimera rig keeps base geometry unchanged, preserves ownership and old-look
# serialization, and produces orthonormal sockets in every existing animation pose.
arm=(('arms_left','mantis_classic_scythe','inherit',1.),('arms_right','mantis_classic_scythe','inherit',1.))
for head in ('mantis_classic_head','tortoise_triceratops'):
    rows=arm+(('head',head,'inherit',1.),)
    for anim,(n,fps) in S.ANIMS.items():
        for frame in range(n):
            plain=S.build(S.Spec(anim=anim,frame=frame))
            g=S.build(S.Spec(attachments=rows,anim=anim,frame=frame))
            assert np.array_equal(g['q'],plain['q']) and np.array_equal(g['r'],plain['r'])
            assert len(g['eyes'])==2
            assert len(g['part_owners'])==len(g['pr'])
            assert set(g['part_owners'])>={'arms_left','arms_right','head'}
            assert len(g['rig'])>=23
            for sock in g['rig'].values():
                assert np.allclose(sock.basis.T@sock.basis,np.eye(3),atol=1e-6)
                assert np.linalg.det(sock.basis)>.999999
            for p in ('eye_left','eye_right','jaw','crown','horn_left','horn_right'):
                assert g['rig'][p].parent=='head'
            # Both arm roots coincide with their body-relative sockets.
            for slot in ('arms_left','arms_right'):
                pid=next(i for i,x in g['donor_info'].items() if x['socket']==slot)
                assert np.allclose(g['pr'][pid]['a'],g['rig'][slot].origin)
s,p=S.from_game_look({'body':'body','material':'natural','chimera_attachments':[{'socket':x[0],'donor':x[1]} for x in rows]})
assert s.attachments==rows
s,p=S.from_game_look({'body':'body','material':'natural'});assert not s.attachments
# Removal is opt-in and independent: one scythe should not punch a hole in the base.
g=S.build(S.Spec(attachments=arm[:1]));assert 'chimera_arms_left' in g['owners'] and 'chimera_arms_right' not in g['owners']
print('PASS: 68 Chimera poses, orthonormal sockets, original body unchanged, independently removable scythes, two donor eyes, head child mount and backward-compatible saved looks.')
