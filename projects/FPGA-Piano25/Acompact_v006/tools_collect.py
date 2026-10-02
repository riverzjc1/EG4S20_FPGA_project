"""Curate verified mechanical artifacts without touching the v005 PCB files."""
import json,hashlib,shutil,math
from pathlib import Path
workspace=Path('E:/AAA_deepseek_workspace/mission_2026_8_16/FPGA比赛')
repo=workspace/'projects/FPGA-Piano25/Acompact_v006'
root=Path('E:/FPGA_CAD/Piano25_Acompact_v006')
for name in ('evidence','cad-step','print_packet','previews','tools/migrations','tools/diagnostics'):
    (repo/name).mkdir(parents=True,exist_ok=True)
for file in (root/'print_packet').glob('*'):shutil.copy2(file,repo/'print_packet'/file.name)
for part in json.loads((root/'print_packet/print_manifest.json').read_text()):
    shutil.copy2(root/f"{part['part']}.step",repo/'cad-step'/f"{part['part']}.step")
for stem in ('piano25_functional_v006','piano25_pressed_v006'):
    shutil.copy2(root/f'{stem}.step',repo/'cad-step'/f'{stem}.step')
for name in ('motion_audit.json','motion_audit_before_black_setback.json','part_audit.json',
             'mesh_audit.json','base_dimension_revision.json','black_sweep_revision.json',
             'feet_static_audit.json','delivery_native_audit.json','assembly_components.json'):
    shutil.copy2(root/name,repo/'evidence'/name)
for name in ('summary.json','weight_results.json','machine_full.json','process_full.json','filament_PLA_full.json'):
    shutil.copy2(root/'slice_reference'/name,repo/'evidence'/('slice_'+name))
shutil.copy2(root/'piano25_printed_parts_preview.png',repo/'previews/piano25_printed_parts_preview.png')
names=['build_functional_v006.py','prepare_functional_print.py','audit_functional_v006.py',
       'slice_functional_reference.py','style_functional_native.py','preview_functional_native.py',
       'add_feet_v006.py','package_functional_refs.py','render_functional_mesh.py']
mapping={n:'tools' for n in names}
mapping.update({'fix_native_base_clearance.py':'tools/migrations','fix_black_sweep_v006.py':'tools/migrations',
                'package_functional_native.py':'tools/diagnostics'})
for name,folder in mapping.items():
    source=workspace/'projects/FPGA-Piano25/Acompact_v005/tools'/name
    dest=repo/folder/name
    assert source.resolve().is_relative_to(workspace.resolve()) and dest.resolve().is_relative_to(workspace.resolve())
    if source.exists():shutil.move(source,dest)
meta=json.loads((root/'assembly_components.json').read_text(encoding='utf-8'))
holes=[[4,4],[53,4],[4,92],[53,92]]
boards=[i['xyz'] for i in meta['inserted'] if i['stem']=='pcb']
key_records=[{'kind':k['kind'],'x_mm':k['x'],'part':k['stem'],'pivot_mm':[k['x'],122,21.5],
             'pressed_angle_deg':math.degrees(k['theta_rad']),'stop_tip_z_mm':k['stop_tip_z']} for k in meta['keys']]
gerber=workspace/'projects/FPGA-Piano25/Acompact_v005/pcb/piano25_v005_beautified_57x96_gerber.zip'
w=next(k for k in meta['keys'] if k['kind']=='white')['theta_rad']
b=next(k for k in meta['keys'] if k['kind']=='black')['theta_rad']
gap=(122-75.5*math.cos(b)-11.5*math.sin(b))-(122-77*math.cos(w)+3.5*math.sin(w))
contract={'status':'NOMINAL_MECHANICAL_PROTOTYPE; physical calibration pending',
 'electrical_revision':'v005 UNCHANGED','pcb_mm':[57,96,1.6],'pcb_count':5,
 'pcb_local_NPTH_mm':holes,'pcb_NPTH_diameter_mm':3.2,'base_mount_diameter_mm':4,
 'board_origins_mm':boards,'board_gap_mm':.15,'PCB_top_z_mm':5.6,
 'switch_centres_mm':[i['xyz'] for i in meta['inserted'] if i['stem']=='switch'],
 'white_pitch_mm':19,'white_keys':15,'black_keys':10,'keys':key_records,
 'axle_mm':{'diameter':3,'length':295,'axis_y':122,'axis_z':21.5},
 'rear_cassette_origins_mm':[[4.75+57*m,118,3] for m in range(5)],
 'black_front_y_mm':46.5,'white_shoulder_y_mm':45,'spring_seat_y_mm':136,
 'spring_nominal_mm':{'OD':4,'ID_min':3.4,'free_length_candidate':12,'installed_seat_distance':10},
 'spring_required_rest_force_N':[.7,.9],'key_tail_width_mm':5.5,'guide_slot_width_mm':5.9,
 'contact_rail_mm':{'width':3.6,'length':14,'height':2.2,'white_y_range':[40,54],'black_y_range':[70,84]},
 'body_bbox_with_feet_mm':[299.75,152,60],
 'independent_key_rotation_interval_shoulder_clearance_mm':gap,
 'native_delivery_parts':23,'native_delivery_assemblies':2,'native_delivery_components':231,
 'printed_types':12,'printed_pieces':48,'reference_print_mass_g':529.50,
 'gerber_path':str(gerber),'gerber_sha256':hashlib.sha256(gerber.read_bytes()).hexdigest(),
 'HX4S20C_J1':{'3V3':29,'GND':[30,12],'CLK':5,'LOAD_N':6,'DATA':7,'unused_5V':11}}
assert len(boards)==5 and len(contract['switch_centres_mm'])==25 and min(57,96)<100 and max(57,96)<100
(repo/'interface_contract.json').write_text(json.dumps(contract,ensure_ascii=False,indent=2),encoding='utf-8')
manifest=json.loads((repo/'print_packet/print_manifest.json').read_text())
first=[dict(p,quantity=1) for p in manifest if p['part'] in ('white_L0_R1','black_offset0','rear_cassette','base_left')]
(repo/'print_packet/first_trial_manifest.json').write_text(json.dumps(first,indent=2),encoding='utf-8')
print('CURATED',len(first),'first-trial types',flush=True)
