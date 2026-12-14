"""Cycles, background mode. Pass -- output_directory [width] after loading the static station.
Bake a white irradiance receiver just above the surveyed stone, excluding moving railcars.
"""
from pathlib import Path
import sys
import bpy
import numpy as np

sys.path.insert(0,str(Path(__file__).resolve().parent))
from bake_v048_floor import X_MIN,X_MAX,Y_MIN,Y_MAX,choose_device

args=sys.argv[sys.argv.index("--")+1:]
out=Path(args[0])
w=int(args[1]) if len(args)>1 else 4096
h=round((Y_MAX-Y_MIN)*w/(X_MAX-X_MIN))
s=bpy.context.scene
s.render.engine='CYCLES'
choose_device(s)
s.cycles.max_bounces=5
s.cycles.diffuse_bounces=3
s.cycles.glossy_bounces=2
s.cycles.transmission_bounces=4
s.cycles.use_denoising=False
s.render.bake.margin=0
for c in bpy.data.collections:
    if 'LIMINAL EXPRESS' in c.name or '伸缩踏步' in c.name:
        c.hide_render=True
for obj in s.objects:
    if obj.type=='VOLUME' or obj.name.startswith(('木桌｜蒸汽','车内顶棚','司机室')):
        obj.hide_render=True
bpy.ops.object.select_all(action='DESELECT')
mesh=bpy.data.meshes.new('Deck light receiver')
uv=[(0,0),(1,0),(1,1),(0,1)]
mesh.from_pydata([(X_MIN+(X_MAX-X_MIN)*x,Y_MIN+(Y_MAX-Y_MIN)*y,10.519) for x,y in uv],[],[(0,1,2,3)])
mesh.update()
layer=mesh.uv_layers.new()
for corner,coord in zip(layer.data,uv):
    corner.uv=coord
obj=bpy.data.objects.new('Light survey',mesh)
s.collection.objects.link(obj)
obj.visible_shadow=False
obj.visible_diffuse=False
obj.visible_glossy=False
obj.select_set(True)
bpy.context.view_layer.objects.active=obj
mat=bpy.data.materials.new('White diffuse')
mat.use_nodes=True
mesh.materials.append(mat)
tree=mat.node_tree
tree.nodes.clear()
target=tree.nodes.new('ShaderNodeOutputMaterial')
bsdf=tree.nodes.new('ShaderNodeBsdfDiffuse')
bsdf.inputs[0].default_value=(1,1,1,1)
tree.links.new(bsdf.outputs[0],target.inputs[0])
img=tree.nodes.new('ShaderNodeTexImage')
img.image=bpy.data.images.new("Bake",width=w,height=h,float_buffer=True,alpha=False)
img.image.colorspace_settings.name='Non-Color'

def capture(label,mode,samples,**options):
    tree.nodes.active=img
    s.cycles.samples=samples
    print('START',label,w,h,s.cycles.device,flush=True)
    bpy.ops.object.bake(type=mode,margin=0,use_clear=True,**options)
    pix=np.empty(w*h*4,dtype=np.float32)
    img.image.pixels.foreach_get(pix)
    data=pix.reshape(h,w,4)[::-1,:,:3].copy()
    print(label,np.quantile(data,[0,.05,.25,.5,.98,1]),flush=True)
    np.save(out/(label+'.npy'),data)

capture('bounce','DIFFUSE',40,pass_filter={'INDIRECT'})
ao=tree.nodes.new('ShaderNodeAmbientOcclusion')
ao.samples=8
ao.inputs['Distance'].default_value=.62
emit=tree.nodes.new('ShaderNodeEmission')
tree.links.new(ao.outputs['AO'],emit.inputs[0])
tree.links.new(emit.outputs[0],target.inputs[0])
if '--reuse-contact' not in args or not (out/'contact.npy').is_file():
    capture('contact','EMIT',8)
