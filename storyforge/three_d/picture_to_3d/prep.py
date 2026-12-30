from PIL import Image,ImageFilter
import numpy as np
from scipy import ndimage as nd
def clean(p):
    a=np.array(Image.open(p).convert('RGBA')).astype(np.float32)
    al=a[...,3]; lab,n=nd.label(al>128)
    big=np.argmax(nd.sum(al>128,lab,range(1,n+1)))+1
    keep=nd.binary_dilation(lab==big,iterations=2)
    al=np.where(keep,np.clip((al-100)/130,0,1),0)
    return np.dstack([a[...,:3],al*255]).astype(np.uint8)
def sq(a,box=None,pad=0.10,size=1024):
    im=Image.fromarray(a)
    b=box or im.getchannel('A').point(lambda v:255 if v>40 else 0).getbbox()
    im=im.crop(b);w,h=im.size;s=int(max(w,h)*(1+2*pad))
    c=Image.new('RGBA',(s,s),(255,255,255,0));c.paste(im,((s-w)//2,(s-h)//2))
    pre=np.array(c).astype(np.float32);al=pre[...,3:]/255
    rgb=Image.fromarray((pre[...,:3]*al+255*(1-al)).astype(np.uint8))
    print(b,s);return rgb.resize((size,size),Image.LANCZOS)
f=clean('b/malli/malli_01_front_standing.png')
Image.fromarray(f).save('front.png'); sq(f).save('in_body.png')
h=clean('a/MALLI_ANIMATION_ASSETS/02_HEAD_AND_TORSO/MALLI_HEAD.png');sq(h).save('in_head.png')
for n in('02_side_left','03_side_right','04_walking','05_happy','06_surprised','07_frightened','08_angry'):
    Image.fromarray(clean(f'b/malli/malli_{n}.png')).save(n[3:]+'.png')
