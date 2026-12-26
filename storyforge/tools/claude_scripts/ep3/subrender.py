import json, numpy as np, cv2
from PIL import Image, ImageDraw, ImageFont, ImageFilter
F='/home/claude/tamil/fonts/MuktaMalar-Bold.ttf'
font=ImageFont.truetype(F,50,layout_engine=ImageFont.Layout.RAQM)
def wrap(t,maxw=1640):
    d=ImageDraw.Draw(Image.new('L',(1,1))); words=t.split(' '); lines=[]; cur=''
    for w in words:
        tr=(cur+' '+w).strip()
        if d.textlength(tr,font=font)<=maxw or not cur: cur=tr
        else: lines.append(cur); cur=w
    lines.append(cur)
    if len(lines)==2:  # balance two lines
        best=None
        for k in range(1,len(words)):
            a=' '.join(words[:k]); b=' '.join(words[k:]); m=max(d.textlength(a,font=font),d.textlength(b,font=font))
            if best is None or m<best[0]: best=(m,[a,b])
        lines=best[1]
    return lines
def render(t):
    lines=wrap(t); lh=70; H=lh*len(lines)+40; W=1920
    im=Image.new('RGBA',(W,H),(0,0,0,0)); d=ImageDraw.Draw(im)
    sh=Image.new('RGBA',(W,H),(0,0,0,0)); ds=ImageDraw.Draw(sh)
    for k,l in enumerate(lines):
        y=20+k*lh+50
        ds.text((W/2+3,y+4),l,font=font,anchor='ms',fill=(0,0,0,170),stroke_width=7,stroke_fill=(0,0,0,170))
        d.text((W/2,y),l,font=font,anchor='ms',fill=(255,255,255,255),stroke_width=5,stroke_fill=(10,10,20,255))
    sh=sh.filter(ImageFilter.GaussianBlur(6))
    out=Image.alpha_composite(sh,im)
    return np.array(out)
import re
def chunks(t):
    if len(wrap(t))<=2: return [t]
    parts=re.split(r'(?<=[.!?,…])\s+',t)
    out=[]; cur=''
    for p in parts:
        tr=(cur+' '+p).strip()
        if len(wrap(tr))<=2 or not cur: cur=tr
        else: out.append(cur); cur=p
    out.append(cur); return out
if __name__=='__main__':
    S=json.load(open('subs.json'))
    fr=cv2.imread('/tmp/test_frame.png')
    for k in (24,37):
        a=render(S[k][2]); h=a.shape[0]; y0=1080-40-h
        al=a[...,3:]/255.0; reg=fr[y0:y0+h].astype(float)
        fr2=fr.copy(); fr2[y0:y0+h]=(reg*(1-al)+a[...,2::-1]*al).astype(np.uint8)
        cv2.imwrite(f'/tmp/subtest{k}.jpg',fr2)
