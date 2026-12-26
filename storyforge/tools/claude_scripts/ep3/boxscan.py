import subprocess, numpy as np, json, cv2
SRC='ov/patched.mp4'; W,H=1280,720
P=subprocess.Popen(['ffmpeg','-v','error','-i',SRC,'-f','rawvideo','-pix_fmt','bgr24','-'],stdout=subprocess.PIPE)
box=[]; colint=[]
n=0
while True:
    b=P.stdout.read(W*H*3)
    if len(b)<W*H*3: break
    F=np.frombuffer(b,np.uint8).reshape(H,W,3)
    reg=F[600:705:5,60:1220:5].astype(int)
    m=(np.abs(reg-np.array([31,14,15])).sum(2)<30).mean()
    box.append(float(m))
    g=cv2.cvtColor(F[0:586],cv2.COLOR_BGR2GRAY)
    e=np.abs(cv2.Sobel(g,cv2.CV_16S,1,0,ksize=3)).astype(np.float32)+np.abs(cv2.Sobel(g,cv2.CV_16S,0,1,ksize=3))
    colint.append(e.sum(0)[::4].tolist())
    n+=1
json.dump(dict(box=box),open('box.json','w')); np.save('colint.npy',np.array(colint,np.float32))
print(n, sum(1 for x in box if x>0.5))
