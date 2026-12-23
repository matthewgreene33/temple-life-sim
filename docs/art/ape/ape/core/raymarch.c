// Great Tortoise raymarcher, copied for the Great Ape; the only change is skin pattern 11 (fur).
// Camera rays, marching rule, hit threshold, normal epsilon and the wrapped-lambert light are the
// Mantis production renderer's (mantis/core/raymarch.c). New here: an analytic SHELL solid with
// model-space scute segmentation, reptile-skin relief, and a short ambient-occlusion term.
#include <math.h>
#include <stdlib.h>
#include <string.h>
typedef struct{double a[3],b[3],r1,r2,blend,E[9],R[9],o[3],pamp,psize;int kind,grp,pat,pad;}Prim;
// a shell. Local frame: origin at centre of the rim plane, +x right, +y up, +z toward the head.
#define MS 64
typedef struct{double a[3],b[3],r1,r2,E[9];int kind,region;}SocketPrim;
typedef struct{double Rm[9],c[3];            // world->shell rotation (rows), world centre
 double W,Lf,Lb,H,n,a,b,egg,shift,flare,fh,liftf,liftb,lfs,lbs,thick,skirt,legarch,mw;
 double bulge,groove,gw,pyr,pyroff,ring,ringsp,serr,keel,lkeel,wear,scutes,rimseg,tiered,shingle,blade_width,blade_tooth,blade_count,blade_half,blade_sweep,blade_bevel;   // scutes / rimseg: 1 on, 0 off
 int ni,nm;                                   // interior scutes, marginal scutes
 double s[MS][3],w[MS],inr[MS];
 int neck_count; double neck_a[32][3],neck_b[32][3],neck_r1[32],neck_r2[32];
 int socket_count; double socket_margin,neck_margin; SocketPrim sockets[128]; int crater_count; double crater_strength,craters[32][7];double pond_rx,pond_rz,pond_cx,pond_cz,pond_floor;}Shell;
typedef struct{double e;int id;double cen,ring,rim,yl,rho;}Sc;   // scute sample
static inline double cl(double x){return x<0?0:x>1?1:x;}
static inline double ss(double a,double b,double x){x=cl((x-a)/(b-a));return x*x*(3-2*x);}
static inline double ell(const double*p,const double*r){double q0=p[0]/r[0],q1=p[1]/r[1],q2=p[2]/r[2];double k0=sqrt(q0*q0+q1*q1+q2*q2);double s0=q0/r[0],s1=q1/r[1],s2=q2/r[2];double k1=sqrt(s0*s0+s1*s1+s2*s2);return k0*(k0-1.0)/(k1>1e-6?k1:1e-6);}
static inline double sgn(double x){return (x>0)-(x<0);}
static inline double cone(const double*p,const double*a,const double*b,double r1,double r2){
 double ba[3]={b[0]-a[0],b[1]-a[1],b[2]-a[2]};double l2=ba[0]*ba[0]+ba[1]*ba[1]+ba[2]*ba[2];double pa[3]={p[0]-a[0],p[1]-a[1],p[2]-a[2]};
 if(l2<1e-9)return sqrt(pa[0]*pa[0]+pa[1]*pa[1]+pa[2]*pa[2])-(r1>r2?r1:r2);
 double rr=r1-r2,a2=l2-rr*rr,il2=1.0/l2;double y=pa[0]*ba[0]+pa[1]*ba[1]+pa[2]*ba[2],z=y-l2;
 double v0=pa[0]*l2-y*ba[0],v1=pa[1]*l2-y*ba[1],v2=pa[2]*l2-y*ba[2];double x2=v0*v0+v1*v1+v2*v2,y2=y*y*l2,z2=z*z*l2;double k=sgn(rr)*rr*rr*x2;
 if(sgn(z)*a2*z2>k)return sqrt(x2+z2)*il2-r2; if(sgn(y)*a2*y2<k)return sqrt(x2+y2)*il2-r1; return (sqrt(x2*a2*il2)+y*rr)*il2-r1;}
static inline void rot(const double*M,const double*v,double*o){for(int i=0;i<3;i++)o[i]=M[i*3]*v[0]+M[i*3+1]*v[1]+M[i*3+2]*v[2];}
static inline double prd(const Prim*P,const double*p){if(P->kind==1)return cone(p,P->a,P->b,P->r1,P->r2);double d[3]={p[0]-P->a[0],p[1]-P->a[1],p[2]-P->a[2]},q[3];rot(P->E,d,q);
 // Optional shell accessories: hollow volcanic frustum, beveled casket/architecture,
 // and faceted crystal spire. Existing kinds 0 and 1 remain exactly unchanged.
 if(P->kind==2){
   double h=P->b[1], rad=hypot(q[0],q[2]), phase=atan2(q[2],q[0]);
   double f=cl((q[1]+h)/(2*h)),base=P->b[0],top=P->r1;
   double radius=top+(base-top)*pow(1-f,1.40);
   radius+=.65*cos(7*phase+.35*f)+.38*sin(11*phase-2*f);
   double slope=1.40*(base-top)/(2*h);
   double outer=fmax((rad-radius)/sqrt(1+slope*slope),fmax(q[1]-h,-h-q[1]));
   double depth=fmin(7.,h), bottom=h-depth, taper=cl((q[1]-bottom)/depth);
   double cavity=fmax((rad-P->r2*(.65+.35*taper))*.75,bottom-q[1]);
   return fmax(outer,-cavity)*.68;
 }
 if(P->kind==3){
   double x=fabs(q[0])-P->b[0],y=fabs(q[1])-P->b[1],z=fabs(q[2])-P->b[2];
   return sqrt(fmax(x,0)*fmax(x,0)+fmax(y,0)*fmax(y,0)+fmax(z,0)*fmax(z,0))+fmin(fmax(x,fmax(y,z)),0)-P->r1;
 }
 if(P->kind==4){
   double h=P->b[1],t=cl((q[1]+h)/(2*h)),rad=fmax(fabs(q[0]),.5*fabs(q[0])+.8660254*fabs(q[2]));
   double width=P->b[0]*(1-.88*fmax(0.,(t-.66)/.34));
   return fmax((rad-width)*.7,fmax(q[1]-h,-q[1]-h))*.72;
 }
 if(P->kind==5){
   // Low elliptical shell terrace with actual recessed water basin.
   double rx=P->b[0],rz=P->b[2],h=P->b[1],m=fmin(rx,rz);
   double rad=hypot(q[0]/rx,q[2]/rz),f=cl((q[1]+h)/(2*h));
   double radius=1.12-.24*f;
   double ripple=.038*cos(7*atan2(q[2]/rz,q[0]/rx))+.025*sin(5*atan2(q[2]/rz,q[0]/rx));
   double outer=fmax((rad-radius-ripple)*m*.75,fmax(q[1]-h,-h-q[1]));
   double cavity=fmax((rad-P->r1)*m*.85,h-P->r2-q[1]);
   return fmax(outer,-cavity)*.8;
 }
 return ell(q,P->b);}
// point in the primitive's own rest frame: skin relief and pigment never slide when it is posed
static inline void restp(const Prim*P,const double*p,double*q){double d[3]={p[0]-P->a[0],p[1]-P->a[1],p[2]-P->a[2]};rot(P->R,d,q);for(int i=0;i<3;i++)q[i]+=P->o[i];}
static inline unsigned hs(int x,int y,int z){unsigned h=(unsigned)x*374761393u+(unsigned)y*668265263u+(unsigned)z*2147483647u;h=(h^(h>>13))*1274126177u;return h^(h>>16);}
// cellular scales: returns distance to nearest cell border (0 at seams), id in *c
static double scales(const double*q,double size,unsigned*c){double p[3]={q[0]/size,q[1]/size,q[2]/size};int b[3]={(int)floor(p[0]),(int)floor(p[1]),(int)floor(p[2])};double f1=9,f2=9;unsigned id=0;
 for(int i=-1;i<2;i++)for(int j=-1;j<2;j++)for(int k=-1;k<2;k++){int X=b[0]+i,Y=b[1]+j,Z=b[2]+k;unsigned h=hs(X,Y,Z);double dx=X+.5+((h&255)/255.-.5)*.6-p[0],dy=Y+.5+((h>>8&255)/255.-.5)*.6-p[1],dz=Z+.5+((h>>16&255)/255.-.5)*.6-p[2];double d=dx*dx+dy*dy+dz*dz;if(d<f1){f2=f1;f1=d;id=h;}else if(d<f2)f2=d;}
 if(c)*c=id;return (sqrt(f2)-sqrt(f1))*size;}
static double skinrelief(const Prim*P,const double*p){if(!P->pat)return 0;double q[3];restp(P,p,q);
 if(P->pat>=6 && P->pat<=10){
  // Irregular recessed folds: regional flow, staggered gaps, secondary creases.
  double x=q[0],y=q[1],z=q[2],u,mask=1.,a=P->psize;
  if(P->pat==6){u=z+.24*y+.63*sin(x*.46+z*.15)+.37*sin(z*.61);mask=.52+.48*ss(-.6,.55,cos(x*.29+z*.19));}
  else if(P->pat==7){u=z+.38*y+.68*sin(x*.49+z*.19)+.34*cos(y*.57);mask=.55+.45*ss(-.5,.6,sin(x*.31+y*.28+z*.23));}
  else if(P->pat==8){u=y+.22*z+.48*sin(z*.64+x*.32);mask=(1.-.90*ss(1.0,4.5,z))*(.55+.45*ss(-.3,.8,cos(z*.56+x*.35)));}
  else if(P->pat==9){u=z+.32*y+.35*sin(x*.65+z*.23);mask=.80;}
  else {u=z+.24*y+.65*sin(x*.33+z*.19);mask=.8;}
  double w=fabs(sin(3.141592653589793*u/a));
  double primary=1.-ss(.04,.51,w);
  double secondary=(1.-ss(.02,.34,fabs(sin(3.141592653589793*(u/a+.42)))))*.26*ss(.05,.85,cos(x*.48+z*.36+y*.23));
  return -P->pamp*mask*(primary+secondary);
 }
 if(P->pat==5){
  double u=(q[2]+.36*q[1]+.7*sin(q[0]*.38+q[2]*.13)+.35*sin(q[2]*.52))/P->psize;
  double w=fabs(sin(3.141592653589793*u));
  return P->pamp*(ss(.02,.63,w)-.76)*(1-.82*ss(0.,6.,q[1]));
 }
 if(P->pat==11){
  // Fur: long overlapping locks that flow along the part's local +z. Added for the ape.
  double w=P->psize;double f[3]={q[0]+.55*sin(q[2]*.31+q[1]*.4),q[1]+.55*sin(q[2]*.27+q[0]*.45),q[2]/3.1+.45*sin(q[0]*.8+q[1]*.6)};
  double e=scales(f,w,0);return P->pamp*(ss(0,w*.5,e)-.62);
 }
 if(P->pat==1||P->pat>=3){double e=scales(q,P->psize,0);return P->pamp*(ss(0,P->psize*.55,e)-.6);}
 if(P->pat==2){double u=(q[2]+.45*q[1]+1.1*sin(q[0]*.33+q[2]*.21))/P->psize;double w=fabs(sin(3.14159265*u));return P->pamp*(ss(0,.55,w)-.75)*(1-ss(1.,6.,q[1]));}
 return 0;}
// ---------------------------------------------------------------- shell
static inline double lift(const Shell*S,double z){double f=z>0?cl((z/S->Lf-S->lfs)/(1-S->lfs)):0,b=z<0?cl((-z/S->Lb-S->lbs)/(1-S->lbs)):0;return S->liftf*f*f*(1+.0*f)+S->liftb*b*b;}
static double shq(const Shell*S,const double*p,double*rho_,double*yl_){
 double y=p[1]-lift(S,p[2]);double yy=y>0?y/S->H:0;double z=p[2]+S->shift*S->H*yy*yy;
 double fl=1+S->flare*(y>0?exp(-(y/S->fh)*(y/S->fh)):1);double zz=z/((z>0?S->Lf:S->Lb)*fl);double ez=zz>1?1:zz<-1?-1:zz;double u=fabs(p[0])/(S->W*(1+S->egg*ez)*fl);zz=fabs(zz);
 double rho=S->n==2?sqrt(u*u+zz*zz):pow(pow(u,S->n)+pow(zz,S->n),1/S->n);if(rho_)*rho_=rho;if(yl_)*yl_=y;
 double m=.5*(S->a+S->b);if(yy<=0)return pow(rho,S->a/m);if(S->tiered>0){
  // Continuous monotone radial contraction: two broad shoulders, rounded crown.
  double h=.16*yy+.36*ss(.20,.39,yy)+.30*ss(.53,.72,yy)+.18*pow(yy,5);
  return pow(pow(rho,S->a)+h,1/m);
 }
 return pow(pow(rho,S->a)+pow(yy,S->b),1/m);}
static double shbase(const Shell*S,const double*p,double*rho,double*yl){double q=shq(S,p,rho,yl),e=.2,g[3];
 for(int i=0;i<3;i++){double r[3]={p[0],p[1],p[2]};r[i]+=e;g[i]=(shq(S,r,0,0)-q)/e;}
 double l=sqrt(g[0]*g[0]+g[1]*g[1]+g[2]*g[2]);double lo=.6/(S->Lf>S->H?S->Lf:S->H);return (q-1)/(l>lo?l:lo);}
static void scute(const Shell*S,const double*p,double rho,double yl,Sc*o){
 double L=.5*(S->W+.5*(S->Lf+S->Lb));double dr=(1-rho)*L;if(dr<0)dr=0;double yp=yl>0?yl:0;double rim=sqrt(dr*dr+yp*yp);o->rim=rim;o->yl=yl;o->rho=rho;
 double mw=S->rimseg>0?S->mw:-1e3;int in=rim>mw;
 if(in&&!(S->scutes>0)){o->e=S->rimseg>0?rim-mw:1e3;o->id=90;o->cen=0;o->ring=0;return;}
 int lo=in?0:S->ni,hi=in?S->ni:S->ni+S->nm,best=lo;double bd=1e18,pw[MS];
 for(int i=lo;i<hi;i++){double dx=p[0]-S->s[i][0],dy=p[1]-S->s[i][1],dz=p[2]-S->s[i][2];pw[i]=dx*dx+dy*dy+dz*dz-S->w[i];if(pw[i]<bd){bd=pw[i];best=i;}}
 const double*sb=S->s[best];double band=S->rimseg>0?fabs(rim-mw):1e3;double e=band,c=in?cl((S->rimseg>0?rim-mw:rim+2.5)/S->inr[best]):1;for(int i=lo;i<hi;i++)if(i!=best){double dx=S->s[best][0]-S->s[i][0],dy=S->s[best][1]-S->s[i][1],dz=S->s[best][2]-S->s[i][2];double L2=dx*dx+dy*dy+dz*dz,f=(pw[i]-bd)/(2*sqrt(L2)),r=(pw[i]-bd)/(L2+S->w[best]-S->w[i]);if(f<e)e=f;if(in&&r<c)c=r;}
 if(!in){double a=e<band?e/S->inr[best]:1;c=a;}
 (void)sb;o->e=e;o->id=best;o->cen=cl(c);o->ring=c*S->ringsp;}
static double shrelief(const Shell*S,const double*p,const Sc*c){double h=0,e=c->e,s=c->cen;if(c->id==90)return -S->groove*exp(-(e/S->gw)*(e/S->gw));int in=c->id<S->ni;
 h-=S->groove*exp(-(e/S->gw)*(e/S->gw));
 double k=in?1:.55;h+=k*S->bulge*(1-(1-s)*(1-s));
 if(in){const double*q=S->s[c->id];double dx=p[0]-q[0],dy=p[1]-q[1];
  if(S->shingle!=0) { double dz=(p[2]-q[2]); h+=S->shingle*ss(-7,5,-dz)*ss(0,.30,s); }
  h+=S->pyr*pow(s,1.15);                                       // pyramiding: each plate rises to its own growth centre
  if(S->keel>0&&c->id<5){double kx=fabs(p[0])/4.5;if(kx<1)h+=S->keel*(1-kx)*(1-kx)*ss(.02,.5,s);}
  if(S->lkeel>0&&c->id>=5){double kx=fabs(dx*q[1]-dy*q[0])/sqrt(q[0]*q[0]+q[1]*q[1])/4.5;if(kx<1)h+=S->lkeel*(1-kx)*(1-kx)*ss(.02,.5,s);}}
 if(in){double outer=ss(.06,.16,s)*(1-ss(.50,.62,s));h+=S->ring*outer*cos(6.2831853*c->ring);}
 if(!in)h+=S->serr*(s-.35)*(1-ss(0,S->mw,c->rim));
 return h;}
// Model-space crater relief, independent of pigment.
static double crater_relief(const Shell*S,const double*p,double yl){
 if(!S->crater_count || yl<2.)return 0.;
 double h=0.;
 for(int i=0;i<S->crater_count;i++){
  const double*q=S->craters[i];double dx=p[0]-q[0],dy=p[1]-q[1],dz=p[2]-q[2];
  double dn=dx*q[4]+dy*q[5]+dz*q[6]; if(fabs(dn)>9.)continue; double d2=fmax(0.,dx*dx+dy*dy+dz*dz-dn*dn)/(q[3]*q[3]);if(d2>1.44)continue;
  double t=sqrt(d2);double bowl=1-ss(.20,.88,t);
  double lip=ss(.58,.87,t)*(1-ss(.87,1.17,t));
  if(S->crater_strength>1.6){
    // Low, eroded ejecta rim and a scooped inner wall, not a raised donut.
    double pit=1-ss(.12,.93,t);
    double ridge=ss(.68,.88,t)*(1-ss(.88,1.16,t));
    h+=q[3]*(-.43*pit+.085*ridge)*(1-ss(5.,9.,fabs(dn)));
  }else h+=q[3]*(-.46*bowl+.22*lip)*(1-ss(5.,9.,fabs(dn)));
 }
 return h*S->crater_strength*ss(2.,6.,yl);
}
static inline void toshell(const Shell*S,const double*w,double*p){double d[3]={w[0]-S->c[0],w[1]-S->c[1],w[2]-S->c[2]};rot(S->Rm,d,p);}
// Thin bevelled annular blade. Teeth are actual polygonal radial relief in shell-local space.
static double blade(const Shell*S,const double*p,double*edge){
 double r=hypot(p[0],p[2]); if(r<1e-5)return 20;
 double t=atan2(p[0],p[2]), sn=sin(t),cs=cos(t);
 double L=cs>0?S->Lf:S->Lb;
 double k=pow(pow(fabs(sn),S->n)+pow(fabs(cs),S->n),-1/S->n);
 double X=sn*k*S->W*(1+S->egg*cs*k)*(1+S->flare), Z=cs*k*L*(1+S->flare);
 double radius=hypot(X,Z), u=(t+3.141592653589793)*S->blade_count/6.283185307179586;
 double f=u-floor(u), a=S->blade_sweep;
 double wave=f<a?f/a:(1-f)/(1-a);
 // Shorten the forward and rear tips at joint exits. Side teeth keep full length.
 double protect=1-.80*pow(fabs(cs),12);
 double outer=radius+S->blade_width*protect+S->blade_tooth*wave*protect;
 double inner=radius-4.0, y=p[1]-lift(S,Z)-.65;
 // Bevel toward the thin outer cutting edge; no sag or hanging spikes.
 double bevel=cl((outer-r)/S->blade_bevel); if(edge)*edge=bevel;
 double h=S->blade_half*(.25+.75*bevel);
 double d=fmax(fmax(inner-r,r-outer),fabs(y)-h);
 return d*.48;
}
static double shell(const Shell*S,const double*w,Sc*c){double p[3];toshell(S,w,p);
 double extra=S->blade_width+S->blade_tooth;double m=S->Lf>S->Lb?S->Lf:S->Lb;double R[3]={S->W*(1+S->egg)*(1+S->flare)+6+extra,S->H+S->liftf+S->liftb+9,m*(1+S->flare)+6+extra};double q[3]={p[0],p[1],p[2]};
 double bx=fabs(q[0])-R[0],by=fabs(q[1])-R[1],bz=fabs(q[2])-R[2];double far=bx>by?bx:by;far=far>bz?far:bz;if(far>4&&!c)return far;
 double rho,yl;double db=shbase(S,p,&rho,&yl);double d=db;if(db>12&&!c)d=db-9;else{Sc t;scute(S,p,rho,yl,&t);d=db-shrelief(S,p,&t);if(c)*c=t;}
 double cr=crater_relief(S,p,yl); d-=cr;
 double under=-(yl+S->skirt);{double k=1.6,h=cl(.5+.5*(under-d)/k);d=under*h+d*(1-h)+k*h*(1-h);}
 double in=-(db-cr+S->thick);double k=1.2,h=cl(.5+.5*(in-d)/k);d=in*h+d*(1-h)+k*h*(1-h);
 if(S->blade_width>0){double edge=1.,b=blade(S,p,&edge);if(b<d){d=b;if(c){c->id=S->ni;c->cen=.7;c->e=2;c->ring=0;c->yl=1.;c->rim=-1.-edge;}}}
 // Optional open-ended anatomical neck socket: subtract an inflated swept neck
 // volume only at the forward shell. The shell profile and all body parts stay intact.
 if(S->neck_count && p[2]>S->Lf*.58 && fabs(p[0])<S->W*.60){
   double cut=1e9;
   for(int j=0;j<S->neck_count;j++)cut=fmin(cut,cone(p,S->neck_a[j],S->neck_b[j],S->neck_r1[j],S->neck_r2[j]));
   cut=fmax(cut,S->Lf*.60-p[2]);
   d=fmax(d,-cut);
 }
 // Stable shell-local openings for exposed leg and tail exits. Internal roots
 // are intentionally not carved. Gate intersection keeps the upper dome intact.
 if(S->socket_count){
   double gate[3]={fmax(S->W*.40-fabs(p[0]),yl-7.5),fmax(p[2]+S->Lb*.60,fabs(p[0])-S->W*.60),fmax(S->Lf*.60-p[2],fabs(p[0])-S->W*.60)};
   double cut=1e9;
   for(int j=0;j<S->socket_count;j++){
     const SocketPrim*q=S->sockets+j; double g=gate[q->region];
     if(g>3 || g>=cut)continue;
     double v;
     if(q->kind==1)v=cone(p,q->a,q->b,q->r1,q->r2);
     else{double delta[3]={p[0]-q->a[0],p[1]-q->a[1],p[2]-q->a[2]},r[3];rot(q->E,delta,r);v=ell(r,q->b);if(fabs(r[0])+fabs(r[1])+fabs(r[2])<1e-8)v=-fmin(q->b[0],fmin(q->b[1],q->b[2]));}
     cut=fmin(cut,fmax(v-(q->region==2?S->neck_margin:S->socket_margin),g));
   }
   d=fmax(d,-cut);
 }
 // Optional lotus accessory alone replaces the upper shell inside a shallow
 // elliptical water channel. The inset terrace fills the hole with solid banks.
 if(S->pond_rx>0 && S->pond_rz>0){
   double x=(p[0]-S->pond_cx)/S->pond_rx,z=(p[2]-S->pond_cz)/S->pond_rz;
   double cut=fmax((hypot(x,z)-1.)*fmin(S->pond_rx,S->pond_rz)*.8,S->pond_floor-p[1]);
   d=fmax(d,-cut);
 }
 return d;}
// ---------------------------------------------------------------- scene
static double grpd(const Prim*P,const int*ix,int n,const double*p,int g,int*id){double d=1e9;int b=-1;for(int k=0;k<n;k++){const Prim*q=P+ix[k];if(q->grp!=g)continue;double di=prd(q,p);if(b<0){d=di;b=ix[k];continue;}double nd;if(q->blend>0){double h=cl(.5+.5*(di-d)/q->blend);nd=di*(1-h)+d*h-q->blend*h*(1-h);}else nd=di<d?di:d;if(di<d)b=ix[k];d=nd;}if(id)*id=b;return d;}
// best[0]=group (99 shell), best[1]=prim
static double scene(const Prim*P,const int*ix,int n,int ng,const Shell*S,int useshell,const double*p,int*grp,int*id){double d=1e9;int G=-1,I=-1;
 for(int g=0;g<ng;g++){int b;double e=grpd(P,ix,n,p,g,&b);if(b<0)continue;if(e<2.5&&P[b].pat)e-=skinrelief(P+b,p);if(e<d){d=e;G=g;I=b;}}
 if(useshell){double e=shell(S,p,0);if(e<d){d=e;G=99;I=-1;}}
 if(grp)*grp=G;if(id)*id=I;return d;}
void tr(const Prim*P,int n,int ng,const Shell*S,int useshell,int W,int H,double pvx,double pvy,double scale,const double*right,const double*up,const double*fwd,const double*L,double aok,
 unsigned char*hit,double*tt,double*li,double*ncam,double*aoo,int*grp,int*ids,double*loc,double*sc){
 int*all=malloc(n*sizeof(int));for(int i=0;i<n;i++)all[i]=i;double*S2=malloc(n*6*sizeof(double)+8);double bl=0;for(int i=0;i<n;i++)if(P[i].blend>bl)bl=P[i].blend;
 for(int i=0;i<n;i++){const Prim*q=P+i;double r=q->kind==1?(q->r1>q->r2?q->r1:q->r2):fmax(q->b[0],fmax(q->b[1],q->b[2]));if(q->kind>=2)r=sqrt(q->b[0]*q->b[0]+q->b[1]*q->b[1]+q->b[2]*q->b[2])+((q->kind==3)?q->r1:1.);const double*a=q->a,*b=q->kind==1?q->b:q->a;double ax=0,ay=0,bx=0,by=0;for(int j=0;j<3;j++){ax+=a[j]*right[j];ay+=a[j]*up[j];bx+=b[j]*right[j];by+=b[j]*up[j];}S2[i*6]=ax;S2[i*6+1]=ay;S2[i*6+2]=bx-ax;S2[i*6+3]=by-ay;S2[i*6+4]=S2[i*6+2]*S2[i*6+2]+S2[i*6+3]*S2[i*6+3];double R=r+1.2+bl;S2[i*6+5]=R*R;}
 double sx=0,sy=0;for(int j=0;j<3;j++){sx+=S->c[j]*right[j];sy+=S->c[j]*up[j];}double SR=fmax(S->Lf,fmax(S->Lb,S->W))*(1+S->flare)+S->H*.6+10+S->blade_width+S->blade_tooth;
 #pragma omp parallel for schedule(dynamic,2)
 for(int y=0;y<H;y++){int*ix=malloc((n+1)*sizeof(int));for(int x=0;x<W;x++)for(int s=0;s<4;s++){int k=(y*W+x)*4+s;double cx=(x+((s&1)+.5)/2-pvx)/scale,cy=(pvy-(y+((s>>1)+.5)/2))/scale;int m=0;
  for(int i=0;i<n;i++){double dx=cx-S2[i*6],dy=cy-S2[i*6+1],l=S2[i*6+4],u=l>1e-12?(dx*S2[i*6+2]+dy*S2[i*6+3])/l:0;u=cl(u);dx-=u*S2[i*6+2];dy-=u*S2[i*6+3];if(dx*dx+dy*dy<=S2[i*6+5])ix[m++]=i;}
  int us=useshell&&((cx-sx)*(cx-sx)+(cy-sy)*(cy-sy)<SR*SR);hit[k]=0;tt[k]=800;if(!m&&!us)continue;double o[3];for(int j=0;j<3;j++)o[j]=cx*right[j]+cy*up[j]-fwd[j]*400.;
  double t=260.;int h=0;for(int it=0;it<260;it++){double p[3]={o[0]+fwd[0]*t,o[1]+fwd[1]*t,o[2]+fwd[2]*t};double d=scene(P,ix,m,ng,S,us,p,0,0);if(d<.01){h=1;break;}t+=d>.02?(d<3?d*.6:d*.8):.015;if(t>560.)break;}
  hit[k]=h;tt[k]=t;if(!h)continue;double p[3]={o[0]+fwd[0]*t,o[1]+fwd[1]*t,o[2]+fwd[2]*t};double g[3],e=.25;
  for(int j=0;j<3;j++){double a[3]={p[0],p[1],p[2]},b[3]={p[0],p[1],p[2]};a[j]+=e;b[j]-=e;g[j]=scene(P,ix,m,ng,S,us,a,0,0)-scene(P,ix,m,ng,S,us,b,0,0);}
  double l=sqrt(g[0]*g[0]+g[1]*g[1]+g[2]*g[2]);if(l<1e-6)l=1e-6;for(int j=0;j<3;j++)g[j]/=l;
  double c0=g[0]*right[0]+g[1]*right[1]+g[2]*right[2],c1=g[0]*up[0]+g[1]*up[1]+g[2]*up[2],c2=-(g[0]*fwd[0]+g[1]*fwd[1]+g[2]*fwd[2]);ncam[k*3]=c0;ncam[k*3+1]=c1;ncam[k*3+2]=c2;
  double v=.52+.62*(c0*L[0]+c1*L[1]+c2*L[2]);v=v<0?0:v>1?1:v;if(c1<0)v-=.14*-c1;if(c2>.7)v+=.06*(c2-.7);li[k]=v;
  // occlusion toward normal and sky, full scene
  double ao=0,wt=0;static const double D[5]={1.6,3.5,6.5,10.5,16};for(int j=0;j<5;j++){double q[3];for(int i=0;i<3;i++)q[i]=p[i]+(g[i]*.75+(i==1)*.5)*D[j];double d=scene(P,all,n,ng,S,useshell,q,0,0);double w=1./(1+j*.35);ao+=w*(1-cl(d/(D[j]*.8)));wt+=w;}aoo[k]=ao/wt;li[k]-=aok*ss(.12,.95,ao/wt);
  int G,I;scene(P,ix,m,ng,S,us,p,&G,&I);grp[k]=G;ids[k]=I;
  if(G==99){Sc c;shell(S,p,&c);double q[3];toshell(S,p,q);for(int i=0;i<3;i++)loc[k*3+i]=q[i];sc[k*6]=c.id;sc[k*6+1]=c.e;sc[k*6+2]=c.cen;sc[k*6+3]=c.ring;sc[k*6+4]=c.rim;sc[k*6+5]=c.yl;}
  else{double q[3];restp(P+I,p,q);for(int i=0;i<3;i++)loc[k*3+i]=q[i];unsigned c=0;sc[k*6]=-1;if(P[I].pat==1||(P[I].pat==3||P[I].pat==4)){sc[k*6+1]=scales(q,P[I].psize,&c);sc[k*6+2]=(c&65535);}else if(P[I].pat==2){sc[k*6+1]=fabs(skinrelief(P+I,p)/P[I].pamp-.5);sc[k*6+2]=0;}else{sc[k*6+1]=9;sc[k*6+2]=0;}}
 }free(ix);}free(S2);free(all);}
// helpers for Python: height of the bare dome, scute inradius and full-scene distance (attachment tests)
double dome_y(const Shell*S,double x,double z){double lo=lift(S,z),hi=lo+S->H*1.3;for(int i=0;i<50;i++){double m=.5*(lo+hi),p[3]={x,m,z};if(shq(S,p,0,0)<1)lo=m;else hi=m;}return .5*(lo+hi);}
double rim_lift(const Shell*S,double z){return lift(S,z);}
void shell_sample(const Shell*S,const double*w,int n,double*d,double*o){for(int i=0;i<n;i++){Sc c;d[i]=shell(S,w+i*3,&c);o[i*6]=c.id;o[i*6+1]=c.e;o[i*6+2]=c.cen;o[i*6+3]=c.ring;o[i*6+4]=c.rim;o[i*6+5]=c.yl;}}
void scene_sample(const Prim*P,int n,int ng,const Shell*S,int us,const double*w,int m,double*d){int*all=malloc((n+1)*sizeof(int));for(int i=0;i<n;i++)all[i]=i;for(int i=0;i<m;i++)d[i]=scene(P,all,n,ng,S,us,w+i*3,0,0);free(all);}
