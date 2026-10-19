"""Remove two detached boundary pads from the M0-only test stopper."""
from pathlib import Path
import json
import struct
import FreeCAD as A
import Part

R = Path(__file__).resolve().parents[1]
T, P, E = R / 'cad-step', R / 'print_packet', R / 'evidence'
V = A.Vector
source = Part.read(str(T / 'guided_rear_stop_v03.step'))
assert source.isValid() and len(source.Solids) == 3
ordered = sorted(source.Solids, key=lambda s: s.Volume, reverse=True)
clean = ordered[0].removeSplitter()
assert clean.isValid() and len(clean.Solids) == 1
assert abs(clean.common(source).Volume - clean.Volume) < 1e-5
clean.exportStep(str(T / 'guided_rear_stop_M0_v05.step'))

d = json.loads((R / 'complete_design.json').read_text(encoding='utf-8'))
cache = {}
def placed(row):
    if row['part'] not in cache:
        cache[row['part']] = Part.read(str(T / (row['part'] + '.step')))
    s = cache[row['part']].copy()
    for a, axis in zip(row['rotation'], (V(1, 0, 0), V(0, 1, 0), V(0, 0, 1))):
        if a:
            s.rotate(V(), axis, a)
    s.translate(V(*row['xyz']))
    return s

rear = clean.copy()
rear.translate(V(0, 0, 3.5))
keys = [r for r in d['rows'] if r['module'] == 0 and r['key']]
assert len(keys) == 5
results = []
for row in keys:
    original = placed(row)
    hits = []
    for index in range(11):
        s = original.copy()
        s.rotate(V(row['xyz'][0], 122, 27.1), V(1, 0, 0), index * .4)
        if s.common(rear).Volume > 1e-4:
            hits.append(index * .4)
    raised = rear.copy()
    raised.translate(V(0, 0, .01))
    rest = original.common(raised).Volume
    beyond = original.copy()
    beyond.rotate(V(row['xyz'][0], 122, 27.1), V(1, 0, 0), 4.1)
    stop = beyond.common(rear).Volume
    assert not hits and rest > 1e-5 and stop > 1e-5, (row['name'], hits, rest, stop)
    results.append({'key': row['name'], 'motion_interference_deg': hits,
                    'rest_probe_volume_mm3': rest, 'travel_stop_probe_volume_mm3': stop})

# One-at-a-time loading avoids holding five unrestrained keys while finding holes.
key_loading_hits, installed_keys = [], []
for row in sorted(keys, key=lambda r: r['xyz'][0]):
    for lift in (30, 20, 10, 5, 2, 0):
        s = placed(row)
        s.translate(V(0, 0, lift))
        for prior_name, prior in installed_keys:
            if s.BoundBox.intersect(prior.BoundBox) and s.common(prior).Volume > 1e-4:
                key_loading_hits.append([row['name'], prior_name, lift])
    installed_keys.append((row['name'], placed(row)))
assert not key_loading_hits, key_loading_hits

obstacles = [(r['name'], placed(r)) for r in d['rows']
             if r['name'] != 'M0_rear' and r['group'] in ('frame', 'pcb', 'harness', 'keys')]
path_hits = []
wire_path_hits = []
for offset in (0, 2, 4, 8, 15, 25, 35):
    s = rear.copy()
    s.translate(V(0, offset, 0))
    for name, other in obstacles:
        if s.BoundBox.intersect(other.BoundBox):
            volume = s.common(other).Volume
            if volume > 1e-4:
                hit = {'offset_mm': offset, 'obstacle': name, 'volume_mm3': volume}
                (wire_path_hits if name.startswith('LINK_') else path_hits).append(hit)
assert not path_hits, path_hits
assert not any(h['offset_mm'] == 0 for h in wire_path_hits), wire_path_hits

print_shape = clean.copy()
print_shape.rotate(V(), V(1, 0, 0), 180)
b = print_shape.BoundBox
print_shape.translate(V(-b.XMin, -b.YMin, -b.ZMin))
vertices, faces = print_shape.tessellate(.07)
data = bytearray(b'M0 v05 stopper: single solid, no detached boundary pads'.ljust(80, b' '))
data += struct.pack('<I', len(faces))
for face in faces:
    a, b, c = [vertices[i] for i in face]
    n = (b - a).cross(c - a)
    n.normalize()
    data += struct.pack('<12fH', *n, *a, *b, *c, 0)
(P / 'guided_rear_stop_M0_v05.stl').write_bytes(data)
report = {'scope': 'M0 five-key mechanical test only; not for cross-module black keys',
          'source_solids': len(source.Solids), 'cleaned_solids': len(clean.Solids),
          'source_volume_mm3': source.Volume, 'cleaned_volume_mm3': clean.Volume,
          'removed_pad_volumes_mm3': [s.Volume for s in ordered[1:]],
          'keys': results, 'installation_path_hits': path_hits,
          'left_to_right_key_loading_hits': key_loading_hits,
          'key_loading_order': [r['name'] for r in sorted(keys, key=lambda r: r['xyz'][0])],
          'bearing_screw_stack_mm': {'foot': 13, 'base': 3.5, 'washer': .5,
                                     'screw': 20, 'protrusion_below_base': 3, 'adhesive_foot_height': 8},
          'loose_wire_path_intersections': wire_path_hits,
          'assembly_action': 'Move loose cable loops aside before sliding in the stopper; dress wires after seating.',
          'physical_test': 'NOT_EXECUTED'}
(E / 'm0_stop_fix_20261019.json').write_text(json.dumps(report, indent=2), encoding='utf-8')
print(json.dumps(report, indent=2))
