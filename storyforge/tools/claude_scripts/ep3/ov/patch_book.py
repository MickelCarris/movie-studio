import cv2, numpy as np, glob
from PIL import Image, ImageDraw, ImageFont
FB='/home/claude/tamil/fonts/MuktaMalar-Bold.ttf'
REF=cv2.imread('bk_2600.png'); paper=REF[600,800].astype(int)
def nonpaper(F,alpha):
    p=(paper*alpha); d=np.abs(F.astype(int)-p).sum(2)
    # ruling lines are bluish-grey light; treat as paper-ish: only strong deviations
    return d>110*max(alpha,0.2)
# geometry
gutter=None
row=REF[400]; dark=np.where(np.abs(row.astype(int)-paper).sum(1)>150)[0]; dark=dark[(dark>500)&(dark<800)]
gx=int(np.median(dark)); print('gutter x',gx)
LP=(200,90,gx-12,630); RP=(gx+12,90,1085,630)
def text_masks(F,alpha):
    m=nonpaper(F,alpha).astype(np.uint8)
    x0,y0,x1,y1=RP; sub=m[y0:y1,x0:x1]
    n,lab,st,_=cv2.connectedComponentsWithStats(sub,8)
    hand=np.zeros_like(sub); txt=np.zeros_like(sub)
    for i in range(1,n):
        x,y,w,h,a=st[i]
        if a>900 or x+w>=x1-x0-2 or y<=1: hand[lab==i]=1
        else: txt[lab==i]=1
    H=np.zeros_like(m); T=np.zeros_like(m); H[y0:y1,x0:x1]=hand; T[y0:y1,x0:x1]=txt
    x0,y0,x1,y1=LP; T[y0:y1,x0:x1]=m[y0:y1,x0:x1]
    return H,T
def clean(F,T,H):
    out=F.copy(); M=cv2.dilate(T,np.ones((5,5),np.uint8))|0
    for (x0,y0,x1,y1) in (LP,RP):
        sub=out[y0:y1,x0:x1]; mm=(M[y0:y1,x0:x1]>0)|(cv2.dilate(H,np.ones((3,3),np.uint8))[y0:y1,x0:x1]>0)
        for r in range(sub.shape[0]):
            ok=~mm[r]
            if ok.sum()>20:
                val=np.median(sub[r][ok],0)
                sub[r][M[y0+r,x0:x1]>0]=val
    return out
# final extents per right-page line, from ref frame text comps
H,T=text_masks(REF,1.0)
ys,xs=np.where(T[RP[1]:RP[3],RP[0]:RP[2]]>0); ys+=RP[1]; xs+=RP[0]
# cluster rows into lines
rows=np.unique(ys); lines=[]; cur=[rows[0]]
for r in rows[1:]:
    if r-cur[-1]>6: lines.append((cur[0],cur[-1])); cur=[r]
    else: cur.append(r)
lines.append((cur[0],cur[-1])); print('right lines',lines)
FINAL=[]
for a,b in lines:
    sel=(ys>=a)&(ys<=b); FINAL.append((xs[sel].min(),xs[sel].max(),a,b))
print(FINAL)
# left text bbox
_,TL=None,None
