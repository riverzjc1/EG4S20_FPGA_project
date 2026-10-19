"""Check actual layer extrusion footprints for unsupported new components."""
from pathlib import Path
from collections import defaultdict
from xml.etree import ElementTree as ET
import json
import hashlib
import math
import re
import sys
import zipfile
from shapely.geometry import MultiLineString
from shapely.ops import unary_union

R = Path(__file__).resolve().parents[1]

def inspect(path, plate_index=1):
    with zipfile.ZipFile(path) as z:
        meta = ET.fromstring(z.read('Metadata/model_settings.config'))
        objects = {o.get('id'): next(m.get('value') for m in o.findall('metadata')
                                    if m.get('key') == 'name') for o in meta.findall('object')}
        names = {}
        for inst in meta.findall('plate')[plate_index - 1].findall('model_instance'):
            values = {m.get('key'): m.get('value') for m in inst.findall('metadata')}
            names[int(values['identify_id'])] = objects[values['object_id']]
        lines = z.read(f'Metadata/plate_{plate_index}.gcode').decode('utf-8').splitlines()
    groups = defaultdict(lambda: defaultdict(list))
    pos = {'X': 0., 'Y': 0., 'Z': 0.}
    active, feature, width = None, '', .42
    for line in lines:
        line = line.strip()
        match = re.match(r'; start printing object, unique label id: (\d+)', line)
        if match:
            active = int(match.group(1))
        if line.startswith('; stop printing object'):
            active = None
        if line.startswith('; FEATURE:'):
            feature = line.split(':', 1)[1].strip()
        if line.startswith('; LINE_WIDTH:'):
            width = float(line.split(':', 1)[1])
        if not line.startswith(('G0 ', 'G1 ', 'G2 ', 'G3 ')):
            continue
        values = {k: float(v) for k, v in re.findall(r'([XYZEIJ])(-?\d*\.?\d+)', line.split(';')[0])}
        old = pos.copy()
        pos.update({k: values[k] for k in ('X', 'Y', 'Z') if k in values})
        if active not in names or values.get('E', 0) <= 0 or not ('X' in values or 'Y' in values):
            continue
        if feature in ('Custom', 'Brim', 'Skirt'):
            continue
        points = [(old['X'], old['Y']), (pos['X'], pos['Y'])]
        if line.startswith(('G2 ', 'G3 ')) and ('I' in values or 'J' in values):
            cx, cy = old['X'] + values.get('I', 0), old['Y'] + values.get('J', 0)
            radius = math.hypot(old['X'] - cx, old['Y'] - cy)
            start, end = math.atan2(old['Y'] - cy, old['X'] - cx), math.atan2(pos['Y'] - cy, pos['X'] - cx)
            angle = ((end - start) % (2 * math.pi) if line.startswith('G3 ')
                     else -((start - end) % (2 * math.pi)))
            count = max(1, math.ceil(abs(angle) / .1))
            points = [(cx + radius * math.cos(start + angle * i / count),
                       cy + radius * math.sin(start + angle * i / count)) for i in range(count + 1)]
        key = (active, round(pos['Z'], 3), 'support' if feature.startswith('Support') else 'model')
        groups[key][round(width, 3)].extend(zip(points, points[1:]))

    footprints = {}
    for key, widths in groups.items():
        footprints[key] = unary_union([MultiLineString(segments).buffer(w / 2 + .03, quad_segs=2)
                                      for w, segments in widths.items() if segments])
    findings, summary = [], []
    for ident, name in names.items():
        heights = sorted({z for obj, z, kind in footprints if obj == ident and kind == 'model'})
        support_layers = sorted({z for obj, z, kind in footprints if obj == ident and kind == 'support'})
        for height in heights:
            if height <= .21:
                continue
            footprint = footprints[ident, height, 'model']
            previous = [shape for (obj, z, _), shape in footprints.items()
                        if obj == ident and height - .61 <= z < height - .01]
            below = unary_union(previous).buffer(.15) if previous else None
            components = list(footprint.geoms) if footprint.geom_type == 'MultiPolygon' else [footprint]
            for part in components:
                if part.area > .2 and (below is None or not part.intersects(below)):
                    findings.append({'object': name, 'height_mm': height, 'area_mm2': round(part.area, 3),
                                     'bounds_xy': list(part.bounds)})
        summary.append({'object': name, 'model_layers': len(heights),
                        'support_layers': len(support_layers)})
    return {'source': str(path), 'plate': plate_index, 'source_sha256': hashlib.sha256(Path(path).read_bytes()).hexdigest(),
            'objects': summary, 'unsupported_new_components': findings,
            'method': 'Extruded line footprints including arcs; prior 0.6mm of model/support, 0.15mm XY tolerance. Bridges attached to existing material are retained.',
            'limitation': 'Digital layer continuity check; does not prove physical bridge quality or support removal.'}

if '--full-repair' in sys.argv:
    reports = []
    for index in range(1, 7):
        print('AUDIT_PLATE', index, flush=True)
        report = inspect(R / 'print_packet/04_Full_Remaining_v06_X1C_PETG.3mf', index)
        reports.append(report)
        assert not report['unsupported_new_components'], report['unsupported_new_components']
    (R / 'evidence/full_v06_layer_audit.json').write_text(json.dumps(reports, indent=2), encoding='utf-8')
    print('FULL_LAYER_AUDIT_PASS', flush=True)
else:
    current_only = '--current-only' in sys.argv
    old = None if current_only else inspect(R / 'print_packet/01_Trial_Module_X1C_PETG.3mf')
    new = inspect(R / 'print_packet/03_Complete_5Key_Module_X1C_PETG.3mf')
    report = json.loads((R / 'evidence/m0_layer_audit_20261019.json').read_text()) if current_only else {'old': old}
    report['fixed'] = new
    (R / 'evidence/m0_layer_audit_20261019.json').write_text(json.dumps(report, indent=2), encoding='utf-8')
    print(json.dumps(report, indent=2))
    if old is not None:
        assert any('guided_rear_stop' in f['object'] for f in old['unsupported_new_components'])
    assert not new['unsupported_new_components'], new['unsupported_new_components']
