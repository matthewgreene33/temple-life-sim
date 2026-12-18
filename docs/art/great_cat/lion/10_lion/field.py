"""Sample analytic distance fields in 3D once, then trace each camera with sdf3d.
Stations are cross-sections in world units. +y is up, +z points to the nose.
"""
import numpy as np
from scipy.interpolate import PchipInterpolator
from scipy.ndimage import map_coordinates
from sdf3d import smin, rot_x, rot_y, rot_z


class Skin:
    def __init__(self, step):
        self.step = step
        self.lo = np.array([-35, -6, -76])
        self.hi = np.array([35, 66, 62])
        self.axes = [np.arange(l, h+step/2, step, dtype=np.float32)
                     for l, h in zip(self.lo, self.hi)]
        shape = tuple(map(len, self.axes))
        self.d = np.full(shape, 8., np.float32)
        self.ids = np.zeros(shape, np.uint8)
        self.labels = ['empty']

    def apply(self, name, box, sdf, k, cut=False):
        """Bound the smooth union to a padded neighbourhood of the new volume."""
        if name not in self.labels:
            self.labels.append(name)
        ident = self.labels.index(name)
        lo, hi = np.asarray(box)
        pad = 4 + k
        sel = tuple(slice(np.searchsorted(a, l-pad),np.searchsorted(a, h+pad))
                    for a, l, h in zip(self.axes, lo, hi))
        # Slabs limit peak memory on small machines.
        for start in range(sel[0].start, sel[0].stop, 12):
            sl = (slice(start, min(start+12, sel[0].stop)), *sel[1:])
            x,y,z = np.ix_(*(a[s] for a,s in zip(self.axes, sl)))
            b = sdf(x,y,z)
            old = self.d[sl]
            if cut:
                self.ids[sl][-b > old] = ident
                old[:] = -smin(-old,b,k)
            else:
                self.ids[sl][b < old] = ident
                old[:] = smin(old,b,k)

    def loft(self, name, rows, k, vertical=False, power=2., cap=2.5):
        """Sweep an elliptical section along the spine or down a limb.

        Each row is [station, lateral centre, half-width, low, high].
        For limbs the last pair is caudal/cranial. For the axial skeleton
        it is ventral/dorsal. Rounded end caps close the signed field.
        """
        t, cx, rx, low, high = np.array(rows, float).T
        assert np.all(np.diff(t)>0) and min(rx)>0 and min(high-low)>0
        curves = PchipInterpolator(t, np.stack([cx,rx,(low+high)/2,(high-low)/2],1))
        def sdf(x,y,z):
            u, v = (y,z) if vertical else (z,y)
            a = u.clip(t[0],t[-1])
            c,r,m,h = np.moveaxis(curves(a).astype('f'),-1,0)
            out = np.abs(u-a)/cap
            # Normalized implicit section, with distance corrected in the
            # two radial directions. Conservative stepping handles steep flanks.
            X,V = np.abs((x-c)/r), np.abs((v-m)/h)
            q = (X**power + V**power + out**power)**(1/power)
            denom = np.sqrt((X/r)**2+(V/h)**2+(out/cap)**2)
            return np.where(q<1.e-5, -np.minimum(r,h), (q-1)*q/np.maximum(denom,.001))
        box = np.array([[(cx-rx).min(),low.min(),t[0]-cap],
                        [(cx+rx).max(),high.max(),t[-1]+cap]])
        self.apply(name, box[:,[0,2,1]] if vertical else box, sdf, k)

    def oval(self, name, c, r, k=0, tilt=(0,0,0), cut=False):
        mat = (rot_z(tilt[2]) @ rot_y(tilt[1]) @ rot_x(tilt[0])).astype('f')
        c,r = np.array(c,'f'),np.array(r,'f')
        ext = np.sqrt((mat**2) @ (r**2))
        def sdf(x,y,z):
            p = x-c[0],y-c[1],z-c[2]
            q = [sum(a*b for a,b in zip(p,col))/rr for col,rr in zip(mat.T,r)]
            q0 = np.sqrt(sum(a*a for a in q))
            q1 = np.sqrt(sum((a/b)**2 for a,b in zip(q,r)))
            return np.where(q0<1e-4,-min(r),q0*(q0-1)/np.maximum(q1,1.e-5))
        self.apply(name, (c-ext,c+ext), sdf,k,cut)

    def cable(self, name, points, k=.25):
        """A tapered space curve. Each station stores x, y, z, radius."""
        for a,b in zip(points, points[1:]):
            A,B = np.array(a[:3],'f'),np.array(b[:3],'f')
            R,T = a[3],b[3]
            v = B-A
            def sdf(x,y,z):
                p = x-A[0],y-A[1],z-A[2]
                t = np.clip(sum(i*j for i,j in zip(p,v))/(v@v),0,1)
                return np.sqrt(sum((i-t*j)**2 for i,j in zip(p,v))) - (R+t*(T-R))
            self.apply(name, (np.minimum(A-R,B-T),np.maximum(A+R,B+T)),sdf,k)

    def ground(self):
        self.d[:] = np.maximum(self.d, -self.axes[1][None,:,None])

    def sample(self,p,ids=False):
        grid = self.ids if ids else self.d
        return map_coordinates(grid, ((p-self.lo)/self.step).T,
                               order=0 if ids else 1, mode='nearest', prefilter=False)

    def sdf(self,p):
        # Adapt our cached field to the project's stock march() and normals().
        delta = np.maximum(self.lo-p,p-self.hi).max(axis=1)
        d = abs(delta)+1.5
        inside = delta <= 0
        a = self.sample(p[inside])
        d[inside] = a*np.where(a>1.2,.57,.79)
        return d
