import json, numpy as np, subprocess, sys
sys.path.insert(0,'/home/claude/ep3'); import subrender as R
S=json.load(open('subs.json')); FPS=30; W,H=1920,1080
ev=[]
for st,en,t,i in S:
    cs=R.chunks(t); tot=sum(len(c) for c in cs); a=st
    for c in cs:
        b=a+(en-st)*len(c)/tot
        img=R.render(c); ev.append((int(round(a*FPS)),int(round(b*FPS)),img)); a=b
P=subprocess.Popen(['ffmpeg','-v','error','-i','video_only.mp4','-f','rawvideo','-pix_fmt','bgr24','-'],stdout=subprocess.PIPE)
Q=subprocess.Popen(['ffmpeg','-v','error','-y','-f','rawvideo','-pix_fmt','bgr24','-s','1920x1080','-r','30','-i','-','-i','new_audio.wav','-map','0:v','-map','1:a',
   '-c:v','libx264','-preset','veryfast','-crf','18','-pix_fmt','yuv420p','-c:a','aac','-b:a','192k','-shortest','-movflags','+faststart','/tmp/ep3ta2.mp4'],stdin=subprocess.PIPE)
n=0; k=0
pre=[(a,b,img[...,2::-1].astype(np.float32),img[...,3:].astype(np.float32)/255) for a,b,img in ev]
while True:
    buf=P.stdout.read(W*H*3)
    if len(buf)<W*H*3: break
    F=np.frombuffer(buf,np.uint8).reshape(H,W,3)
    while k<len(pre) and pre[k][1]<=n: k+=1
    if k<len(pre) and pre[k][0]<=n<pre[k][1]:
        F=F.copy(); a,b,rgb,al=pre[k]; h=rgb.shape[0]; y0=H-30-h
        reg=F[y0:y0+h].astype(np.float32); F[y0:y0+h]=(reg*(1-al)+rgb*al).astype(np.uint8)
    Q.stdin.write(F.tobytes() if isinstance(F,np.ndarray) else F); n+=1
Q.stdin.close(); Q.wait(); print('frames',n,'events',len(ev))
