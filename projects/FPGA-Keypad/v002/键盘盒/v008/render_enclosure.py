import bpy,json,math
from pathlib import Path
from mathutils import Vector
OUT=Path(__file__).resolve().parent/'mechanical'
g=json.loads((OUT/'render_geometry.json').read_text())
bpy.ops.wm.read_factory_settings(use_empty=True)
s=bpy.context.scene;s.unit_settings.system='METRIC';s.unit_settings.scale_length=.001
s.render.engine='CYCLES';s.cycles.samples=40
s.render.resolution_x=1600;s.render.resolution_y=1000;s.render.resolution_percentage=100
s.render.image_settings.file_format='PNG'
s.world=bpy.data.worlds.new('Studio');s.world.use_nodes=True
bg=next(n for n in s.world.node_tree.nodes if n.type=='BACKGROUND');bg.inputs['Color'].default_value=(.72,.77,.85,1);bg.inputs['Strength'].default_value=.6
def mat(name,color,metal=0):
    m=bpy.data.materials.new(name);m.diffuse_color=(*color,1);m.use_nodes=True
    p=next(n for n in m.node_tree.nodes if n.type=='BSDF_PRINCIPLED')
    p.inputs['Base Color'].default_value=(*color,1);p.inputs['Roughness'].default_value=.33;p.inputs['Metallic'].default_value=metal
    return m
navy=mat('Case',(.035,.095,.17));lidmat=mat('Cover',(.17,.24,.32));green=mat('PCB envelope',(.02,.28,.13));white=mat('Housing',(.76,.79,.78));red=mat('Stem',(.68,.025,.02));silver=mat('Hardware',(.5,.53,.58),.85);black=mat('Housing base',(.035,.04,.045));groundmat=mat('Ground',(.88,.9,.92))
def mesh(name,data,material):
    me=bpy.data.meshes.new(name);me.from_pydata(data['vertices'],[],data['triangles']);me.update();o=bpy.data.objects.new(name,me);s.collection.objects.link(o);o.data.materials.append(material);return o
body=mesh('Body_v008',g['body'],navy);lid=mesh('Bottom_Cover_v008',g['lid'],lidmat);pcb=mesh('PCB_REFERENCE_94x28',g['pcb'],green)
top=[body,pcb];bottom=[lid]
def cube(name,p,d,mat,bevel=0):
    bpy.ops.mesh.primitive_cube_add(size=1,location=p);o=bpy.context.object;o.name=name;o.dimensions=d
    bpy.ops.object.transform_apply(location=False,rotation=False,scale=True);o.data.materials.append(mat)
    if bevel:
        b=o.modifiers.new('Edges','BEVEL');b.width=bevel;b.segments=3;o.modifiers.new('Normals','WEIGHTED_NORMAL')
    return o
def cyl(name,x,y,z,r,h,mat,n=64):
    bpy.ops.mesh.primitive_cylinder_add(vertices=n,radius=r,depth=h,location=(x,y,z));o=bpy.context.object;o.name=name;o.data.materials.append(mat);return o
for x in (-28.575,-9.525,9.525,28.575):
    top += [cube('Switch lower envelope',(x,0,14.6),(13.95,13.95,3),black,.25),cube('Illustrative switch housing',(x,0,19),(15.6,14,5.8),white,.5),cube('Illustrative red stem',(x,0,23),(6,6,3),red,.3)]
for x in (-43,43):
    for y in (-10,10):
        top += [cyl('PCB screw',x,y,9.1,1,8,silver),cyl('PCB screw head',x,y,14.1,1.9,2,silver),cyl('PCB nut',x,y,6.7,4/math.sqrt(3),1.6,silver,6)]
cover_screws=[];cover_nuts=[]
for x,y in [(-34,22),(34,-22)]:
    cover_screws += [cyl('Cover M2x8',x,y,1.7,1,8,silver),cyl('Cover head',x,y,-3.3,1.9,2,silver)]
    cover_nuts += [cyl('External ordinary cover nut',x,y,3.8,4/math.sqrt(3),1.6,silver,6)]
top += [cube('CN1 illustrative connector',(0,-7,8),(12,6,7),white,.3)]
floor=cube('Ground',(0,0,-5.4),(2000,2000,1),groundmat)
def point(o,p):o.rotation_euler=(Vector(p)-o.location).to_track_quat('-Z','Y').to_euler()
for p,power,size in [((0,-40,140),155000,100),((-85,45,80),115000,90),((0,-100,25),22000,80)]:
    bpy.ops.object.light_add(type='AREA',location=p);o=bpy.context.object;o.data.energy=power;o.data.size=size;point(o,(0,0,5))
bpy.ops.object.camera_add(location=(48,-100,78));cam=bpy.context.object;cam.data.type='ORTHO';cam.data.ortho_scale=140;point(cam,(0,0,9));s.camera=cam
bpy.ops.wm.save_as_mainfile(filepath=str(OUT/'SemiClosed_v008_preview.blend'))
s.render.filepath=str(OUT/'assembly_v008.png');bpy.ops.render.render(write_still=True)
for o in top:o.location.z+=22
for o in cover_nuts:o.location.z+=30
for o in cover_screws:o.hide_render=True
cam.location=(48,-100,78);cam.data.ortho_scale=148;point(cam,(0,0,20))
s.render.filepath=str(OUT/'exploded_v008.png');bpy.ops.render.render(write_still=True)
print('RENDER_DONE')
