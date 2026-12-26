import cv2, numpy as np, glob, subprocess
from PIL import Image, ImageDraw, ImageFont
F='/home/claude/tamil/fonts/MuktaMalar-Bold.ttf'
W,H=1920,1080
def txt(s,size,col,y,img):
    f=ImageFont.truetype(F,size,layout_engine=ImageFont.Layout.RAQM)
    d=ImageDraw.Draw(img); bb=d.textbbox((0,0),s,font=f,anchor='ls')
    x=(W-(bb[2]-bb[0]))/2-bb[0]; d.text((x,y),s,font=f,fill=col,anchor='ls')
# text layer RGBA at 1080p (baselines from the English card scaled x1.5)
lay=Image.new('RGBA',(W,H),(0,0,0,0))
txt('எபிசோட் 3',60,(224,195,110,255),482,lay)
txt('தங்க விதை',128,(240,196,92,255),628,lay)
txt('மல்லி யாரு?',84,(255,255,255,255),748,lay)
# soft shadow like original (slight dark halo)
L=np.array(lay).astype(np.float32)/255
a=L[...,3:]; rgb=L[...,:3]
ref=cv2.imread('f_1020.png').astype(np.float32)
mask=np.zeros(ref.shape[:2],np.uint8); mask[280:515,300:985]=1
yy,xx=np.mgrid[0:720,0:1280]; r=np.sqrt((xx-640)**2+((yy-190)*1.0)**2).astype(int)
def clean(fr):
    out=fr.copy()
    ok=mask==0
    for ch in range(3):
        prof=np.bincount(r[ok],weights=fr[...,ch][ok],minlength=r.max()+1)/np.maximum(np.bincount(r[ok],minlength=r.max()+1),1)
        # fill gaps by interpolation
        cnt=np.bincount(r[ok],minlength=r.max()+1); idx=np.where(cnt>0)[0]
        prof=np.interp(np.arange(len(prof)),idx,prof[idx])
        out[...,ch][mask==1]=prof[r[mask==1]]
    return out
base_mean=ref.mean()
p=subprocess.Popen(['ffmpeg','-v','error','-y','-f','rawvideo','-pix_fmt','rgb24','-s',f'{W}x{H}','-r','30','-i','-','-c:v','libx264','-preset','veryfast','-crf','18','-pix_fmt','yuv420p','card_ta.mp4'],stdin=subprocess.PIPE)
for n in range(1002,1124):
    fr=cv2.imread(f'f_{n:04d}.png').astype(np.float32)
    m=fr.mean()/base_mean if base_mean else 0
    cl=clean(fr) if m>0.02 else fr
    big=cv2.resize(cl,(W,H),interpolation=cv2.INTER_LANCZOS4)[...,::-1]/255  # rgb
    al=a*min(1,m)
    o=big*(1-al)+rgb*al
    o=np.clip(o*255,0,255).astype(np.uint8)
    if n==1060: cv2.imwrite('still.png',o[...,::-1])
    p.stdin.write(o.tobytes())
p.stdin.close(); p.wait(); print('ok')
