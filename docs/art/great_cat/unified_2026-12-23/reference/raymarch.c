// exact port of sdf3d (double precision) for cone/ellipsoid prims with xform, blend, cuts
#include <math.h>
#include <stdlib.h>
#include <string.h>
typedef struct{int kind;double a[3],b[3],r1,r2;double blend;int hasx;double X[9],c[3];int cut0,ncut;}Prim;
static inline double ell(const double*p,const double*c,const double*r){double q0=(p[0]-c[0])/r[0],q1=(p[1]-c[1])/r[1],q2=(p[2]-c[2])/r[2];double k0=sqrt(q0*q0+q1*q1+q2*q2);double s0=q0/r[0],s1=q1/r[1],s2=q2/r[2];double k1=sqrt(s0*s0+s1*s1+s2*s2);return k0*(k0-1.0)/(k1>1e-6?k1:1e-6);}
static inline double sgn(double x){return (x>0)-(x<0);}
static inline double cone(const double*p,const double*a,const double*b,double r1,double r2){
 double ba[3]={b[0]-a[0],b[1]-a[1],b[2]-a[2]};double l2=ba[0]*ba[0]+ba[1]*ba[1]+ba[2]*ba[2];double pa[3]={p[0]-a[0],p[1]-a[1],p[2]-a[2]};
 if(l2<1e-9)return sqrt(pa[0]*pa[0]+pa[1]*pa[1]+pa[2]*pa[2])-(r1>r2?r1:r2);
 double rr=r1-r2,a2=l2-rr*rr,il2=1.0/l2;double y=pa[0]*ba[0]+pa[1]*ba[1]+pa[2]*ba[2],z=y-l2;
 double v0=pa[0]*l2-y*ba[0],v1=pa[1]*l2-y*ba[1],v2=pa[2]*l2-y*ba[2];double x2=v0*v0+v1*v1+v2*v2,y2=y*y*l2,z2=z*z*l2;double k=sgn(rr)*rr*rr*x2;
 if(sgn(z)*a2*z2>k)return sqrt(x2+z2)*il2-r2; if(sgn(y)*a2*y2<k)return sqrt(x2+y2)*il2-r1; return (sqrt(x2*a2*il2)+y*rr)*il2-r1;}
// kind 2: round cone flattened along a blade normal (X[0..2] cross, X[3..5] normal, c[0] flatness)
static inline double flatcone(const double*p,const Prim*P){double r[3]={p[0]-P->a[0],p[1]-P->a[1],p[2]-P->a[2]},x[3]={P->b[0]-P->a[0],P->b[1]-P->a[1],P->b[2]-P->a[2]};double L=sqrt(x[0]*x[0]+x[1]*x[1]+x[2]*x[2]),f=P->c[0];
 double q[3]={r[0]*P->X[0]+r[1]*P->X[1]+r[2]*P->X[2],(r[0]*P->X[3]+r[1]*P->X[4]+r[2]*P->X[5])/f,(r[0]*x[0]+r[1]*x[1]+r[2]*x[2])/L};double o[3]={0,0,0},e[3]={0,0,L};return cone(q,o,e,P->r1,P->r2)*f;}
static inline double pr(const Prim*P,const Prim*all,const double*p){double q[3]={p[0],p[1],p[2]};
 if(P->kind==2)return flatcone(p,P);
 if(P->hasx){double d[3]={p[0]-P->c[0],p[1]-P->c[1],p[2]-P->c[2]};for(int j=0;j<3;j++)q[j]=d[0]*P->X[j]+d[1]*P->X[3+j]+d[2]*P->X[6+j]+P->c[j];}
 double d=P->kind==0?ell(q,P->a,P->b):cone(q,P->a,P->b,P->r1,P->r2);
 for(int i=0;i<P->ncut;i++){double e=-pr(all+P->cut0+i,all,p);if(e>d)d=e;}return d;}
static double layer(const Prim*P,int n,const double*p,int*id){double d=0;int ix=0;for(int i=0;i<n;i++){double di=pr(P+i,P,p);if(i==0){d=di;}else{double nd;if(P[i].blend>0){double k=P[i].blend,h=.5+.5*(di-d)/k;h=h<0?0:h>1?1:h;nd=di*(1-h)+d*h-k*h*(1-h);}else nd=di<d?di:d;if(di<d)ix=i;d=nd;}}if(id)*id=ix;return d;}
// render one layer tile; outputs per-subsample hit,t,light,normal(cam),id
void fr(const Prim*P,int n,int W,int H,double pvx,double pvy,double scale,const double*right,const double*up,const double*fwd,const double*L,unsigned char*hit,double*tt,double*li,double*ncam,double*nw,int*ids){
 double*S2=malloc(n*6*sizeof(double));for(int i=0;i<n;i++){const Prim*q=P+i;double a[3],b[3],r;if(q->kind==0){double m=q->b[0]>q->b[1]?q->b[0]:q->b[1];m=m>q->b[2]?m:q->b[2];r=m;
   for(int j=0;j<3;j++)a[j]=q->a[j];if(q->hasx){double d[3]={a[0]-q->c[0],a[1]-q->c[1],a[2]-q->c[2]};for(int j=0;j<3;j++)a[j]=q->X[j*3]*d[0]+q->X[j*3+1]*d[1]+q->X[j*3+2]*d[2]+q->c[j];}for(int j=0;j<3;j++)b[j]=a[j];}
   else{r=q->r1>q->r2?q->r1:q->r2;for(int j=0;j<3;j++){a[j]=q->a[j];b[j]=q->b[j];}if(q->hasx)r+=1e3;}
   double ax=0,ay=0,bx=0,by=0;for(int j=0;j<3;j++){ax+=a[j]*right[j];ay+=a[j]*up[j];bx+=b[j]*right[j];by+=b[j]*up[j];}S2[i*6]=ax;S2[i*6+1]=ay;S2[i*6+2]=bx-ax;S2[i*6+3]=by-ay;double l=S2[i*6+2]*S2[i*6+2]+S2[i*6+3]*S2[i*6+3];S2[i*6+4]=l;double R=r+.06+q->blend;S2[i*6+5]=R*R;}
 double bl=0;for(int i=0;i<n;i++)if(P[i].blend>bl)bl=P[i].blend;if(bl>0)for(int i=0;i<n;i++){double R=sqrt(S2[i*6+5])+bl;S2[i*6+5]=R*R;}
 for(int y=0;y<H;y++)for(int x=0;x<W;x++)for(int s=0;s<4;s++){int k=(y*W+x)*4+s;double px=x+((s&1)+.5)/2,py=y+((s>>1)+.5)/2;double cx=(px-pvx)/scale,cy=(pvy-py)/scale;int near=0;for(int i=0;i<n&&!near;i++){double dx=cx-S2[i*6],dy=cy-S2[i*6+1];double l=S2[i*6+4],u=l>1e-12?(dx*S2[i*6+2]+dy*S2[i*6+3])/l:0;u=u<0?0:u>1?1:u;dx-=u*S2[i*6+2];dy-=u*S2[i*6+3];near=dx*dx+dy*dy<=S2[i*6+5];}hit[k]=0;tt[k]=800;if(!near)continue;double o[3];for(int j=0;j<3;j++)o[j]=cx*right[j]+cy*up[j]-fwd[j]*400.;
  double t=260.;int h=0;for(int it=0;it<110;it++){double p[3]={o[0]+fwd[0]*t,o[1]+fwd[1]*t,o[2]+fwd[2]*t};double d=layer(P,n,p,0);if(d<.01)h=1;int wash=h;t+=(d>.02?d:.02)*.8;if(wash)break;if(t>800.)break;}
  hit[k]=h;tt[k]=t;if(!h)continue;double p[3]={o[0]+fwd[0]*t,o[1]+fwd[1]*t,o[2]+fwd[2]*t};double g[3];double e=.25;
  for(int j=0;j<3;j++){double a[3]={p[0],p[1],p[2]},b[3]={p[0],p[1],p[2]};a[j]+=e;b[j]-=e;g[j]=layer(P,n,a,0)-layer(P,n,b,0);}
  double l=sqrt(g[0]*g[0]+g[1]*g[1]+g[2]*g[2]);if(l<1e-6)l=1e-6;for(int j=0;j<3;j++){g[j]/=l;nw[k*3+j]=g[j];}
  double c0=g[0]*right[0]+g[1]*right[1]+g[2]*right[2],c1=g[0]*up[0]+g[1]*up[1]+g[2]*up[2],c2=-(g[0]*fwd[0]+g[1]*fwd[1]+g[2]*fwd[2]);ncam[k*3]=c0;ncam[k*3+1]=c1;ncam[k*3+2]=c2;
  double v=.52+.62*(c0*L[0]+c1*L[1]+c2*L[2]);v=v<0?0:v>1?1:v;if(c1<0)v-=.14*-c1;if(c2>.7)v+=.06*(c2-.7);li[k]=v;layer(P,n,p,ids+k);}
 free(S2);}

// frc: fr with a cheap exact skip. Before evaluating a prim, a bounding-sphere lower bound on its
// distance is checked; when even that bound is far enough away that the prim cannot change the
// running union (min, or smooth blend with h clamped to 1), the result of evaluating it is
// provably the running value unchanged, so it is skipped. Every number fr computes is the same.
// Only round cones without a transform or cuts are skipped this way (their distance is exact or,
// for flattened cones, bounded); ellipsoids and the first prim are always evaluated.
typedef struct{double m[3],rs,f;int ok;}Bnd;
static void bounds(const Prim*P,int n,Bnd*B){for(int i=0;i<n;i++){const Prim*q=P+i;Bnd*b=B+i;b->ok=0;if(i==0||q->ncut>0)continue;
 double r=q->r1>q->r2?q->r1:q->r2,dx=q->b[0]-q->a[0],dy=q->b[1]-q->a[1],dz=q->b[2]-q->a[2];double L=sqrt(dx*dx+dy*dy+dz*dz);
 for(int j=0;j<3;j++)b->m[j]=.5*(q->a[j]+q->b[j]);b->rs=.5*L+r;
 if(q->kind==1&&!q->hasx){b->f=1;b->ok=1;}
 else if(q->kind==2&&q->c[0]>0&&q->c[0]<=1){b->f=q->c[0];b->ok=1;}}}
static double layerb(const Prim*P,const Bnd*B,int n,const double*p,int*id){double d=0;int ix=0;for(int i=0;i<n;i++){
  if(i>0&&B[i].ok){double need=d+(P[i].blend>0?P[i].blend:0);need+=1e-9+1e-12*(need<0?-need:need);
   // prim distance >= f*(|p-m|-rs); skip when that is already >= need
   if(need>=0){double s=need/B[i].f+B[i].rs;double ex=p[0]-B[i].m[0],ey=p[1]-B[i].m[1],ez=p[2]-B[i].m[2];if(ex*ex+ey*ey+ez*ez>=s*s*(1+1e-12)+1e-9)continue;}}
  double di=pr(P+i,P,p);if(i==0){d=di;}else{double nd;if(P[i].blend>0){double k=P[i].blend,h=.5+.5*(di-d)/k;h=h<0?0:h>1?1:h;nd=di*(1-h)+d*h-k*h*(1-h);}else nd=di<d?di:d;if(di<d)ix=i;d=nd;}}if(id)*id=ix;return d;}
// render one layer tile; outputs per-subsample hit,t,light,normal(cam),id
void frc(const Prim*P,int n,int W,int H,double pvx,double pvy,double scale,const double*right,const double*up,const double*fwd,const double*L,unsigned char*hit,double*tt,double*li,double*ncam,double*nw,int*ids){
 double*S2=malloc(n*6*sizeof(double));Bnd*B=malloc((n>0?n:1)*sizeof(Bnd));bounds(P,n,B);for(int i=0;i<n;i++){const Prim*q=P+i;double a[3],b[3],r;if(q->kind==0){double m=q->b[0]>q->b[1]?q->b[0]:q->b[1];m=m>q->b[2]?m:q->b[2];r=m;
   for(int j=0;j<3;j++)a[j]=q->a[j];if(q->hasx){double d[3]={a[0]-q->c[0],a[1]-q->c[1],a[2]-q->c[2]};for(int j=0;j<3;j++)a[j]=q->X[j*3]*d[0]+q->X[j*3+1]*d[1]+q->X[j*3+2]*d[2]+q->c[j];}for(int j=0;j<3;j++)b[j]=a[j];}
   else{r=q->r1>q->r2?q->r1:q->r2;for(int j=0;j<3;j++){a[j]=q->a[j];b[j]=q->b[j];}if(q->hasx)r+=1e3;}
   double ax=0,ay=0,bx=0,by=0;for(int j=0;j<3;j++){ax+=a[j]*right[j];ay+=a[j]*up[j];bx+=b[j]*right[j];by+=b[j]*up[j];}S2[i*6]=ax;S2[i*6+1]=ay;S2[i*6+2]=bx-ax;S2[i*6+3]=by-ay;double l=S2[i*6+2]*S2[i*6+2]+S2[i*6+3]*S2[i*6+3];S2[i*6+4]=l;double R=r+.06+q->blend;S2[i*6+5]=R*R;}
 double bl=0;for(int i=0;i<n;i++)if(P[i].blend>bl)bl=P[i].blend;if(bl>0)for(int i=0;i<n;i++){double R=sqrt(S2[i*6+5])+bl;S2[i*6+5]=R*R;}
 for(int y=0;y<H;y++)for(int x=0;x<W;x++)for(int s=0;s<4;s++){int k=(y*W+x)*4+s;double px=x+((s&1)+.5)/2,py=y+((s>>1)+.5)/2;double cx=(px-pvx)/scale,cy=(pvy-py)/scale;int near=0;for(int i=0;i<n&&!near;i++){double dx=cx-S2[i*6],dy=cy-S2[i*6+1];double l=S2[i*6+4],u=l>1e-12?(dx*S2[i*6+2]+dy*S2[i*6+3])/l:0;u=u<0?0:u>1?1:u;dx-=u*S2[i*6+2];dy-=u*S2[i*6+3];near=dx*dx+dy*dy<=S2[i*6+5];}hit[k]=0;tt[k]=800;if(!near)continue;double o[3];for(int j=0;j<3;j++)o[j]=cx*right[j]+cy*up[j]-fwd[j]*400.;
  double t=260.;int h=0;for(int it=0;it<110;it++){double p[3]={o[0]+fwd[0]*t,o[1]+fwd[1]*t,o[2]+fwd[2]*t};double d=layerb(P,B,n,p,0);if(d<.01)h=1;int wash=h;t+=(d>.02?d:.02)*.8;if(wash)break;if(t>800.)break;}
  hit[k]=h;tt[k]=t;if(!h)continue;double p[3]={o[0]+fwd[0]*t,o[1]+fwd[1]*t,o[2]+fwd[2]*t};double g[3];double e=.25;
  for(int j=0;j<3;j++){double a[3]={p[0],p[1],p[2]},b[3]={p[0],p[1],p[2]};a[j]+=e;b[j]-=e;g[j]=layerb(P,B,n,a,0)-layerb(P,B,n,b,0);}
  double l=sqrt(g[0]*g[0]+g[1]*g[1]+g[2]*g[2]);if(l<1e-6)l=1e-6;for(int j=0;j<3;j++){g[j]/=l;nw[k*3+j]=g[j];}
  double c0=g[0]*right[0]+g[1]*right[1]+g[2]*right[2],c1=g[0]*up[0]+g[1]*up[1]+g[2]*up[2],c2=-(g[0]*fwd[0]+g[1]*fwd[1]+g[2]*fwd[2]);ncam[k*3]=c0;ncam[k*3+1]=c1;ncam[k*3+2]=c2;
  double v=.52+.62*(c0*L[0]+c1*L[1]+c2*L[2]);v=v<0?0:v>1?1:v;if(c1<0)v-=.14*-c1;if(c2>.7)v+=.06*(c2-.7);li[k]=v;layerb(P,B,n,p,ids+k);}
 free(B);free(S2);}


/* Surface AO, evaluated at the real SDF sample in model space.
   Independent of the ray backend; shallow samples preserve large planar clusters. */
void surface_ao(const Prim*P,int n,int count,const double*pos,const double*normal,double*out){
 for(int i=0;i<count;i++){
  const double*d=pos+3*i,*v=normal+3*i;double occ=0.;
  const double step[3]={1.5,3.6,7.4};const double wt[3]={.52,.31,.17};
  for(int j=0;j<3;j++){
   double h=step[j],q[3]={d[0]+v[0]*h,d[1]+v[1]*h,d[2]+v[2]*h};
   double f=layer(P,n,q,0),o=(h-f)/h;
   if(o<0.)o=0.;if(o>1.)o=1.;occ+=wt[j]*o;
  }
  out[i]=occ;
 }
}
