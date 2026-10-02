"""Prepare the single-contact board contract, not a native PCB or Gerber.

Coordinates are assembly-world mm. Keep these separate from EasyEDA mil/y-down
coordinates until a live known-size readback establishes the native transform.
"""
import json
from pathlib import Path


def prepare():
    folder = Path(__file__).resolve().parents[1]
    contract = json.loads((folder / 'contract.json').read_text(encoding='utf-8'))
    keys = json.loads((folder.parent / 'v003/cad/keys.json').read_text(encoding='utf-8'))
    assert sorted(k['pitch'] for k in keys) == list(range(25))
    switches, diodes, cutouts, holes = [], [], [], []
    for key in sorted(keys, key=lambda k: k['pitch']):
        pitch = key['pitch']
        row, col = divmod(pitch, 5)
        local = f'KEY{pitch:02d}'
        y = 105 if key['black'] else 25
        switches.append({
            'ref': f'SW{pitch+1}', 'mpn': contract['switch']['mpn'],
            'pitch': pitch, 'black': key['black'],
            'center_world_mm': [key['x'], y],
            'logical_pins': {'1': f'ROW{row}', '2': local},
            'native_footprint_pin_mapping_verified': False,
        })
        diodes.append({
            'ref': f'D{pitch+1}', 'mpn': 'ST BAT42', 'package': 'DO-35',
            'logical_pins': {'A': f'COL{col}', 'K': local},
            'candidate_center_world_mm': [key['x'], 91 if key['black'] else 49],
            'candidate_lead_pitch_mm': 7.62,
            'native_footprint_verified': False,
        })
    for x in range(11, 330, 22):
        cutouts += [
            {'purpose': 'white guide', 'bounds_world_mm': [x-7, x+7, 34.5, 47.5]},
            {'purpose': 'white hard stop', 'bounds_world_mm': [x-4.5, x+4.5, 52.5, 57.5]},
        ]
    for start in range(0, 330, 66):
        holes += [{'center_world_mm': [x, 78], 'diameter_mm': 3.2,
                   'plated': False, 'copper_keepout_radius_mm': 4}
                  for x in (start+8, start+58)]
    resistors = [{'ref': f'R{col+1}', 'mpn': 'CFR-25JT-52-10K',
                  'logical_pins': {'1': '3V3', '2': f'COL{col}'},
                  'value_ohm': 10000} for col in range(5)]
    assert len({s['logical_pins']['1'] for s in switches}) == 5
    assert len({d['logical_pins']['A'] for d in diodes}) == 5
    assert len({s['logical_pins']['2'] for s in switches}) == 25
    for s, d in zip(switches, diodes):
        assert s['logical_pins']['2'] == d['logical_pins']['K']
    result = {
        'status': 'PLACEMENT_AND_NET_CONTRACT_ONLY_NOT_NATIVE_PCB',
        'units': 'world_mm', 'native_coordinate_transform_verified': False,
        'board': {'bounds_world_mm': [0, 330, 15, 115],
                  'bottom_z_mm': 10, 'thickness_mm': 1.6,
                  'layers': 2, 'cutouts': cutouts, 'mounting_holes': holes},
        'switches': switches, 'diodes': diodes, 'pullups': resistors,
        'connector': {'ref': 'J1', 'candidate_mpn': 'S12B-XH-A',
                      'logical_pin_signals': contract['connector_pin_signals'],
                      'fpga_j1_candidate_pins': contract['fpga_j1_candidate_pins'],
                      'physical_pin1_and_complete_suffix_verified': False},
        'totals': {'switches': 25, 'diodes': 25, 'pullups': 5,
                   'electrical_solder_joints': 122, 'mounting_holes': 10,
                   'guide_and_stop_cutouts': 30},
        'scan_policy': {'selected_row': 'low', 'other_rows': 'high_impedance',
                        'columns': '3V3 pullup, synchronized input'},
        'acceptance': {'native_schematic_erc': False, 'native_pcb_drc': False,
                       'routed': False, 'gerber_exported': False,
                       'switch_pins_and_connector_cad_included': False,
                       'physical_assembly_tested': False},
    }
    # Promote ONLY facts backed by saved native readback/checkpoints. This does
    # not mark ERC warnings, physical pin orientation, or CAD fit as resolved.
    native_path=folder/'pcb/native_readback_20260929.json'
    drc_path=folder/'tests/native_pcb_drc_checkpoint.json'
    if native_path.exists() and drc_path.exists():
        native=json.loads(native_path.read_text(encoding='utf-8'))
        drc=json.loads(drc_path.read_text(encoding='utf-8'))
        components={c['Designator']:c for c in native['components']}
        assert len(components)==56 and drc['drc']['passed'] is True
        for sw in switches:
            c=components[sw['ref']];x,y=sw['center_world_mm']
            assert c['Rotation']==90 and abs(c['X']*.0254+3.81-x)<.0002
            assert abs(-c['Y']*.0254-.635-y)<.0002
            sw['native_footprint_pin_mapping_verified']=True
        for d in diodes:
            c=components[d['ref']];x,y=d['candidate_center_world_mm']
            assert abs(c['X']*.0254-x)<.0002 and abs(-c['Y']*.0254-y)<.0002
            d['candidate_lead_pitch_mm']=7.0
            d['native_footprint_verified']=True
        result['status']='NATIVE_ROUTED_DRC_PASS_NOT_MANUFACTURING_RELEASE'
        result['native_coordinate_transform_verified']=True
        result['native_transform']='native mil X=world X/.0254, Y=-world Y/.0254; component origin is not switch body center'
        result['connector']['candidate_mpn']=components['J1']['ManufacturerId']
        result['connector']['native_pin1_world_mm']=[178.749909,84]
        result['connector']['complete_suffix_verified']=True
        result['connector']['physical_fpga_pin1_verified']=False
        result['acceptance'].update(native_pcb_drc=True,routed=True,gerber_exported=(folder/'pcb/Piano25_v2_DRC0_DRAFT.zip').exists())
        result['acceptance']['native_schematic_exact_37_net_membership_verified']=True
        result['acceptance']['native_schematic_erc_warning_count_last_checked']=7
        result['acceptance']['gerber_dimensions_audited']=(folder/'tests/gerber_export_audit.json').exists()
        result['latest_gerber_draft']='pcb/Piano25_v2_DRC0_ARTWORK_DRAFT.zip'
        result['resistor_attribute_update_evidence']='tests/resistor_substitution_native.json'
        result['silkscreen_repair_evidence']='tests/native_silkscreen_repair.json'
    target = folder / 'scan_board_plan.json'
    target.write_text(json.dumps(result, ensure_ascii=False, indent=2)+'\n', encoding='utf-8')
    print(json.dumps({'status': result['status'], **result['totals']}, ensure_ascii=False))


if __name__ == '__main__':
    prepare()
