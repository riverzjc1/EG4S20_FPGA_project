"""Render real CAD trial pieces in a separate factory-startup Blender process."""
import bpy,json,math,sys
from pathlib import Path
from mathutils import Vector
cad=Path(sys.argv[sys.argv.index('--')+1])
bpy.ops.object.select_all(action='SELECT');bpy.ops.object.delete(use_global=False)
scene=bpy.context.scene;scene.unit_settings.scale_length=.001
def mat(name,rgb,metal=0):
    m=bpy.data.materials.new(name);m.use_nodes=True
    n=next(n for n in m.node_tree.nodes if n.type=='BSDF_PRINCIPLED')
    n.inputs['Base Color'].default_value=(*rgb,1);n.inputs['Metallic'].default_value=metal
    n.inputs['Roughness'].default_value=.32;return m
mats={'white':mat('Ivory',(.85,.83,.78)),'black':mat('Black',(.01,.017,.024)),
      'frame':mat('Frame',(.08,.16,.22)),'wood':mat('Backing',(.35,.21,.1)),
      'pcb':mat('PCB placeholder',(.018,.20,.055)),'metal':mat('Metal',(.55,.60,.65),.8),
      'felt':mat('Soft pads',(.11,.035,.027)),'keeper':mat('Keeper',(.14,.28,.36))}
comps=json.loads((cad/'components.json').read_text());objects=[]
def load(c):
    before=set(bpy.data.objects);bpy.ops.wm.stl_import(filepath=str(cad/f"{c['part']}.stl"))
    ob=next(iter(set(bpy.data.objects)-before))
    # Checked mm exports; Blender importer also reports mm-coordinate mesh units.
    ob.location=(c['x'],c['y'],c['z']);ob.name=c['name']
    p=c['part'];key='white' if p.startswith('white_') and 'felt' not in p else 'black' if p=='black' else 'frame'
    if p=='keeper':key='keeper'
    elif c['role']=='wood':key='wood'
    elif p=='pcb_envelope':key='pcb'
    elif c['role'] in ('metal','upper_washer'):key='metal'
    elif 'felt' in p:key='felt'
    ob.data.materials.append(mats[key]);objects.append((c,ob))
    return ob
def helix(c,height):
    # Illustrative coils replace rigid clearance tubes only in presentation.
    points=[];turns=12;wire=.55;radius=2.725
    for i in range(481):
        f=i/480;a=2*math.pi*turns*f
        points.append((radius*math.cos(a),radius*math.sin(a),.275+f*(height-.55)))
    data=bpy.data.curves.new('Illustrative spring, not a manufacturing winding','CURVE')
    data.dimensions='3D';data.bevel_depth=wire/2;data.bevel_resolution=2
    spl=data.splines.new('POLY');spl.points.add(len(points)-1)
    for p,v in zip(spl.points,points):p.co=(*v,1)
    ob=bpy.data.objects.new(c['name'],data);scene.collection.objects.link(ob)
    ob.location=(c['x'],c['y'],c['z']);ob.data.materials.append(mats['metal'])
    objects.append((c,ob));return ob
for c in comps:
    if c['role']=='spring_envelope':helix(c,16 if c['part'].endswith('white') else 17)
    else:load(c)
camdata=bpy.data.cameras.new('Camera');cam=bpy.data.objects.new('Camera',camdata)
scene.collection.objects.link(cam);scene.camera=cam;camdata.type='ORTHO';camdata.ortho_scale=470
def view(loc,target):
    cam.location=loc;cam.rotation_euler=(Vector(target)-cam.location).to_track_quat('-Z','Y').to_euler()
view((510,-210,285),(165,97,22))
for name,loc,power,size in [('Key',(0,-80,320),3200000,240),('Fill',(340,220,320),2800000,240)]:
    d=bpy.data.lights.new(name,'AREA');d.energy=power;d.size=size
    ob=bpy.data.objects.new(name,d);scene.collection.objects.link(ob);ob.location=loc
    ob.rotation_euler=(Vector((165,90,20))-ob.location).to_track_quat('-Z','Y').to_euler()
scene.world.color=(.15,.15,.15)
try:scene.render.engine='CYCLES'
except TypeError:pass
if hasattr(scene,'cycles'):scene.cycles.samples=32
formats=[x.identifier for x in scene.render.image_settings.bl_rna.properties['file_format'].enum_items]
assert 'PNG' in formats;scene.render.image_settings.file_format='PNG'
scene.render.resolution_x=1400;scene.render.resolution_y=900;scene.render.resolution_percentage=100
bpy.ops.wm.save_as_mainfile(filepath=str(cad/'piano25_wood.blend'))
scene.render.filepath=str(cad/'piano25_assembled.png');bpy.ops.render.render(write_still=True)
for c,ob in objects:
    if c['role'] in ('key','upper_washer'):ob.location.z+=48
    if c['part']=='keeper':ob.location.z+=90
view((510,-180,310),(165,100,67));camdata.ortho_scale=580
scene.render.filepath=str(cad/'piano25_exploded.png');bpy.ops.render.render(write_still=True)
print('PASS: full25 assembly and exploded CAD renders (springs illustrative)')
