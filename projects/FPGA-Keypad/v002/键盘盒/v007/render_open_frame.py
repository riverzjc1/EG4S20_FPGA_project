import bpy, math, json
from pathlib import Path
from mathutils import Vector
OUT=Path(__file__).resolve().parent/'mechanical'
g=json.loads((OUT/'render_geometry.json').read_text())
# Independent background process, not the user's open Blender scene.
bpy.ops.wm.read_factory_settings(use_empty=True)
s=bpy.context.scene
s.unit_settings.system='METRIC';s.unit_settings.scale_length=.001
s.render.engine='CYCLES';s.cycles.samples=40
s.render.resolution_x=1600;s.render.resolution_y=1000;s.render.resolution_percentage=100
s.render.image_settings.file_format='PNG'
s.world=bpy.data.worlds.new('Studio');s.world.use_nodes=True
s.world.node_tree.nodes.get('Background').inputs['Color'].default_value=(.68,.72,.79,1)
s.world.node_tree.nodes.get('Background').inputs['Strength'].default_value=.7
def mat(name,color,metal=0):
    m=bpy.data.materials.new(name);m.diffuse_color=(*color,1);m.use_nodes=True
    p=next(n for n in m.node_tree.nodes if n.type=='BSDF_PRINCIPLED')
    p.inputs['Base Color'].default_value=(*color,1);p.inputs['Roughness'].default_value=.34;p.inputs['Metallic'].default_value=metal
    return m
navy=mat('Printed frame',(.045,.11,.19));green=mat('PCB reference',(.02,.3,.15));white=mat('Switch housing',(.72,.76,.75));red=mat('Stem',(.62,.02,.015));silver=mat('Hardware',(.42,.46,.51),.85);dark=mat('Housing base',(.04,.045,.05));floor=mat('Background',(.86,.88,.9))
def mesh(name,verts,faces,material):
    me=bpy.data.meshes.new(name);me.from_pydata(verts,[],faces);me.update();ob=bpy.data.objects.new(name,me);s.collection.objects.link(ob);ob.data.materials.append(material);return ob
v=[(x-50,18-y,11.5-z) for x,y,z in g['frame_vertices']]
frame=mesh('Open frame v007',v,g['frame_triangles'],navy)
def cube(name,location,scale,material,bevel=0):
    bpy.ops.mesh.primitive_cube_add(size=1,location=location);o=bpy.context.object;o.name=name;o.dimensions=scale
    bpy.ops.object.transform_apply(location=False,rotation=False,scale=True);o.data.materials.append(material)
    if bevel:
        m=o.modifiers.new('Edge radius','BEVEL');m.width=bevel;m.segments=3
        o.modifiers.new('Normals','WEIGHTED_NORMAL')
    return o
def cyl(name,x,y,z,r,h,material,n=64):
    bpy.ops.mesh.primitive_cylinder_add(vertices=n,radius=r,depth=h,location=(x,y,z));o=bpy.context.object;o.name=name;o.data.materials.append(material);return o
pcb=cube('PCB envelope 94x28x1.6',(0,0,12.3),(94,28,1.6),green)
references=[pcb]
for x in [-28.575,-9.525,9.525,28.575]:
    references.extend([cube('Switch lower envelope',(x,0,14.6),(13.95,13.95,3),dark,.25),
        cube('Switch upper illustrative housing',(x,0,19),(15.6,14,5.8),white,.5),
        cube('Red stem illustrative',(x,0,23),(6,6,3),red,.3)])
for x,y in g['parameters']['mount_holes_xy']:
    references += [cyl('M2x8 screw shank',x,y,9.1,1,8,silver),cyl('M2 head',x,y,14.1,1.9,2,silver),cyl('M2 ordinary hex nut',x,y,6.7,4/math.sqrt(3),1.6,silver,6)]
# Visual references only: actual electrical footprints remain in the EDA source.
references.append(cube('JST connector illustrative',(0,-7,8),(12,6,7),white,.3))
ground=cube('ground',(0,0,-.6),(2000,2000,1),floor)
def point(o,p):o.rotation_euler=(Vector(p)-o.location).to_track_quat('-Z','Y').to_euler()
bpy.ops.object.light_add(type='AREA',location=(0,-40,140));light=bpy.context.object;light.data.energy=160000;light.data.shape='DISK';light.data.size=100;point(light,(0,0,0))
bpy.ops.object.light_add(type='AREA',location=(-90,40,75));light=bpy.context.object;light.data.energy=110000;light.data.size=90;point(light,(0,0,0))
bpy.ops.object.camera_add(location=(55,-100,90));cam=bpy.context.object;cam.data.type='ORTHO';cam.data.ortho_scale=132;point(cam,(0,0,11));s.camera=cam
bpy.ops.wm.save_as_mainfile(filepath=str(OUT/'Open_Frame_v007_preview.blend'))
s.render.filepath=str(OUT/'assembly_v007.png');bpy.ops.render.render(write_still=True)
for o in references:o.hide_render=True
cam.location=(55,-100,70);point(cam,(0,0,4));s.render.filepath=str(OUT/'frame_v007.png');bpy.ops.render.render(write_still=True)
print('RENDER_DONE')
