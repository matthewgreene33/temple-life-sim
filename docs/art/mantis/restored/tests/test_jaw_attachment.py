"""Regression: every approved head/jaw pair stays attached to the front of the skull.
Viper is deliberately excluded: its fixed jaw plate replaces all interchangeable jaws.
Run: python tests/test_jaw_attachment.py
"""
import sys
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]))
from mantis import anatomy as A
import numpy as np
from sdf3d import layer_sdf

def check_pair(head,jaw,anim,frame):
    p=A.head_parts(head,jaw,'classic',anim,frame)
    jawp=p['mandibles']; skull=p['head']; c,R,*_=A._frames(anim,frame); per=len(jawp)//2
    if jaw=='classic': edge=0
    else:
        end=0; edge=0
        for i,e in enumerate(A.JAW[jaw]['edges']):
            if e[0]!=end: break
            end=e[1];edge=i
    for k in (0,per):
        root=jawp[k]; tip=jawp[k+edge].args[1]
        # Root sphere must overlap the skull; terminal centre must be outside it
        # and lie in the forward half of the head (positive local Z).
        gap=layer_sdf(skull,np.array([root.args[0]]))[0]-root.args[2]
        outside=layer_sdf(skull,np.array([tip]))[0]
        forward=((tip-c)@R)[2]
        assert gap<=1e-7 and outside>=-1e-7 and forward>0,(head,jaw,anim,frame,k,gap,outside,forward)

if __name__=='__main__':
    n=0
    for head in A.HEADS:
        for jaw in A.JAWS:
            for anim in ('idle','move','scythe','praying'):
                for frame in range(6):
                    check_pair(head,jaw,anim,frame);n+=1
    print(f'PASS: {n} head/jaw/pose combinations; {2*n} individual jaw roots and tips')
