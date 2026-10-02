"""Isolated background Blender render of actual SolidWorks STL geometry.
Run blender --background --factory-startup --python this.py -- CAD_DIR.
"""
import bpy, math, sys, json
from pathlib import Path
from mathutils import Vector

folder = Path(sys.argv[sys.argv.index('--')+1])
# Factory-startup background process only; never touches the user's live scene.
bpy.ops.object.select_all(action='SELECT')
bpy.ops.object.delete(use_global=False)
scene = bpy.context.scene
scene.unit_settings.scale_length = .001
def material(name,color):
    mat=bpy.data.materials.new(name)
    mat.use_nodes=True
    node=next(n for n in mat.node_tree.nodes if n.type=='BSDF_PRINCIPLED')
    node.inputs['Base Color'].default_value=(*color,1)
    node.inputs['Roughness'].default_value=.35
    mat.diffuse_color=(*color,1)
    return mat
ivory=material('Ivory',(.87,.85,.8)); black=material('Black',(.012,.016,.025))
pcb=material('PCB envelope (no copper)',(.028,.22,.09))
bed=material('Bed envelope',(.075,.095,.12))
def load(name,x,y,z,mat,expected_x):
    before=set(bpy.data.objects)
    bpy.ops.wm.stl_import(filepath=str(folder/f'{name}.stl'))
    obj=next(iter(set(bpy.data.objects)-before))
    factor=expected_x/obj.dimensions.x
    obj.scale*=factor
    bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
    # v001 SW STL exports were translated into positive coordinates. Align
    # each mesh back to the native part origin before applying assembly placement.
    expected_min = {'white_L':(-10.75,0,0),'white_R':(-10.75,0,0),
                    'white_LR':(-10.75,0,0),'white_end':(-10.75,0,0),
                    'black':(-5.75,85,0),'bed_envelope':(0,-8,0),
                    'pcb_envelope':(0,0,0)}[name]
    actual_min = [min(v.co[j] for v in obj.data.vertices) for j in range(3)]
    shift = Vector([expected_min[j]-actual_min[j] for j in range(3)])
    for v in obj.data.vertices: v.co += shift
    obj.location=(x,y,z)
    obj.data.materials.clear(); obj.data.materials.append(mat)
    obj.name=f'{name}_{x}'
    return obj
layout=json.loads((folder/'layout.json').read_text())
for i in range(5):
    load('bed_envelope',i*66,0,0,bed,66)
    load('pcb_envelope',3+i*66,82,8,pcb,60)
for info in layout['white_keys']:
    load(info['part'],info['x_mm'],0,35,ivory,21.5)
for x in layout['black_x_mm']:
    load('black',x,0,35,black,11.5)
def camera(name,location,target,ortho):
    data=bpy.data.cameras.new(name)
    obj=bpy.data.objects.new(name,data);scene.collection.objects.link(obj)
    obj.location=location;obj.rotation_euler=(Vector(target)-obj.location).to_track_quat('-Z','Y').to_euler()
    data.type='ORTHO';data.ortho_scale=ortho;scene.camera=obj
    return obj
camera('Overview',(430,-340,360),(165,90,20),440)
for name,loc,power,size in [('Key',(90,-100,350),2200000,230),('Fill',(350,180,280),1600000,190)]:
    light=bpy.data.lights.new(name,'AREA');light.energy=power;light.shape='DISK';light.size=size
    obj=bpy.data.objects.new(name,light);scene.collection.objects.link(obj);obj.location=loc
    obj.rotation_euler=(Vector((165,90,0))-obj.location).to_track_quat('-Z','Y').to_euler()
scene.world.color=(.18,.18,.18)
try: scene.render.engine='CYCLES'
except TypeError: pass
if hasattr(scene,'cycles'): scene.cycles.samples=32
formats=[x.identifier for x in scene.render.image_settings.bl_rna.properties['file_format'].enum_items]
assert 'PNG' in formats
scene.render.image_settings.file_format='PNG'
scene.render.resolution_x=1400;scene.render.resolution_y=800;scene.render.resolution_percentage=100
scene.render.filepath=str(folder/'piano25_overview.png')
bpy.ops.wm.save_as_mainfile(filepath=str(folder/'piano25_layout.blend'))
bpy.ops.render.render(write_still=True)
# Reveal boards: move key objects sideways for an exploded layout view.
for obj in list(scene.objects):
    if obj.name.startswith(('white_','black_')): obj.location.z+=95
scene.camera.location=(420,-280,370)
scene.camera.rotation_euler=(Vector((165,90,80))-scene.camera.location).to_track_quat('-Z','Y').to_euler()
scene.camera.data.ortho_scale=520
scene.render.filepath=str(folder/'piano25_pcb_layout.png')
bpy.ops.render.render(write_still=True)
print('PASS: CAD mesh renders saved; editable blend is the rest layout')
