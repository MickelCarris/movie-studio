import subprocess, numpy as np, json, cv2
S=json.load(open('cropsegs.json')); W,H=1280,720
seg=np.zeros(8800,int); 
for k,s in enumerate(S): seg[s['a']:s['b']]=k
P=subprocess.Popen(['ffmpeg','-v','error','-i','ov/patched.mp4','-f','rawvideo','-pix_fmt','bgr24','-'],stdout=subprocess.PIPE)
Q=subprocess.Popen(['ffmpeg','-v','error','-y','-f','rawvideo','-pix_fmt','bgr24','-s','1920x1080','-r','30','-i','-','-c:v','libx264','-preset','veryfast','-crf','14','-pix_fmt','yuv420p','clean1080.tmp.mp4'],stdin=subprocess.PIPE)
n=0
while True:
    b=P.stdout.read(W*H*3)
    if len(b)<W*H*3: break
    F=np.frombuffer(b,np.uint8).reshape(H,W,3)
    s=S[seg[n]]
    if s['crop']: F=F[0:576,s['x0']:s['x0']+1024]
    Q.stdin.write(cv2.resize(F,(1920,1080),interpolation=cv2.INTER_CUBIC).tobytes()); n+=1
Q.stdin.close(); Q.wait()
import os; os.rename('clean1080.tmp.mp4','clean1080.mp4'); print(n)
