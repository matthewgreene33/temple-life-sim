import ctypes as ct
import numpy as np
from tortoise import anatomy as A, engine as N
L = N.lib()
POSES = {'rest':A.Pose(),'breathe':A.Pose(body=(0,.8,0)),'look':A.Pose(neck=(5,2,-1),head_yaw=22),'low':A.Pose(neck=(0,-4,2),head_pitch=8,body=(0,-1.5,0)),'lean':A.Pose(body=(1.5,0,1.5),body_pitch=3)}
def dist(m, pts, only=None, shell=1):
    pr = [p for p in m['prims'] if only is None or p['grp'] == only]; B = N.pack(pr); pts = np.ascontiguousarray(pts, float); d = np.zeros(len(pts))
    L.scene_sample(B.ctypes.data, len(pr), 4, ct.byref(m['shell']), shell, pts.ctypes.data, len(pts), d.ctypes.data); return d
