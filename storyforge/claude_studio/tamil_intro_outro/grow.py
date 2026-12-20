import numpy as np, cv2, math
from skimage.graph import MCP_Geometric
from make import emblem, paste, glow_dot, ease, eout
E=emblem(1.3); A=E[...,3]>60
n,lab,st,cen=cv2.connectedComponentsWithStats(A.astype(np.uint8),8)
main=int(np.argmax(st[1:,4]))+1
M=(lab==main)
cost=np.where(M,1.0,np.inf)
ys,xs=np.where(M); sp=(455,260); k=np.argmin((ys-sp[0])**2+(xs-sp[1])**2); start=(ys[k],xs[k])
geo,_=MCP_Geometric(cost).find_costs([start]); geo[~M]=np.inf
yy_,xx_=np.mgrid[0:E.shape[0],0:E.shape[1]]; NEAR=(~M)&((yy_-455)**2+(xx_-260)**2<110**2)
GMAX=np.nanmax(np.where(np.isfinite(geo),geo,np.nan))
leaves=[];birds=[]
for i in range(1,n):
    if i==main: continue
    x,y,w,h,ar=st[i]; patch=E[y:y+h,x:x+w].copy(); patch[...,3]=(patch[...,3]*(lab[y:y+h,x:x+w]==i)).astype(np.uint8)
    cx,cy=cen[i]
    if w>h*2.5: birds.append((patch,cx,cy)); continue
    d=np.sqrt((ys-cy)**2+(xs-cx)**2); j=np.argmin(d); g=geo[ys[j],xs[j]]
    leaves.append((patch,cx,cy,g/GMAX))
def tree_layer(fr,cx0,cy0,prog,t):
    """prog 0..1 growth; draws onto frame with emblem centre at (cx0,cy0)"""
    R=prog*GMAX*1.02
    L=E.copy(); m=np.clip((R-geo)/10.0,0,1); m[~np.isfinite(geo)]=0
    L[...,3]=(L[...,3]*(m*M+NEAR)).astype(np.uint8)
    paste(fr,L,cx0,cy0)
    ox,oy=cx0-260,cy0-260
    if 0<prog<1:  # glowing growth tips
        tip=np.where((geo>R-8)&(geo<=R))
        if len(tip[0]):
            sel=np.random.default_rng(int(t*30)).choice(len(tip[0]),min(5,len(tip[0])),replace=False)
            for s in sel: glow_dot(fr,ox+tip[1][s],oy+tip[0][s],9,(255,225,140),0.5)
    for (patch,cx,cy,g) in leaves:
        k=(prog-g*0.95)/0.12
        if k<=0: continue
        sc=min(1.0,eout(k))*(1+0.25*math.sin(min(1,k)*math.pi)) if k<1.5 else 1.0
        paste(fr,patch,ox+cx,oy+cy,min(1,k*1.5),scale=max(0.05,sc))
    return
def birds_layer(fr,cx0,cy0,t,t0):
    ox,oy=cx0-260,cy0-260
    for i,(patch,cx,cy) in enumerate(birds):
        k=ease((t-t0-i*0.15)/0.9)
        if k<=0: continue
        dx=(1-k)*(-120 if cx<260 else 120); dy=(1-k)*-40+math.sin(t*3+i)*3
        paste(fr,patch,ox+cx+dx,oy+cy+dy,k)
