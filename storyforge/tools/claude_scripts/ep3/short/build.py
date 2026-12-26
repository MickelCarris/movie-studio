import json, numpy as np, cv2, subprocess, soundfile as sf, sys
from PIL import Image, ImageDraw, ImageFont
sys.path.insert(0,'/home/claude/ep3')
FPS=30; W,H=1080,1920; SR=48000
SRC='/home/claude/ep3/ov/patched_en.mp4'
FB='/home/claude/tamil/fonts/MuktaMalar-Bold.ttf'
def F(sz): return ImageFont.truetype(FB,sz,layout_engine=ImageFont.Layout.RAQM)
EMO=ImageFont.truetype('/usr/share/fonts/truetype/noto/NotoColorEmoji.ttf',109)
def emoji(ch,size):
    im=Image.new('RGBA',(140,140),(0,0,0,0)); ImageDraw.Draw(im).text((4,4),ch,font=EMO,embedded_color=True)
    im=im.crop(im.getbbox()); return im.resize((size,int(size*im.height/im.width)),Image.LANCZOS)
def read_frames(a,b):
    p=subprocess.Popen(['ffmpeg','-v','error','-ss',f'{a/FPS:.6f}','-i',SRC,'-frames:v',str(b-a),'-f','rawvideo','-pix_fmt','bgr24','-'],stdout=subprocess.PIPE)
    out=[]
    while True:
        x=p.stdout.read(1280*720*3)
        if len(x)<1280*720*3: break
        out.append(np.frombuffer(x,np.uint8).reshape(720,1280,3))
    return out
WIDE=[(134.53,147.27),(144.0,147.0)]
def layout(fr,t_orig):
    src=fr[0:575]
    bg=cv2.resize(src,(W*src.shape[0]//H if False else 324, 576)); bg=cv2.resize(cv2.GaussianBlur(cv2.resize(src[:, 320:960],(90,160)),(0,0),6),(W,H))
    bg=(bg*0.45).astype(np.uint8)
    wide=any(a<=t_orig<b for a,b in WIDE)
    if wide:
        c=fr[140:655,200:1280]; m=c.copy(); y=600
    else:
        c=src[:, 640-236:640+236]; m=cv2.resize(c,(1080,int(575*1080/472)),interpolation=cv2.INTER_LANCZOS4); y=300
    bg[y:y+m.shape[0]]=m
    return bg
# --- text layers
title=Image.new('RGBA',(W,240),(0,0,0,0)); d=ImageDraw.Draw(title)
tf=F(62); tw=d.textlength('ஆபரேஷன் பானைத் தலை',font=tf); e=emoji('😂',66); x0=(W-tw-e.width-16)/2
d.text((x0,160),'ஆபரேஷன் பானைத் தலை',font=tf,anchor='ls',fill=(255,206,84,255),stroke_width=7,stroke_fill=(40,20,0,255))
title.alpha_composite(e,(int(x0+tw+16),100))
TITLE=np.array(title)
def subimg(t):
    f=F(64); dd=ImageDraw.Draw(Image.new('L',(1,1))); words=t.split(' '); lines=[]; cur=''
    for w in words:
        tr=(cur+' '+w).strip()
        if dd.textlength(tr,font=f)<=980 or not cur: cur=tr
        else: lines.append(cur); cur=w
    lines.append(cur)
    im=Image.new('RGBA',(W,90*len(lines)+30),(0,0,0,0)); dr=ImageDraw.Draw(im)
    for k,l in enumerate(lines): dr.text((W/2,70+k*90),l,font=f,anchor='ms',fill=(255,255,255,255),stroke_width=6,stroke_fill=(0,0,0,255))
    return np.array(im)
def over(fr,L,y,alpha=1.0,x=0):
    h,w=L.shape[:2]
    if x<0: L=L[:,-x:]; x=0
    if x+L.shape[1]>W: L=L[:,:W-x]
    h,w=L.shape[:2]; a=L[...,3:]/255.0*alpha; reg=fr[y:y+h,x:x+w].astype(np.float32)
    fr[y:y+h,x:x+w]=(reg*(1-a)+L[...,2::-1]*a).astype(np.uint8)
# --- subtitles for main part
Lj=json.load(open('lines.json')); K=json.load(open('kt.json')); S=json.load(open('split.json'))
cnt={}; text=[]
for l in Lj: cnt[l['sp']]=cnt.get(l['sp'],0)+1; text.append(S[l['sp']]['paras'][cnt[l['sp']]-1])
T0=117.70; A0=3536; B0=4818
subs=[]
for i in range(24,36):
    st=K[i]['t']-T0; en=min(K[i]['end']+0.25, K[i+1]['t']-0.03)-T0
    subs.append((st,en,subimg(text[i])))
END_LINE=['ஹலோ! பானைக்குள்ள இருந்து பாலா பேசுறேன்!','எனக்கு ஒண்ணுமே தெரியல...','ஆனா நீங்க லைக் பண்ணது மட்டும் தெரியுது!','சப்ஸ்க்ரைப் பண்ணுங்க,','கமெண்ட் போடுங்க...','இல்லன்னா நான் மறுபடியும் குட்டையில குதிச்சுடுவேன்!']
ES=[(0.08,0.62),(0.88,2.86),(3.12,4.62),(4.88,7.04),(7.36,8.44),(8.68,9.48),(9.70,12.02)]
main=read_frames(A0,B0); T_main=(B0-A0+5)/FPS
p=subprocess.Popen(['ffmpeg','-v','error','-y','-f','rawvideo','-pix_fmt','bgr24','-s',f'{W}x{H}','-r','30','-i','-','-c:v','libx264','-preset','veryfast','-crf','18','-pix_fmt','yuv420p','short/v.mp4'],stdin=subprocess.PIPE)
n=0
def put_subs(fr,t,lst):
    for a,b,img in lst:
        if a<=t<b: over(fr,img,1690-img.shape[0]//2)
for k in range(len(main)+5):
    src=main[0] if k<5 else main[k-5]; t=k/FPS
    fr=layout(src,T0+t if k>=5 else 117.87); over(fr,TITLE,0); put_subs(fr,t,subs); p.stdin.write(fr.tobytes())
# ending: bala pot talking, ping-pong
talk=read_frames(3540,3760); seq=talk+talk[::-1]+talk
NE=int(12.1*FPS)
esubs=[]
segs=[(ES[0][0],ES[1][1],END_LINE[0]),(ES[2][0],ES[2][1],END_LINE[1]),(ES[3][0],ES[3][1],END_LINE[2]),(ES[4][0],ES[4][1],END_LINE[3]),(ES[5][0],ES[5][1],END_LINE[4]),(ES[6][0],12.1,END_LINE[5])]
for a,b,tx in segs: esubs.append((a,b,subimg(tx)))
def button(txt,col,emo):
    f=F(58); im=Image.new('RGBA',(340,120),(0,0,0,0)); d=ImageDraw.Draw(im)
    d.rounded_rectangle((4,4,336,116),radius=56,fill=col+(255,),outline=(255,255,255,255),width=5)
    e=emoji(emo,60); im.alpha_composite(e,(20,30)); d.text((208,80),txt,font=F(46),anchor='ms',fill=(255,255,255,255))
    return np.array(im)
BTN=[(5.6,button('லைக்',(30,110,230),'👍'),10),(7.36,button('சப்ஸ்க்ரைப்',(220,30,30),'🔔'),370),(8.68,button('கமெண்ட்',(30,160,80),'💬'),730)]
def pop(t0,t):
    u=(t-t0)/0.25
    if u<0: return 0
    if u>=1: return 1.0
    return 1.0+0.08*np.sin(u*np.pi)
for k in range(NE):
    t=k/FPS; fr=layout(seq[k%len(seq)],120.0); over(fr,TITLE,0); put_subs(fr,t,esubs)
    for t0,img,x in BTN:
        s=pop(t0,t)
        if s<=0: continue
        h,w=img.shape[:2]; im=cv2.resize(img,(int(w*s),int(h*s)),interpolation=cv2.INTER_AREA)
        over(fr,im,1440-im.shape[0]//2,1.0,x+w//2-im.shape[1]//2)
    p.stdin.write(fr.tobytes())
# splash callback
sp=read_frames(round(144.4*FPS),round(146.6*FPS))
for k,src in enumerate(sp):
    fr=layout(src,144.4+k/FPS); over(fr,TITLE,0); p.stdin.write(fr.tobytes())
p.stdin.close(); p.wait()
nf=len(main)+5+NE+len(sp); print('frames',nf, nf/FPS)
# ---- audio
A,_=sf.read('/home/claude/ep3/tv48.wav'); E,_=sf.read('/home/claude/ep3/en2_48.wav')
mainA=A[int(T0*SR):int(T0*SR)+int(T_main*SR)].copy()
g=int(0.25*SR); mainA[-g:]*=np.linspace(1,0,g)[:,None]
# ending bed: calm ambience from english audio in the street scene gaps
EN=[x for x in json.load(open('en_tx.json')) if x['speaker']!='SFX']
ez=np.zeros(len(E),bool)
for x in EN: ez[int((x['start']-0.15)*SR):int((x['end']+0.35)*SR)]=True
parts=[]; i=int(118*SR)
while i<int(134*SR):
    if not ez[i]:
        j=i
        while j<int(134*SR) and not ez[j]: j+=1
        if j-i>int(0.4*SR): parts.append(E[i:j])
        i=j
    else: i+=1
bedsrc=np.concatenate(parts); needE=int(12.1*SR); bed=np.resize(bedsrc,(needE,2)) if len(bedsrc)<needE else bedsrc[:needE].copy()
v,vsr=sf.read('short/bala_end.wav'); subprocess.run(['ffmpeg','-v','error','-y','-i','short/bala_end.wav','-ar','48000','/tmp/be.wav']); v,_=sf.read('/tmp/be.wav')
v=v[int(0.2*SR):]; v=np.stack([v,v],1)
def rms(z): return np.sqrt(np.mean(z**2))+1e-7
vt=rms(mainA[mainA.mean(1)!=0]) ; v=v*(0.13/ np.percentile(np.abs(v),99.5)*1.0)
endA=bed*0.8; m=min(len(v),needE); endA[:m]+=v[:m]
spA=E[int(144.4*SR):int(146.6*SR)].copy(); spA[-int(0.3*SR):]*=np.linspace(1,0,int(0.3*SR))[:,None]
Y=np.concatenate([mainA,endA,spA]); Y=np.clip(Y,-0.98,0.98); sf.write('short/a.wav',Y,SR); print('audio',len(Y)/SR)
