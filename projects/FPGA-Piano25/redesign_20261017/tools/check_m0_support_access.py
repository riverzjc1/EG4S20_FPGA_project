"""Check the actual M0 support paths and open removal directions."""
from pathlib import Path
from collections import defaultdict
from xml.etree import ElementTree as ET
import hashlib
import json
import math
import re
import sys
import zipfile
import numpy as np

R = Path(__file__).resolve().parents[1]
P = R.parent / 'delivery/Piano25_Complete_Module_20261019/Piano25_M0_v05_已修复悬空_复用琴键.3mf'
FULL = '--full-repair' in sys.argv
if FULL:
    P = R / 'print_packet/04_Full_Remaining_v06_X1C_PETG.3mf'
plate_index = 3 if FULL else 1
ns = {'m': 'http://schemas.microsoft.com/3dmanufacturing/core/2015/02'}
prod = '{http://schemas.microsoft.com/3dmanufacturing/production/2015/06}'
def md(node):
    return {m.get('key'): m.get('value') for m in node.findall('metadata')}
def transform(vertices, text):
    a = np.array([float(x) for x in text.split()]).reshape(4, 3)
    return vertices @ a[:3] + a[3]

with zipfile.ZipFile(P) as z:
    settings = json.loads(z.read('Metadata/project_settings.config'))
    meta = ET.fromstring(z.read('Metadata/model_settings.config'))
    model = ET.fromstring(z.read('3D/3dmodel.model'))
    objects = {o.get('id'): o for o in model.findall('m:resources/m:object', ns)}
    builds = {i.get('objectid'): i for i in model.findall('m:build/m:item', ns)}
    info = {o.get('id'): md(o) for o in meta.findall('object')}
    models = {}
    for inst in meta.findall('plate')[plate_index - 1].findall('model_instance'):
        ids = md(inst)
        ident, oid = int(ids['identify_id']), ids['object_id']
        comp = objects[oid].find('m:components/m:component', ns)
        sub = ET.fromstring(z.read(comp.get(prod + 'path').lstrip('/')))
        mesh = sub.find('.//m:mesh', ns)
        vertices = np.array([[float(v.get(k)) for k in ('x', 'y', 'z')]
                             for v in mesh.findall('m:vertices/m:vertex', ns)])
        triangles = np.array([[int(t.get(k)) for k in ('v1', 'v2', 'v3')]
                              for t in mesh.findall('m:triangles/m:triangle', ns)])
        vertices = transform(transform(vertices, comp.get('transform')), builds[oid].get('transform'))
        models[ident] = {'name': info[oid]['name'], 'vertices': vertices,
                         'triangles': vertices[triangles], 'settings': info[oid]}
    lines = z.read(f'Metadata/plate_{plate_index}.gcode').decode().splitlines()

# Multi-plate 3MF geometry is laid out on virtual beds; Gcode is local to one bed.
if FULL:
    spec = json.loads((R / 'print_packet/profiles/layout_full_v06.json').read_text())['plates'][plate_index - 1]
    origins = []
    for model, obj in zip(models.values(), spec['objects']):
        low = model['vertices'].min(0)
        origins.append([low[0] - obj['pos_x'][0], low[1] - obj['pos_y'][0], 0.])
    assert np.max(np.ptp(np.array(origins), axis=0)) < .001
    for model in models.values():
        model['vertices'] -= origins[0]
        model['triangles'] -= origins[0]

offset = np.array([*map(float, settings['extruder_offset'][0].split('x')), 0.])
points = defaultdict(list)
pos = {'X': 0., 'Y': 0., 'Z': 0.}
active, feature = None, ''
for line in lines:
    line = line.strip()
    match = re.match(r'; start printing object, unique label id: (\d+)', line)
    if match:
        active = int(match.group(1))
    if line.startswith('; stop printing object'):
        active = None
    if line.startswith('; FEATURE:'):
        feature = line.split(':', 1)[1].strip()
    if not line.startswith(('G0 ', 'G1 ', 'G2 ', 'G3 ')):
        continue
    vals = {k: float(v) for k, v in re.findall(r'([XYZEIJ])(-?\d*\.?\d+)', line.split(';')[0])}
    old = pos.copy()
    pos.update({k: vals[k] for k in ('X', 'Y', 'Z') if k in vals})
    if active not in models or not feature.startswith('Support') or vals.get('E', 0) <= 0:
        continue
    if not ('X' in vals or 'Y' in vals):
        continue
    a = np.array([old[k] for k in ('X', 'Y', 'Z')]) + offset
    b = np.array([pos[k] for k in ('X', 'Y', 'Z')]) + offset
    a[2] -= .1
    b[2] -= .1
    if line.startswith(('G2 ', 'G3 ')) and ('I' in vals or 'J' in vals):
        centre = a[:2] + [vals.get('I', 0), vals.get('J', 0)]
        radius = np.linalg.norm(a[:2] - centre)
        start, end = math.atan2(*(a[:2] - centre)[::-1]), math.atan2(*(b[:2] - centre)[::-1])
        angle = ((end - start) % (2 * math.pi) if line.startswith('G3 ')
                 else -((start - end) % (2 * math.pi)))
        count = max(2, math.ceil(abs(angle) / .1))
        points[active].extend(np.array([*(centre + radius * np.array([math.cos(start + angle * i / count),
                                                                       math.sin(start + angle * i / count)])), b[2]])
                              for i in range(count + 1))
    else:
        points[active].extend((a, (a + b) / 2, b))

def blocked_rays(triangles, samples, axis, sign):
    other = [i for i in range(3) if i != axis]
    t = triangles[:, :, other]
    den = ((t[:, 1, 1] - t[:, 2, 1]) * (t[:, 0, 0] - t[:, 2, 0])
           + (t[:, 2, 0] - t[:, 1, 0]) * (t[:, 0, 1] - t[:, 2, 1]))
    valid = abs(den) > 1e-9
    t, den, coordinates = t[valid], den[valid], triangles[valid, :, axis]
    blocked = 0
    for begin in range(0, len(samples), 128):
        s = samples[begin:begin + 128]
        p = s[:, other]
        a = ((t[:, 1, 1] - t[:, 2, 1])[None, :] * (p[:, 0, None] - t[None, :, 2, 0])
             + (t[:, 2, 0] - t[:, 1, 0])[None, :] * (p[:, 1, None] - t[None, :, 2, 1])) / den
        b = ((t[:, 2, 1] - t[:, 0, 1])[None, :] * (p[:, 0, None] - t[None, :, 2, 0])
             + (t[:, 0, 0] - t[:, 2, 0])[None, :] * (p[:, 1, None] - t[None, :, 2, 1])) / den
        c = 1 - a - b
        distance = sign * (a * coordinates[:, 0] + b * coordinates[:, 1] + c * coordinates[:, 2] - s[:, axis, None])
        hits = (a >= -1e-7) & (b >= -1e-7) & (c >= -1e-7) & (distance > .02) & (distance < 80)
        blocked += int(np.any(hits, axis=1).sum())
    return blocked

report = {'project_sha256': hashlib.sha256(P.read_bytes()).hexdigest(), 'objects': [],
          'physical_removal_test': 'NOT_EXECUTED',
          'scope': 'Actual support centerline samples plus radius offsets; geometric exit check, not an adhesion-force guarantee.'}
for ident, model in models.items():
    if ident not in points:
        continue
    p = np.unique(np.round(points[ident], 3), axis=0)
    bound = model['vertices'].min(0)
    channels = 0
    if 'guided_rear_stop' in model['name']:
        for left, right in [(6.1, 12.9), (15.6, 22.4), (25.1, 31.9), (34.6, 41.4), (44.1, 50.9)]:
            inside = ((p[:, 0] > bound[0] + left + 1.45) & (p[:, 0] < bound[0] + right + .95)
                      & (p[:, 1] > bound[1] + 25.45) & (p[:, 1] < bound[1] + 29.75)
                      & (p[:, 2] > 2.5) & (p[:, 2] < 10.5))
            channels += int(inside.sum())
        assert channels == 0
    exits = []
    checks = [(p, 0, 1, '+X'), (p, 0, -1, '-X'), (p, 1, -1, '-Y')]
    if FULL and 'guided_rear_stop' in model['name']:
        left, right = p[:, 0] < bound[0] + 6, p[:, 0] > bound[0] + 51.4
        checks = [(p[left], 0, -1, 'left pad: -X'), (p[right], 0, 1, 'right pad: +X'),
                  (p[~(left | right)], 1, -1, 'outer foot: -Y')]
    for branch, axis, sign, label in checks:
        assert len(branch) > 0
        transverse = 1 - axis
        offsets = np.zeros((5, 3))
        offsets[1, transverse], offsets[2, transverse] = .25, -.25
        offsets[3, 2], offsets[4, 2] = .07, -.07
        samples = np.concatenate([branch + delta for delta in offsets])
        blocked = blocked_rays(model['triangles'], samples, axis, sign)
        exits.append({'direction_print_coordinates': label, 'blocked_samples': blocked,
                      'total_samples': len(samples)})
    if FULL and 'guided_rear_stop' in model['name']:
        assert all(e['blocked_samples'] == 0 for e in exits), (model['name'], exits)
    else:
        assert any(e['blocked_samples'] == 0 for e in exits), (model['name'], exits)
    report['objects'].append({'object': model['name'], 'support_type': model['settings']['support_type'],
                              'support_samples': len(p), 'support_in_key_tail_channels': channels,
                              'bounds_mm': [p.min(0).tolist(), p.max(0).tolist()], 'exits': exits})
(R / ('evidence/full_v06_support_access.json' if FULL else 'evidence/m0_support_access_20261019.json')).write_text(json.dumps(report, indent=2), encoding='utf-8')
print(json.dumps(report, indent=2))
