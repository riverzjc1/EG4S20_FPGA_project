"""Isolated mesh/envelope review, NOT native CAD or production acceptance.

Run with Blender --background --factory-startup --python this.py -- REPO_ROOT.
Reads verified v003 STL and native PCB readback; never rewrites either source.
"""
import bpy, bmesh, hashlib, json, math, sys
from pathlib import Path
from mathutils import Vector

root = Path(sys.argv[sys.argv.index('--') + 1])
cad = root/'projects/FPGA-Piano25/v003/cad'
pcb = root/'projects/FPGA-Piano25/pcb/v001'
out = pcb/'tests/assembly_audit_20260929'
out.mkdir(parents=True, exist_ok=True)
native = json.loads((pcb/'tests/2026-09-29-structured-routing-native-final.json').read_text(encoding='utf-8'))
comps = json.loads((cad/'components.json').read_text(encoding='utf-8'))
keys = json.loads((cad/'keys.json').read_text(encoding='utf-8'))
sources = [cad/'components.json', cad/'keys.json', pcb/'tests/2026-09-29-structured-routing-native-final.json']
sources += sorted(cad.glob('*.stl'))
hashes = {str(p.relative_to(root)): hashlib.sha256(p.read_bytes()).hexdigest() for p in sources}
bpy.ops.object.select_all(action='SELECT'); bpy.ops.object.delete(use_global=False)
scene = bpy.context.scene
scene.unit_settings.scale_length = .001

def mat(name, rgb, metal=0):
    m = bpy.data.materials.new(name); m.diffuse_color = (*rgb, 1); m.use_nodes = True
    n = m.node_tree.nodes.get('Principled BSDF')
    n.inputs['Base Color'].default_value = (*rgb, 1)
    n.inputs['Metallic'].default_value = metal; n.inputs['Roughness'].default_value = .38
    return m

mats = {'white': mat('Existing white keys', (.82,.79,.70)),
        'black': mat('Existing black keys', (.025,.03,.045)),
        'frame': mat('Existing frame', (.12,.22,.32)),
        'wood': mat('Existing wood', (.38,.24,.12)),
        'pcb': mat('Existing PCB exact outline', (.025,.24,.08)),
        'metal': mat('Fastener envelopes', (.55,.59,.64), .8),
        'felt': mat('Existing felt', (.16,.035,.025)),
        'device': mat('Unqualified component envelope', (.045,.055,.07)),
        'copper': mat('Native top copper', (.92,.37,.10), .5),
        'alert': mat('Zero clearance annotation', (1,.03,.01)),
        'budget': mat('10mm component contract', (.96,.48,.025))}
cache = {}; originals = []; added = []; records = []

def load(part):
    if part not in cache:
        before = set(bpy.data.objects)
        bpy.ops.wm.stl_import(filepath=str(cad/f'{part}.stl'))
        ob = next(iter(set(bpy.data.objects)-before)); cache[part] = ob.data
        bpy.data.objects.remove(ob, do_unlink=True)
    ob = bpy.data.objects.new(part, cache[part]); scene.collection.objects.link(ob)
    return ob

for c in comps:
    ob = load(c['part']); ob.location = (c['x'],c['y'],c['z']); ob.name = c['name']
    p = c['part']
    kind = 'white' if p.startswith('white_') and 'felt' not in p else 'black' if p=='black' else 'frame'
    if c['role']=='wood': kind='wood'
    elif c['role']=='pcb': kind='pcb'
    elif c['role'] in ('metal','upper_washer','spring_envelope'): kind='metal'
    elif 'felt' in p: kind='felt'
    if not ob.data.materials: ob.data.materials.append(mats[kind])
    originals.append((c,ob))

def box(name, low, high, kind='device', provenance='explicit hypothetical envelope'):
    bpy.ops.mesh.primitive_cube_add(size=1, location=tuple((a+b)/2 for a,b in zip(low,high)))
    ob=bpy.context.object; ob.name=name; ob.dimensions=tuple(b-a for a,b in zip(low,high))
    bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
    ob.data.materials.append(mats[kind]); added.append(ob)
    records.append({'name':name,'min_mm':list(low),'max_mm':list(high),'provenance':provenance})
    return ob

def cylinder(name, x, y, z, radius, height):
    bpy.ops.mesh.primitive_cylinder_add(vertices=24, radius=radius, depth=height, location=(x,y,z+height/2))
    ob=bpy.context.object; ob.name=name; ob.data.materials.append(mats['metal']); added.append(ob); return ob

def trace(name, a, b, width, kind='copper'):
    cu=bpy.data.curves.new(name,'CURVE'); cu.dimensions='3D'; cu.bevel_depth=width/2; cu.bevel_resolution=0
    s=cu.splines.new('POLY'); s.points.add(1)
    s.points[0].co=(*a,1); s.points[1].co=(*b,1)
    ob=bpy.data.objects.new(name,cu); scene.collection.objects.link(ob); ob.data.materials.append(mats[kind]); added.append(ob)
    return ob

# All physical component shapes are proxies. Heights explicitly remain unqualified.
# IDC rectangles conservatively include the prior measured footprint bounding box,
# NOT a body CAD, mating depth, cable bend envelope, or purchasable plug definition.
for module in range(5):
    added_before = len(added)
    ox=66*module+3
    for c in native['components']:
        ref=c['designator']; x=ox+c['x']*.0254; y=56+c['y']*.0254
        if ref.startswith('D'): w,d,h=3.7,1.6,1.4
        elif ref.startswith('R'):
            if module!=0: continue  # actual DNP assembly variant
            w,d,h=2.0,1.3,.6
        elif ref in ('J6','J7'):
            lo=ox+(0.841 if ref=='J6' else 44.841)
            hi=ox+(14.947 if ref=='J6' else 58.947)
            box(f'M{module+1}_{ref}_FOOTPRINT_10MM_CONTRACT', (lo,64.373,11.6),(hi,97.627,21.6),
                provenance='native 2D full footprint bounds + hypothetical 10mm height; no mated connector CAD')
            continue
        else: w,d,h=7.62,2.54,8.5  # unqualified generic 3-pin header candidate
        box(f'M{module+1}_{ref}_PROXY',(x-w/2,y-d/2,11.6),(x+w/2,y+d/2,11.6+h),
            provenance='native XY/rotation; library size proxy or generic header height assumption')
    for x,y in ((ox+4,60),(ox+56,60),(ox+4,102),(ox+56,102)):
        cylinder('PCB_M3x6_shank_candidate',x,y,5.6,1.5,6)
        cylinder('PCB_M3_head_candidate',x,y,11.6,2.75,3)
    for l in native['lines']:
        if l.get('layer')!=1: continue
        trace('Native top track',(ox+l['startX']*.0254,56+l['startY']*.0254,11.64),
              (ox+l['endX']*.0254,56+l['endY']*.0254,11.64),l['lineWidth']*.0254)
    for ob in added[added_before:]: ob['audit_module']=module

def mesh_volume(ob):
    bm=bmesh.new(); bm.from_mesh(ob.data); volume=abs(bm.calc_volume(signed=True)); bm.free(); return volume

# Actual STL exact Boolean at rest and a stated 0.2 mm adverse placement example.
# This is a mesh audit and does not replace a SolidWorks interference check.
frame=next(ob for c,ob in originals if c['part']=='frame_first_wood')
board=next(ob for c,ob in originals if c['role']=='pcb')
booleans=[]
for delta in (0,-.2,.2):
    sample=board.copy(); sample.data=board.data.copy(); scene.collection.objects.link(sample)
    sample.location.x+=delta
    mod=sample.modifiers.new('AUDIT_INTERSECTION','BOOLEAN'); mod.operation='INTERSECT'; mod.solver='EXACT'; mod.object=frame
    bpy.context.view_layer.objects.active=sample
    bpy.ops.object.modifier_apply(modifier=mod.name)
    booleans.append({'pcb_translation_x_mm':delta,'intersection_volume_mm3':mesh_volume(sample)})
    bpy.data.objects.remove(sample,do_unlink=True)

holes=sorted((round(p['x']*.0254,6),round(p['y']*.0254,6)) for p in native['pads'] if p.get('padNumber','').startswith('H'))
assert holes==[(4.0,4.0),(4.0,46.0),(56.0,4.0),(56.0,46.0)], holes
assert len([c for c in comps if c['role']=='key'])==25
assert booleans[1]['intersection_volume_mm3']>1 and booleans[2]['intersection_volume_mm3']>1, booleans
hard=math.asin(10/145)
motion=[]
for key in keys:
    qmax=math.asin(7.9/65) if key['black'] else hard
    # Main lever underside only. Its guide tabs and spring pilots are outside board Y.
    front_y=85 if key['black'] else 56
    min_z=min(35+(front_y-160)*math.tan(qmax*i/500) for i in range(501))
    motion.append({'pitch':key['pitch'],'black':key['black'],'hard_angle_deg':math.degrees(qmax),
                   'main_lever_underside_lower_bound_z_mm':min_z,'gap_to_21p6_contract_mm':min_z-21.6})
assert min(m['gap_to_21p6_contract_mm'] for m in motion)>3
report={'status':'DIRECT_ASSEMBLY_NOT_ACCEPTED',
        'method':'verified source STL + native PCB XY snapshot, mesh exact booleans and analytic motion bounds; not new SolidWorks acceptance',
        'source_sha256':hashes,'hole_alignment':'PASS_NOMINAL_XY', 'holes_local_mm':holes,
        'board_positions_mm':[[66*i+3,56,10] for i in range(5)],
        'side_edge_nominal_clearance_mm':0,'internal_notch_side_clearance_mm':.4,
        'frame_first_actual_mesh_boolean':booleans,
        'PCB_screw_candidate':{'count':20,'size':'M3x6','engagement_mm':4.4,'tip_z_mm':5.6,'wood_top_z_mm':4,
                               'thread_method':'2.6mm printed pilot only; no qualified metal thread or self-tapping screw contract'},
        'key_motion_contract_501_samples_each':motion,
        'missing':['50 actual contacts and their positive locating mounts / A-before-B actuation dimensions',
                   'qualified mating plugs, cable exits/bend envelopes and strain relief',
                   '20-pin to HX4S20C 40-pin keyed tested conversion harness',
                   'physical fastening, printing and electrical/velocity test'],
        'component_envelopes':records,
        'assembly_sequence_constraint':'PCB screws, row solder bridges and wiring before keys; service requires lifting keys',
        'no_source_mutation':True}
(out/'fit-audit.json').write_text(json.dumps(report,indent=2),encoding='utf-8')
print('FIT_AUDIT',json.dumps({k:report[k] for k in ('status','side_edge_nominal_clearance_mm','frame_first_actual_mesh_boolean','PCB_screw_candidate')},indent=2),flush=True)

camdata=bpy.data.cameras.new('Audit camera'); cam=bpy.data.objects.new('Audit camera',camdata)
scene.collection.objects.link(cam); scene.camera=cam; camdata.type='ORTHO'
def view(loc,target,scale):
    cam.location=loc; cam.rotation_euler=(Vector(target)-cam.location).to_track_quat('-Z','Y').to_euler(); camdata.ortho_scale=scale
for name,loc,power,size in [('Key',(50,-80,340),3500000,250),('Fill',(370,230,300),2800000,230)]:
    d=bpy.data.lights.new(name,'AREA'); d.energy=power; d.size=size
    ob=bpy.data.objects.new(name,d); scene.collection.objects.link(ob); ob.location=loc
    ob.rotation_euler=(Vector((165,95,20))-ob.location).to_track_quat('-Z','Y').to_euler()
scene.world.color=(.2,.2,.2); scene.render.engine='CYCLES'; scene.cycles.samples=20
scene.render.resolution_x=1500; scene.render.resolution_y=950; scene.render.resolution_percentage=100
scene.render.image_settings.file_format='PNG'

def render(name):
    scene.render.filepath=str(out/f'{name}.png'); bpy.ops.render.render(write_still=True)

# Save a review-only merged model at the exact rest coordinates, not a source replacement.
view((510,-220,265),(165,99,23),470)
bpy.ops.wm.save_as_mainfile(filepath=str(out/'piano_pcb_REVIEW_ONLY.blend'))
if '--detail-only' not in sys.argv: render('01_exact_rest_component_proxies')
for c,ob in originals:
    if c['role'] in ('key','upper_washer'): ob.location.z+=62
    if c['part']=='keeper': ob.location.z+=100
view((500,-180,330),(165,97,70),610)
if '--detail-only' not in sys.argv: render('02_exploded_PCB_positions')
# Remove keys from render to expose screws and nominal zero clearance on first module.
for c,ob in originals:
    if c['role'] in ('key','upper_washer','spring_envelope') or c['part']=='keeper': ob.hide_render=True
    elif c['x']>=66 and c['role']!='wood': ob.hide_render=True
for ob in added:
    if ob.get('audit_module',0)>0: ob.hide_render=True
for side in (63,):
    trace('ZERO_SIDE_GAP',(side,98,11.6),(side,98,33),.3,'alert')
view((135,-15,150),(34,81,11),105)
for side in (63,):
    cu=bpy.data.curves.new('Nominal gap annotation','FONT'); cu.body='0 mm'; cu.size=3; cu.align_x='CENTER'
    ob=bpy.data.objects.new('Nominal side clearance 0mm',cu); scene.collection.objects.link(ob)
    ob.location=(side,98,35); ob.rotation_euler=cam.rotation_euler; cu.materials.append(mats['alert'])
render('03_module_edge_contact')
assert all(hashlib.sha256(p.read_bytes()).hexdigest()==hashes[str(p.relative_to(root))] for p in sources)
print('PASS_REVIEW_OUTPUTS_SOURCE_HASHES_UNCHANGED',flush=True)
