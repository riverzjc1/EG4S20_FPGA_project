"""Screen manufacturer hole coordinates against the current frame rails.

Not a native footprint/DRC or a tolerance/physical acceptance. Coordinates use
assembly-world X right, Y toward the pivot. Local +Y points toward the switch's
LED opening; the manufacturer's bottom view is flipped in Y, not copied as top.
"""
import json
import math
from pathlib import Path


def audit():
    folder = Path(__file__).resolve().parents[1]
    plan = json.loads((folder / 'scan_board_plan.json').read_text(encoding='utf-8'))
    # Actual dimensioned drawing: 3.80, not the rounded 1.27-grid 3.81.
    pins = [(-3.80, -2.54), (2.54, -5.08)]
    rail_bands = [(16, 20), (31.6, 34), (96, 100), (111.6, 114)]
    solder_radius = 1.25  # Assumed D2.5 envelope; assembler must bound actual fillet.
    orientations = []
    for degrees in (0, 90, 180, 270):
        q = math.radians(degrees)
        rotated = [[round(x*math.cos(q)-y*math.sin(q), 4),
                    round(x*math.sin(q)+y*math.cos(q), 4)] for x, y in pins]
        minimum = float('inf')
        conflicts = []
        for switch in plan['switches']:
            sx, sy = switch['center_world_mm']
            for index, (px, py) in enumerate(rotated, 1):
                y = sy + py
                clearance = min(max(a-y, y-b) for a, b in rail_bands)-solder_radius
                minimum = min(minimum, clearance)
                if clearance <= 0:
                    conflicts.append({'ref': switch['ref'], 'logical_pin': index,
                                      'center_world_mm': [round(sx+px, 4), round(y, 4)],
                                      'signed_clearance_mm': round(clearance, 4)})
        orientations.append({'rotation_ccw_world_deg': degrees,
                             'electrical_pin_offsets_world_mm': rotated,
                             'minimum_assumed_solder_to_rail_clearance_mm': round(minimum, 4),
                             'nominal_conflicts': conflicts})
    selected = next(x for x in orientations if x['rotation_ccw_world_deg'] == 270)
    assert len(orientations[0]['nominal_conflicts']) == 25
    assert not selected['nominal_conflicts']
    assert selected['minimum_assumed_solder_to_rail_clearance_mm'] > 1
    result = {
        'status': 'DRAWING_AND_NOMINAL_RAIL_SCREEN_ONLY_NOT_NATIVE_FOOTPRINT',
        'manufacturer': 'HanElectricity', 'mpn': 'CPG151101D70',
        'reference_images': ['HAN_actual_drawing.png', 'HAN_footprint.png'],
        'coordinate_convention': 'world +X right, +Y toward pivot; local +Y toward LED opening',
        'top_view_electrical_pin_offsets_mm': pins,
        'logical_pin_numbers_assigned_by_design_not_vendor_markings': True,
        'electrical_pin_function': 'nonpolar normally-open contact pair',
        'electrical_drill_candidate_mm': 1.50,
        'electrical_pad_candidate_diameter_mm': 2.50,
        'central_npth_diameter_nominal_mm': 3.90,
        'central_npth_manufacturer_range_mm': [3.90, 4.00],
        'auxiliary_peg_centers_local_mm': [[-5.08, 0], [5.08, 0]],
        'auxiliary_peg_hole_diameter_candidate_mm': 1.80,
        'auxiliary_hole_tolerance_and_actual_supplied_peg_variant_verified': False,
        'rail_bands_world_y_mm': rail_bands,
        'solder_envelope_assumed_diameter_mm': 2*solder_radius,
        'selected_rotation_ccw_world_deg': 270,
        'orientations': orientations,
        'native_cad_actuator_rotation_updated': False,
        'native_pcb_footprint_pin_mapping_verified': False,
        'remaining_checks': ['native bottom-side terminal/fillet model and frame interference',
                             'rotated actuator against key shoe through motion',
                             'actual peg batch, drill tolerance and manufacturer footprint readback',
                             'routing copper/slot clearance and physical soldering test'],
    }
    target = folder/'tests/switch_footprint_screen.json'
    target.write_text(json.dumps(result, ensure_ascii=False, indent=2)+'\n', encoding='utf-8')
    print(json.dumps({'status': result['status'], 'selected': selected,
                      'default_orientation_conflicts': len(orientations[0]['nominal_conflicts'])}, indent=2))


if __name__ == '__main__':
    audit()
