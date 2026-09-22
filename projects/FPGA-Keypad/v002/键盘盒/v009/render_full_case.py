import bpy,json,math,sys
from pathlib import Path
from mathutils import Vector
OUT=Path(__file__).resolve().parent/'mechanical'
g=json.loads((OUT/'render_geometry.json').read_text())
bpy.ops.wm.read_factory_settings(use_empty=True)
s=bpy.context.scene;s.unit_settings.system='METRIC';s.unit_settings.scale_length=.001
s.render.engine='CYCLES';s.cycles.samples=48
s.render.resolution_x=1600;s.render.resolution_y=1000;s.render.resolution_percentage=100
s.render.image_settings.file_format='PNG'
s.world=bpy.data.worlds.new('Studio');s.world.use_nodes=True
bg=next(n for n in s.world.node_tree.nodes if n.type=='BACKGROUND');bg.inputs['Color'].default_value=(.72,.77,.85,1);bg.inputs['Strength'].default_value=.6
def mat(name,color,metal=0):
    m=bpy.data.materials.new(name);m.diffuse_color=(*color,1);m.use_nodes=True
    p=next(n for n in m.node_tree.nodes if n.type=='BSDF_PRINCIPLED')
    p.inputs['Base Color'].default_value=(*color,1);p.inputs['Roughness'].default_value=.35;p.inputs['Metallic'].default_value=metal
    return m
navy=mat('Graphite blue',(.04,.065,.09));ivory=mat('Warm light cover',(.73,.74,.70));green=mat('PCB envelope',(.02,.22,.10));white=mat('Cap ivory',(.89,.86,.77));red=mat('Kailh red',(.65,.025,.02));silver=mat('Hardware',(.4,.43,.48),.85);black=mat('Switch base',(.018,.021,.025));blue=mat('Accent cap',(.08,.28,.4));groundmat=mat('Ground',(.83,.85,.87))
def mesh(name,data,material):
    me=bpy.data.meshes.new(name);me.from_pydata(data['vertices'],[],data['triangles']);me.update();o=bpy.data.objects.new(name,me);s.collection.objects.link(o);o.data.materials.append(material);return o
tray=mesh('Tray_v009',g['tray'],navy);carrier=mesh('Carrier_v009',g['carrier'],navy);cover=mesh('Cover_v009',g['cover'],ivory);pcb=mesh('PCB_REFERENCE',g['pcb'],green)
module=[carrier,pcb];caps=[];bolts=[]
def cube(name,p,d,material,bevel=0):
    bpy.ops.mesh.primitive_cube_add(size=1,location=p);o=bpy.context.object;o.name=name;o.dimensions=d
    bpy.ops.object.transform_apply(location=False,rotation=False,scale=True);o.data.materials.append(material)
    if bevel:
        b=o.modifiers.new('Edges','BEVEL');b.width=bevel;b.segments=3;o.modifiers.new('Normals','WEIGHTED_NORMAL')
    return o
def cyl(name,x,y,z,r,h,material,n=64):
    bpy.ops.mesh.primitive_cylinder_add(vertices=n,radius=r,depth=h,location=(x,y,z));o=bpy.context.object;o.name=name;o.data.materials.append(material);return o
def cap(x,material):
    vertices=[(x+dx*a,dy*a,z) for a,z in [(9,22),(6.7,29)] for dx,dy in [(-1,-1),(1,-1),(1,1),(-1,1)]]
    faces=[(0,3,2,1),(4,5,6,7),(0,1,5,4),(1,2,6,5),(2,3,7,6),(3,0,4,7)]
    o=mesh('DSA 1U illustrative cap',{'vertices':vertices,'triangles':faces},material)
    b=o.modifiers.new('Rounded edges','BEVEL');b.width=.7;b.segments=5
    bpy.context.view_layer.objects.active=o;bpy.ops.object.modifier_apply(modifier=b.name)
    bpy.ops.mesh.primitive_uv_sphere_add(segments=64,ring_count=32,radius=18,location=(x,0,45.5));cut=bpy.context.object
    b=o.modifiers.new('DSA dish illustration','BOOLEAN');b.operation='DIFFERENCE';b.object=cut
    bpy.context.view_layer.objects.active=o;bpy.ops.object.modifier_apply(modifier=b.name);bpy.data.objects.remove(cut,do_unlink=True)
    o.modifiers.new('Normals','WEIGHTED_NORMAL');return o
for i,x in enumerate((-28.575,-9.525,9.525,28.575)):
    module += [cube('Switch lower envelope',(x,0,14.6),(13.95,13.95,3),black,.2),cube('Switch upper illustration',(x,0,19),(15.6,14,5.8),black,.45),cube('Red stem illustration',(x,0,23),(5.8,5.8,3),red,.2)]
    caps.append(cap(x,blue if i==3 else white))
for x in (-43,43):
    for y in (-10,10):
        module += [cyl('PCB M2x8',x,y,9.1,1,8,silver),cyl('PCB head',x,y,14.1,1.9,2,silver),cyl('PCB nut',x,y,6.7,4/math.sqrt(3),1.6,silver,6)]
for x,y in [(-43,19),(43,-19)]:
    bolts += [cyl('Case M2x20',x,y,7.5,1,20,silver),cyl('Case screw head',x,y,18.5,1.9,2,silver),cyl('Hex socket illustration',x,y,19.51,.8,.03,black,6)]
    cyl('Bottom ordinary nut',x,y,-1.3,4/math.sqrt(3),1.6,silver,6)
module += [cube('CN1 illustrative connector',(0,-7,8),(12,6,7),white,.3)]
floor=cube('Ground',(0,0,-4.55),(2000,2000,1),groundmat)
def point(o,p):o.rotation_euler=(Vector(p)-o.location).to_track_quat('-Z','Y').to_euler()
for p,power,size in [((0,-40,140),155000,100),((-85,45,80),115000,90),((0,-100,25),22000,80)]:
    bpy.ops.object.light_add(type='AREA',location=p);o=bpy.context.object;o.data.energy=power;o.data.size=size;point(o,(0,0,10))
bpy.ops.object.camera_add(location=(48,-105,90));cam=bpy.context.object;cam.data.type='ORTHO';cam.data.ortho_scale=139;point(cam,(0,0,10));s.camera=cam
bpy.ops.wm.save_as_mainfile(filepath=str(OUT/'FullCover_v009_preview.blend'))
if '--exploded-only' not in sys.argv:
    s.render.filepath=str(OUT/'assembly_v009.png');bpy.ops.render.render(write_still=True)
for o in module:o.location.z+=22
cover.location.z+=43
for o in caps:o.location.z+=63
for o in bolts:o.location.z+=58
cam.location=(62,-120,108);cam.data.ortho_scale=215;point(cam,(0,0,42))
s.render.filepath=str(OUT/'exploded_v009.png');bpy.ops.render.render(write_still=True)
print('RENDER_DONE')
