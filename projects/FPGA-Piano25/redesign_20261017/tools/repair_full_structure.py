"""Connect boundary-key rests, then check the entire printable carrier."""
from pathlib import Path
import copy
import hashlib
import json
import struct
import FreeCAD as A
import Part

R = Path(__file__).resolve().parents[1]
T, N, P, E = (R / n for n in ('cad-step', 'cad-native', 'print_packet', 'evidence'))
V = A.Vector
old = Part.read(str(T / 'guided_rear_stop_v03.step'))
assert len(old.Solids) == 3
doc = A.newDocument('Full_Stop_v06')
source = doc.addObject('Part::Feature', 'Original_Stop')
source.Shape = old
columns = []
for name, x, width in [('Left_Rest_Link', -1.2, 4.3), ('Right_Rest_Link', 53.9, 2.3)]:
    box = doc.addObject('Part::Box', name)
    box.Length, box.Width, box.Height = width, 3.3, 12.5
    box.Placement.Base = V(x, 142.7, 18.3)
    columns.append(box)
fixed = doc.addObject('Part::MultiFuse', 'Connected_Stop_v06')
fixed.Shapes = [source] + columns
fixed.Refine = True
doc.recompute()
stop = fixed.Shape
assert stop.isValid() and len(stop.Solids) == 1
stop.exportStep(str(T / 'guided_rear_stop_v06.step'))
doc.saveAs(str(N / 'guided_rear_stop_v06.FCStd'))
mesh_shape = stop.copy()
mesh_shape.rotate(V(), V(1, 0, 0), 180)
b = mesh_shape.BoundBox
mesh_shape.translate(V(-b.XMin, -b.YMin, -b.ZMin))
verts, faces = mesh_shape.tessellate(.07)
data = bytearray(b'Piano25 v06 connected boundary rests; roof down'.ljust(80, b' '))
data += struct.pack('<I', len(faces))
for face in faces:
    a, b, c = [verts[i] for i in face]
    normal = (b - a).cross(c - a)
    normal.normalize()
    data += struct.pack('<12fH', *normal, *a, *b, *c, 0)
(P / 'guided_rear_stop_v06.stl').write_bytes(data)

d = json.loads((R / 'complete_design.json').read_text(encoding='utf-8'))
rows = copy.deepcopy(d['rows'])
cache = {'guided_rear_stop_v06': stop,
         'guided_rear_stop_M0_v05': Part.read(str(T / 'guided_rear_stop_M0_v05.step'))}
for row in rows:
    if row['part'] == 'guided_rear_stop_v03':
        row['part'] = 'guided_rear_stop_M0_v05' if row['module'] == 0 else 'guided_rear_stop_v06'
# The user has already soldered all six switches on each board. Keep every case.
for module, unused in enumerate([4, 4, 5, 5, 6]):
    name = f'M{module}_SW{unused}_case'
    if not any(r['name'] == name for r in rows):
        rows.append({'name': name, 'part': f'SW{unused}_case', 'xyz': [module * 57.4 - 1, 40, 8],
                     'rotation': [0, 0, 0], 'group': 'pcb', 'module': module, 'key': None,
                     'color': [.12, .14, .16], 'stage': 3})

def placed(row):
    if row['part'] not in cache:
        cache[row['part']] = Part.read(str(T / (row['part'] + '.step')))
    s = cache[row['part']].copy()
    for angle, axis in zip(row['rotation'], (V(1, 0, 0), V(0, 1, 0), V(0, 0, 1))):
        if angle:
            s.rotate(V(), axis, angle)
    s.translate(V(*row['xyz']))
    return s

shapes = {row['name']: placed(row) for row in rows}
rears = [r for r in rows if r['part'] in ('guided_rear_stop_M0_v05', 'guided_rear_stop_v06')]
keys = [r for r in rows if r['key']]
report = {'revision': 'v06; M0 v05 test components reused', 'stop_solids': len(stop.Solids),
          'stop_volume_mm3': stop.Volume, 'motion_hits': [], 'rest_and_stop': [],
          'static_rear_hits': [], 'rigid_installation_hits': [], 'loose_wire_installation_hits': [],
          'tool_access_hits': [], 'left_to_right_key_loading_hits': [],
          'switch_case_count': sum(r['part'].startswith('SW') and r['part'].endswith('_case') for r in rows),
          'physical_assembly': 'NOT_EXECUTED'}
assert report['switch_case_count'] == 30

obstacles = [r for r in rows if r['group'] != 'keys' and not r.get('lever_pivot')
             and r['part'] != 'shaft_D3_L300']
for key in keys:
    for angle in [i * .4 for i in range(11)]:
        s = shapes[key['name']].copy()
        s.rotate(V(key['xyz'][0], 122, 27.1), V(1, 0, 0), angle)
        for row in obstacles:
            other = shapes[row['name']]
            if s.BoundBox.intersect(other.BoundBox) and s.common(other).Volume > 1e-4:
                report['motion_hits'].append([key['name'], angle, row['name']])
    rest, limit = 0., 0.
    beyond = shapes[key['name']].copy()
    beyond.rotate(V(key['xyz'][0], 122, 27.1), V(1, 0, 0), 4.1)
    for row in rears:
        probe = shapes[row['name']].copy()
        probe.translate(V(0, 0, .01))
        if probe.BoundBox.intersect(shapes[key['name']].BoundBox):
            rest += probe.common(shapes[key['name']]).Volume
        if beyond.BoundBox.intersect(shapes[row['name']].BoundBox):
            limit += beyond.common(shapes[row['name']]).Volume
    report['rest_and_stop'].append({'key': key['name'], 'rest_probe_mm3': rest, 'limit_probe_mm3': limit})
    assert rest > 1e-5 and limit > 1e-5, report['rest_and_stop'][-1]

for rear in rears:
    for row in rows:
        if row['name'] == rear['name'] or row['group'] not in ('frame', 'pcb', 'harness', 'keys'):
            continue
        a, b = shapes[rear['name']], shapes[row['name']]
        if a.BoundBox.intersect(b.BoundBox) and a.common(b).Volume > 1e-4:
            report['static_rear_hits'].append([rear['name'], row['name']])
    for offset in (0, 2, 4, 8, 15, 25, 35):
        s = shapes[rear['name']].copy()
        s.translate(V(0, offset, 0))
        for row in rows:
            if row['name'] == rear['name'] or row['group'] not in ('frame', 'pcb', 'harness', 'keys'):
                continue
            other = shapes[row['name']]
            if s.BoundBox.intersect(other.BoundBox) and s.common(other).Volume > 1e-4:
                target = ('loose_wire_installation_hits' if row['name'].startswith('LINK_')
                          else 'rigid_installation_hits')
                report[target].append([rear['name'], offset, row['name']])

# A 2.9mm tool shaft must still reach each bearing screw with the new backer in place.
for row in [r for r in rows if r['part'] == 'M3x20']:
    x, y, z = row['xyz']
    tool = Part.makeCylinder(1.45, 35, V(x, y, z + 23))
    for rear in rears:
        s = shapes[rear['name']]
        if tool.BoundBox.intersect(s.BoundBox) and tool.common(s).Volume > 1e-4:
            report['tool_access_hits'].append([row['name'], rear['name']])

installed = []
for row in sorted(keys, key=lambda r: r['xyz'][0]):
    for lift in (30, 20, 10, 5, 2, 0):
        s = shapes[row['name']].copy()
        s.translate(V(0, 0, lift))
        for prior in installed:
            other = shapes[prior['name']]
            if s.BoundBox.intersect(other.BoundBox) and s.common(other).Volume > 1e-4:
                report['left_to_right_key_loading_hits'].append([row['name'], prior['name'], lift])
    installed.append(row)

(E / 'full_structure_v06.json').write_text(json.dumps(report, indent=2), encoding='utf-8')
for name in ('motion_hits', 'static_rear_hits', 'rigid_installation_hits', 'tool_access_hits', 'left_to_right_key_loading_hits'):
    assert not report[name], (name, report[name])
Part.makeCompound(list(shapes.values())).exportStep(str(T / 'piano25_full_v06.step'))
print(json.dumps({k: v for k, v in report.items() if k != 'loose_wire_installation_hits'}, indent=2))
