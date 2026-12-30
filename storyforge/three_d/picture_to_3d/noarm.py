"""Front picture without the arms, and one free arm by itself, both 4x."""
import numpy as np,torch
from PIL import Image
from scipy import ndimage as nd
src=open('up.py').read().split("for n in ('front'")[0];exec(src)
def up4(a):
    t=torch.from_numpy(a/255).permute(2,0,1)[None].float();return (net(t)[0].permute(1,2,0).clamp(0,1).numpy()*255).astype(np.uint8)
def grow(rgb,ok): i=nd.distance_transform_edt(~ok,return_distances=False,return_indices=True);return rgb[i[0],i[1]]
f=np.array(Image.open('x4_front.png')).astype(float);h=np.array(Image.open('x4_happy.png')).astype(float)
yy,xx=np.mgrid[0:2784,0:1520];X=xx/4+480-672;Y=yy/4+40
# line the lower half of the other picture up with this one
def edge(im,y): r=im[int((y-40)*4)];q=np.where(r[:,3]>128)[0];return q.min()/4+480,q.max()/4+480
print([ (y,edge(f,y),edge(h,y)) for y in(395,410,520,600,640)])
o=f.copy();w=np.clip((Y-384)/6,0,1)[...,None];o=f*(1-w)+h*w
r,g,b=f[...,0],f[...,1],f[...,2]
skin=(b/np.maximum(r,1)>.36)&(f.mean(-1)>62)
cut=(Y>323)&(Y<392)&(abs(X)>np.interp(Y,[323,330,345,388,392],[60,56,55.5,62,64]))
hairy=nd.binary_dilation(f.mean(-1)<60,iterations=3)&(abs(X)<np.interp(Y,[335,350],[62,50]))
o[...,3]=np.where(cut&~hairy,0,o[...,3])
Image.fromarray(o.astype(np.uint8)).save('x4_noarm.png')
def sq(a,name,pad=.10):
    al=a[...,3];q=np.argwhere(al>40);y0,x0=q.min(0);y1,x1=q.max(0)+1;c=a[y0:y1,x0:x1];h_,w_=c.shape[:2];s=int(max(h_,w_)*(1+2*pad));C=np.full((s,s,3),255.);A=c[...,3:]/255
    oy,ox=(s-h_)//2,(s-w_)//2;C[oy:oy+h_,ox:ox+w_]=c[...,:3]*A+255*(1-A);Image.fromarray(C.astype(np.uint8)).resize((1024,1024),3).save(f'in_{name}.png');print(name,'box',x0,y0,x1,y1)
sq(o,'bare')
import glob
a=np.array(Image.open(glob.glob('b/malli/*04_walk*')[0]).convert('RGBA')).astype(np.float32)[290:490,720:850]
al=np.clip((a[...,3]-100)/130,0,1);big=up4(grow(a[...,:3],al>.95));A=np.array(Image.fromarray((al*255).astype(np.uint8)).resize((520,800),3)).astype(float)
yy,xx=np.mgrid[0:800,0:520];r,g,b=[big[...,i].astype(float) for i in range(3)]
Image.fromarray(np.dstack([big,A.astype(np.uint8)])).save('x4_wing.png')

sk=(A>120)&(b/np.maximum(r,1)>.36)&(big.mean(-1)>70)
line=np.interp(yy,[60,170,250,300],[118,96,74,0]);ln2=np.interp(xx,[90,165],[112,78])
m=(A>120)&(xx>line)&(yy>ln2)&~((yy>250)&(xx<72))
lab,k=nd.label(m);m=lab==np.argmax(nd.sum(m,lab,range(1,k+1)))+1;m=nd.binary_fill_holes(m)
ms=nd.gaussian_filter(m.astype(float),5)>.5;good=nd.binary_erosion(ms,iterations=6)&sk&~((xx<112)&(yy<185));rgb=grow(big,good);e=np.clip((nd.gaussian_filter(ms.astype(float),1.5)-.3)/.4,0,1)
arm=np.dstack([rgb,(e*255).astype(np.uint8)]).astype(float);Image.fromarray(arm.astype(np.uint8)).save('x4_arm.png');sq(arm,'arm')
W=Image.new('RGB',(1560,1040),'#6688aa');n=Image.open('x4_noarm.png');n.thumbnail((570,1040));W.paste(n,(0,0),n);n=Image.open('x4_wing.png');W.paste(n,(600,0),n);q=Image.open('in_arm.png').resize((500,500));W.paste(q,(1060,0));Image.Image.save(W,'lay3.jpg')
