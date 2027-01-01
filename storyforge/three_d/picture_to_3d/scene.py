import sys; sys.path.insert(0,'/home/claude/movie-studio/storyforge/three_d')
from film import *
src=open('/home/claude/malli/see.py').read()
W,H,S=960,540,40
sc,cam=setup(W,H,S); village.build(); village.light(); lamp=fill(cam)
a=src.index("d=np.load"); b=src.index("w=bpy.data.worlds"); exec(src[a:b])
def go(n,*k,e=5,rz=0):
    lamp.data.energy=e; o.rotation_euler=(0,0,rz); aim(cam,*k); sc.render.filepath=f'/home/claude/malli/{n}.png'; bpy.ops.render.render(write_still=True)
lamp.data.size=1.6; lamp.location=(-.7,.55,.6)
for q in bpy.data.objects:
    if q.type=='LIGHT' and q.data.type=='SUN': q.data.energy=3.2; q.data.angle=.12; q.rotation_euler=(1.0,0,-.75)
bpy.context.scene.world.node_tree.nodes['Background'].inputs[1].default_value=1.35
go('s1',(0.15,-3.3,1.04),(0.02,0,0.955),105,2.8,(0,-0.14,1.05),e=26,rz=0.0)
go('s2',(0.3,-4.6,0.9),(0.05,0,0.64),66,4,(0,0,1),e=48,rz=0.4)
