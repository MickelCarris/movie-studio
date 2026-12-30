import bpy,sys,math,numpy as np
from mathutils import Vector
bpy.ops.wm.read_factory_settings(use_empty=True);sc=bpy.context.scene
d=np.load('/home/claude/malli/chubby.npz');P,P0,F,wf,base,part=d['P'],d['UV'],d['F'],d['wf'],d['base']/255,d['part']
K=1.25/650; V=np.stack([(P[:,0]-672)*K,-P[:,2]*K,(710-P[:,1])*K],1).astype(np.float32)
me=bpy.data.meshes.new('m');me.vertices.add(len(V));me.vertices.foreach_set('co',V.ravel());me.loops.add(F.size);me.polygons.add(len(F));me.loops.foreach_set('vertex_index',F.astype(np.int32).ravel());me.polygons.foreach_set('loop_start',np.arange(0,F.size,3,dtype=np.int32));me.polygons.foreach_set('use_smooth',np.ones(len(F),bool));me.update(calc_edges=True)
lin=np.where(base<=.04045,base/12.92,((base+.055)/1.055)**2.4)
a=me.color_attributes.new('Col','FLOAT_COLOR','POINT');a.data.foreach_set('color',np.c_[lin,np.ones(len(V))].astype(np.float32).ravel())
a=me.attributes.new('wf','FLOAT','POINT');a.data.foreach_set('value',wf.astype(np.float32))
uv=me.uv_layers.new(name='UVMap');u=np.stack([(P0[:,0]-480)/380,1-(P0[:,1]-40)/696],1)[F.ravel()];uv.data.foreach_set('uv',u.astype(np.float32).ravel())
o=bpy.data.objects.new('m',me);sc.collection.objects.link(o)
m=bpy.data.materials.new('m');m.use_nodes=True;t=m.node_tree;b=t.nodes['Principled BSDF']
vc=t.nodes.new('ShaderNodeVertexColor');vc.layer_name='Col';im=t.nodes.new('ShaderNodeTexImage');im.image=bpy.data.images.load('/home/claude/malli/'+(sys.argv[2] if len(sys.argv)>2 else 'x4_front.png'));im.image.alpha_mode='CHANNEL_PACKED';im.interpolation='Cubic'
at=t.nodes.new('ShaderNodeAttribute');at.attribute_name='wf';mx=t.nodes.new('ShaderNodeMixRGB');t.links.new(at.outputs['Fac'],mx.inputs[0]);t.links.new(vc.outputs[0],mx.inputs[1]);t.links.new(im.outputs[0],mx.inputs[2]);t.links.new(mx.outputs[0],b.inputs['Base Color'])
t.links.new(mx.outputs[0],b.inputs['Emission Color']);b.inputs['Emission Strength'].default_value=.10;b.inputs['Roughness'].default_value=.55;b.inputs['Specular IOR Level'].default_value=.3;b.inputs['Subsurface Weight'].default_value=.12;b.inputs['Subsurface Scale'].default_value=.006;b.inputs['Subsurface Radius'].default_value=(1,.4,.25)
me.materials.append(m)
w=bpy.data.worlds.new('w');sc.world=w;w.use_nodes=True;w.node_tree.nodes['Background'].inputs[0].default_value=(.75,.78,.85,1);w.node_tree.nodes['Background'].inputs[1].default_value=.75
cam=bpy.data.objects.new('c',bpy.data.cameras.new('c'));sc.collection.objects.link(cam);sc.camera=cam
l=bpy.data.lights.new('s','AREA');l.energy=38;l.size=1.2;l.color=(1,.92,.82);lo=bpy.data.objects.new('s',l);sc.collection.objects.link(lo);lo.parent=cam
sc.render.engine='CYCLES';sc.cycles.samples=24;sc.cycles.use_denoising=True;sc.view_settings.view_transform='Standard'
for i,(ang,z,dist,W,H) in enumerate([(0,.64,3.4,420,760),(35,.64,3.4,420,760),(-75,.64,3.4,420,760),(180,.64,3.4,420,760),(0,1.06,1.5,560,560),(-28,1.06,1.5,560,560),(50,1.06,1.5,560,560)]):
    r=math.radians(ang);cam.data.lens=50 if i<4 else 85;dist=dist if i<4 else 2.6;cam.data.lens=cam.data.lens if i<4 else 140;cam.location=(dist*math.sin(r),-dist*math.cos(r),z);cam.rotation_euler=(math.pi/2,0,r);lo.location=(-.9,.8,-.3*0+.2);lo.rotation_euler=(-.35,-.35,0)
    sc.render.resolution_x,sc.render.resolution_y=W,H;sc.render.filepath=f'/home/claude/malli/v{i}.png';bpy.ops.render.render(write_still=True)
