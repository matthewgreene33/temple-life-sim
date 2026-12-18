"""Re-render the original randomized Chimera with upright forward-mounted scythes."""
from pathlib import Path
from dataclasses import replace
from concurrent.futures import ProcessPoolExecutor
import json,sys
ROOT=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT))
import serpent_catalog as S
from chimera_review import render_review as R
R.OUT=Path(__file__).resolve().parent
if __name__=='__main__':
    a,p=S.from_game_look(json.loads((ROOT/'chimera_review/chimera_runtime_look.json').read_text()))
    jobs=[('forward',replace(a,facing=view,frame=i)) for view in ('battle','left') for i in range(6)]
    with ProcessPoolExecutor(max_workers=6) as ex: ims=list(ex.map(R.job,jobs))
    R.gif(ims[:6],'Serpent_Chimera_Forward_Scythes_Idle.gif',3)
    R.gif(ims[6:],'Serpent_Chimera_Forward_Scythes_Side.gif',3)
    R.board([ims[0],ims[6]],['Battle -25°','Side -90°'],'Serpent_Chimera_Forward_Scythes_Views.png',2)
    R.board([ims[0],ims[6]],['Battle -25°','Side -90°'],'Serpent_Chimera_Forward_Scythes_Native.png',1)
