import sys; sys.path.insert(0,'/home/claude/movie-studio/storyforge/three_d')
from film import *
src=open('/home/claude/malli/see.py').read()
W,H,S=960,540,40
sc,cam=setup(W,H,S); village.build(); village.light(); lamp=fill(cam)
a=src.index("d=np.load"); b=src.index("w=bpy.data.worlds"); exec(src[a:b])
def go(n,*k,e=5,rz=0):
    lamp.data.energy=e; o.rotation_euler=(0,0,rz); aim(cam,*k); sc.render.filepath=f'/home/claude/malli/{n}.png'; bpy.ops.render.render(write_still=True)
go('s1',(0.15,-2.0,1.06),(0.02,0,0.99),68,2.8,(0,-0.14,1.05),e=4,rz=0.0)
go('s2',(0.3,-3.6,0.9),(0.05,0,0.64),50,4,(0,0,1),e=9,rz=0.45)
