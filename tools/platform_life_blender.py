"""Load the original v048 station in background mode, run this file with -- output.blend.
Retain its lights, camera, animation and collections. Never save over the source file.
"""
import math
import sys
from pathlib import Path
import bpy
from mathutils import Vector

ASSETS = Path(__file__).resolve().parents[1] / "assets"
SCENE = bpy.context.scene
LABELS = {
    "Kiosk": "售票亭｜亭身与屋面", "Office": "售票亭｜票柜与台灯",
    "Counter": "售票亭｜黄铜格栅与柜台", "EnamelSigns": "售票亭｜招牌与票面",
    "Cafe": "木桌｜咖啡与瓷器", "Porcelain": "木桌｜咖啡表面与信件",
    "Binding": "长椅｜书封与书签", "Pages": "长椅｜云海图志书页",
    "Post": "长椅｜车票与信封", "Letters": "长椅｜票面与邮戳",
    "Parasol": "导览柱｜折拢的红伞", "News": "长椅｜云海铁路旧报",
}


def nodes_for(name):
    mat=bpy.data.materials.new(name)
    mat.use_nodes=True
    tree=mat.node_tree
    tree.nodes.clear()
    def add(kind,x,y):
        node=tree.nodes.new('ShaderNode'+kind)
        node.location=(x,y)
        return node
    return mat,add,tree.links.new


def surface(printed):
    mat,add,link=nodes_for("月湖线｜印刷图集" if printed else "月湖线｜木作、黄铜与釉彩")
    bs=add("BsdfPrincipled",150,220)
    link(bs.outputs[0],add("OutputMaterial",490,220).inputs["Surface"])
    if printed:
        image=add("TexImage",-360,210)
        image.image=bpy.data.images.load(str(ASSETS/"textures/platform-print.png"))
        image.image.pack()
        link(image.outputs[0],bs.inputs["Base Color"])
        link(image.outputs[0],bs.inputs["Emission Color"])
        bs.inputs["Emission Strength"].default_value=.17
        bs.inputs["Roughness"].default_value=.64
        return mat
    color=add("VertexColor",-1000,320)
    color.layer_name="Color"
    st=add("TexCoord",-1220,10)
    params=add("SeparateXYZ",-930,20)
    link(st.outputs["UV"],params.inputs[0])
    link(params.outputs["X"],bs.inputs["Metallic"])
    rough=add("Math",-690,-60)
    rough.operation="SUBTRACT"
    rough.inputs[0].default_value=1.
    link(params.outputs["Y"],rough.inputs[1])
    link(rough.outputs[0],bs.inputs["Roughness"])
    bright=add("Math",-430,-160)
    bright.operation="LESS_THAN"
    bright.inputs[1].default_value=.10
    link(rough.outputs[0],bright.inputs[0])
    link(bright.outputs[0],bs.inputs["Emission Strength"])
    link(color.outputs[0],bs.inputs["Emission Color"])
    def textured(name,y):
        t=add("TexImage",-1400,y)
        t.image=bpy.data.images.load(str(ASSETS/"textures"/name))
        t.image.colorspace_settings.name='Non-Color'
        t.image.pack()
        t.projection='BOX'
        t.projection_blend=.16
        link(st.outputs["Object"],t.inputs[0])
        return t
    varnish=textured("wood_table_001_rough_1k.jpg",-535)
    scuffs=textured("blue_metal_plate_rough_1k.jpg",-900)
    grain=add("TexImage",-880,660)
    grain.image=bpy.data.images.load(str(ASSETS/"textures/wood_table_001_diff_1k.jpg"))
    grain.image.colorspace_settings.name='Non-Color'
    grain.image.pack()
    grain.projection='BOX'
    grain.projection_blend=.17
    link(st.outputs["Object"],grain.inputs[0])
    channel=add("SeparateColor",-530,590)
    link(grain.outputs[0],channel.inputs[0])
    mask=add("Math",-435,150)
    mask.operation='COMPARE'
    mask.inputs[1].default_value=.011
    mask.inputs[2].default_value=.001
    link(params.outputs[0],mask.inputs[0])
    wood=add("MixRGB",-195,375)
    wood.blend_type='OVERLAY'
    link(mask.outputs[0],wood.inputs[0])
    link(color.outputs[0],wood.inputs[1])
    grade=add("Math",-353,717)
    grade.operation="MULTIPLY"
    grade.inputs[1].default_value=2.06
    link(channel.outputs[0],grade.inputs[0])
    link(grade.outputs[0],wood.inputs[2])
    weather=add("MixRGB",-605,-550)
    link(mask.outputs[0],weather.inputs[0])
    link(scuffs.outputs[0],weather.inputs[1])
    link(varnish.outputs[0],weather.inputs[2])
    polish=add("Math",-332,-437)
    polish.operation="MULTIPLY_ADD"
    polish.inputs[1].default_value=.72
    polish.inputs[2].default_value=-.191
    link(weather.outputs[0],polish.inputs[0])
    finish=add("Math",-101,-284)
    finish.operation="ADD"
    link(polish.outputs[0],finish.inputs[0])
    link(rough.outputs[0],finish.inputs[1])
    link(finish.outputs[0],bs.inputs["Roughness"])
    link(wood.outputs[0],bs.inputs["Base Color"])
    return mat


def vapor(obj):
    # Replace the game-only particle quads with a small moving volume for Cycles.
    verts,faces=[],[]
    for j in range(19):
        t=j/18
        r=.003+.024*math.sin(math.pi*t)**.76
        for i in range(16):
            a=math.tau*i/16
            verts.append((r*math.cos(a)+t*(.027+.021*math.sin(10*t)),
                          r*math.sin(a)+.012*math.sin(t*8),.24*t))
            if j:
                k=16*j+i
                b=16*j+(i+1)%16
                faces.append((k-16,b-16,b,k))
    faces.extend([tuple(reversed(range(16))),tuple(range(288,304))])
    geo=bpy.data.meshes.new("杯口｜热气体积")
    geo.from_pydata(verts,[],faces)
    geo.update()
    obj.data=geo
    obj.name="木桌｜蒸汽"
    mat,add,link=nodes_for("月湖线｜散射蒸汽")
    noise=add("TexNoise",-600,40)
    noise.noise_dimensions='4D'
    noise.inputs["Scale"].default_value=3.
    noise.inputs["W"].driver_add("default_value").driver.expression="frame/62"
    contrast=add("MapRange",-330,40)
    contrast.inputs["From Min"].default_value=.41
    contrast.inputs["From Max"].default_value=.71
    contrast.inputs["To Max"].default_value=7.
    link(noise.outputs[0],contrast.inputs[0])
    scatter=add("VolumeScatter",-84,40)
    link(contrast.outputs[0],scatter.inputs["Density"])
    link(scatter.outputs[0],add("OutputMaterial",174,40).inputs["Volume"])
    geo.materials.append(mat)


def newspaper(obj):
    obj.shape_key_add(name="折线")
    key=obj.shape_key_add(name="风掀起纸角")
    for v in key.data:
        x,y,z=v.co
        f=(x/.312+.5)**2*(y/.207)**2
        v.co.z+=.079*f
        v.co.y-=.113*y*f
    key.driver_add("value").driver.expression="0.51+0.29*sin(frame*0.109)+0.16*sin(frame*0.243)"


def main():
    output=Path(sys.argv[sys.argv.index("--")+1]).resolve()
    if output.exists() or output==Path(bpy.data.filepath).resolve():
        raise FileExistsError(output)
    output.parent.mkdir(exist_ok=True,parents=True)
    group=bpy.data.collections.new("30｜候车区与东端售票亭")
    SCENE.collection.children.link(group)
    before=set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=str(ASSETS/"detail/platform-life.glb"))
    standard,printed=surface(False),surface(True)
    pieces=set(bpy.data.objects)-before
    for obj in sorted(pieces,key=lambda o:o.name):
        key=obj.name.split('_')[0]
        if key=="Steam":
            vapor(obj)
        else:
            obj.name=LABELS[key]
            if key=="News" and obj.data.shape_keys is None:
                newspaper(obj)
            obj.data.materials.clear()
            obj.data.materials.append(standard if len(obj.data.color_attributes) else printed)
        for c in list(obj.users_collection):
            c.objects.unlink(obj)
        group.objects.link(obj)
    lamp=bpy.data.lights.new("售票处｜暖灯","POINT")
    lamp.energy=38.
    lamp.shadow_soft_size=.26
    lamp.color=(1.,.63,.32)
    light=bpy.data.objects.new(lamp.name,lamp)
    light.location=(43.529,3.542,12.265)
    group.objects.link(light)
    desk=bpy.data.lights.new("售票处｜读写灯","POINT")
    desk.energy=4.5
    desk.shadow_soft_size=.054
    desk.color=(1.,.745,.462)
    task=bpy.data.objects.new(desk.name,desk)
    task.location=(43.372,3.488,11.809)
    group.objects.link(task)
    for label,eye,target,fov in [
            ("票房｜柜台", (43.488,1.72,12.011),(43.703,3.389,11.902),47),
            ("候车区｜阅览", (28.42,.526,11.623),(29.69,2.762,11.126),43),
            ("东端｜售票处",(41.93,-1.173,12.264),(43.574,3.37,12.041),48)]:
        data=bpy.data.cameras.new(label)
        data.sensor_fit='VERTICAL'
        data.lens=data.sensor_height/(2*math.tan(math.radians(fov/2)))
        camera=bpy.data.objects.new(label,data)
        camera.location=eye
        camera.rotation_euler=(Vector(target)-Vector(eye)).to_track_quat('-Z','Y').to_euler()
        group.objects.link(camera)
    bpy.ops.object.select_all(action="DESELECT")
    bpy.context.view_layer.objects.active=group.objects["售票亭｜亭身与屋面"]
    bpy.context.view_layer.objects.active.select_set(True)
    bpy.ops.wm.save_as_mainfile(filepath=str(output),compress=True,relative_remap=True)


if __name__=="__main__":
    main()
