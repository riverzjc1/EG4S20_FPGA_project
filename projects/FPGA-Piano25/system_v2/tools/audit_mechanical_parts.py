"""Mesh/origin screening plus nominal kinematics; no full assembly acceptance."""
import ast
import collections
import json
import math
import struct
from pathlib import Path


def audit():
    folder = Path(__file__).resolve().parents[1]
    cad = Path('E:/FPGA_CAD/Piano25_system_v2')
    # Reuse the established binary STL checker without running v003's old
    # spring/long-travel assertions, which do not apply to the new mechanism.
    previous = folder.parent / 'v003/tools/verify_full25.py'
    tree = ast.parse(previous.read_text(encoding='utf-8'))
    node = next(n for n in tree.body if isinstance(n, ast.FunctionDef) and n.name == 'mesh_info')
    namespace = {'collections': collections, 'struct': struct}
    exec(compile(ast.Module(body=[node], type_ignores=[]), str(previous), 'exec'), namespace)
    mesh_info = namespace['mesh_info']
    parts = []
    for origin_path in sorted(cad.glob('*-origin.json')):
        name = origin_path.name.removesuffix('-origin.json')
        origin = json.loads(origin_path.read_text(encoding='utf-8'))
        mesh = mesh_info(cad / f'{name}.stl')
        assert origin['origin_pass'], name
        for key in ('min_mm', 'max_mm'):
            assert all(abs(a-b) < .025 for a, b in zip(mesh[key], origin['native'][key])), name
        parts.append(mesh)
    assert len(parts) == 12, 'Expected five keys, three frames, PCB, two switch proxies, bolt'
    by_name = {p['part']: p for p in parts}
    counts = {'white_L_v2': 4, 'white_R_v2': 4, 'white_LR_v2': 6,
              'white_end_v2': 1, 'black_v2': 10,
              'frame_first_v2': 1, 'frame_common_v2': 3, 'frame_last_v2': 1}
    key_results = []
    for name in ('white_L_v2', 'white_R_v2', 'white_LR_v2', 'white_end_v2', 'black_v2'):
        black = name == 'black_v2'
        y = 105 if black else 25
        lever = 160-(y-2.5)
        lo, hi = 0, .1
        for _ in range(70):
            q = (lo+hi)/2
            c = .2 + lever*math.sin(q)-12.6*(1-math.cos(q))
            if c < 2.7:
                lo = q
            else:
                hi = q
        qmax = (lo+hi)/2
        contact_overlap = float('inf')
        return_required = 0
        mesh = by_name[name]
        solid_mass_kg = mesh['volume_mm3']*1.24/1e6
        yc, zc = mesh['centroid_mm'][1:]
        for sample in range(501):
            q = qmax*sample/500
            c = .2 + lever*math.sin(q)-12.6*(1-math.cos(q))
            assert .2-1e-8 <= c <= 2.7+1e-8
            # Flat underside excludes both 0.5 mm relieved shoe edges.
            front = 160+(y-2.5-160)*math.cos(q)+12.6*math.sin(q)
            back = 160+(y+2.5-160)*math.cos(q)+12.6*math.sin(q)
            overlap = min(back, y+2.75)-max(front, y-2.75)
            assert overlap > 0, (name, 'shoe loses nominal top-surface overlap')
            contact_overlap = min(contact_overlap, overlap)
            weight_moment = solid_mass_kg*9.80665*((160-yc)*math.cos(q)+zc*math.sin(q))
            force_n = max(0, weight_moment)/(lever*math.cos(q)-12.6*math.sin(q))
            return_required = max(return_required, force_n/9.80665*1000)
        key_results.append({'part': name, 'nominal_max_angle_deg': math.degrees(qmax),
                            'nominal_shoe_actuator_y_overlap_min_mm': contact_overlap,
                            'assumed_full_solid_PLA_mass_g': solid_mass_kg*1000,
                            'required_switch_return_force_gf_gravity_only': return_required,
                            'friction_and_vendor_minimum_return_force_proven': False})
    report = {'status': 'PART_MESH_AND_NOMINAL_KINEMATICS_ONLY',
              'closed_connected_meshes': len(parts), 'native_origin_checks': len(parts),
              'nominal_samples_per_key_type': 501,
              'changed_print_counts': counts,
              'changed_print_full_solid_volume_cm3': sum(by_name[n]['volume_mm3']*c for n,c in counts.items())/1000,
              'key_results': key_results, 'parts': parts,
              'not_validated': ['assembly interference', 'actual tolerances', 'return friction',
                                'actual print mass', 'switch terminal geometry', 'connector/diode/harness',
                                'native PCB ERC/DRC', 'physical assembly']}
    target = folder/'tests/mechanical_parts_audit.json'
    target.write_text(json.dumps(report, indent=2)+'\n', encoding='utf-8')
    print(json.dumps({k: report[k] for k in ('status','closed_connected_meshes', 'native_origin_checks',
                                            'nominal_samples_per_key_type','key_results')}, indent=2))


if __name__ == '__main__':
    audit()
