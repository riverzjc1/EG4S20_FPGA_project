"""Cross-file evidence checks; does NOT certify physical or production acceptance."""
import hashlib,json,re,zipfile
from decimal import Decimal
from pathlib import Path
root=Path(__file__).resolve().parent
def read(rel): return json.loads((root/rel).read_text(encoding='utf-8'))
c=read('contract_candidate.json'); cad=read('cad-final/native_audit.json')
motion=read('cad-final/motion_reopen_audit.json'); cam=read('pcb/gerber_release_audit.json')
repro=read('tests/native_reproduction_audit.json'); assert repro['source_geometry_matches'] and repro['component_count']==200
drc=read('pcb/native_drc.json'); erc=read('pcb/native_erc.json')
backup=read('tests/native_project_backup_audit.json'); costs=read('cost_estimate.json')
printing=read('cad-final/print_packet/print_manifest.json'); slicing=read('tests/slice_reference/summary.json')
assert all(0<v<=100 for v in c['board_candidate']['size_mm'])
assert c['board_candidate']['quantity_installed']==5
assert sorted(sum(c['matrix']['chromatic_offsets_by_row'],[]))==list(range(25))
assert cad['component_count']==200 and len(cad['parts'])==19
assert cad['assembly_bbox_mm']['size']==c['mechanical_candidate']['nominal_outer_dimensions_mm']
assert cad['nominal_interference_passed'] and all(p['interference_count']==0 for p in cad['poses'].values())
for name,p in cad['parts'].items():
    assert p['valid'] and p['closed_solid'] and p['solid_count']==1 and p['step_reopen_passed'] and p['mesh_closed'],name
    for ext in ('FCStd','step','stl'): assert (root/'cad-final'/f'{name}.{ext}').is_file()
assert motion['passed'] and motion['assembly_step_reopened'] and motion['assembly_fcstd_reopened']
assert len(motion['finite_samples'])==9 and all(not x['interferences'] for x in motion['finite_samples'])
for kind,t in cad['travel'].items(): assert t['pretravel_max_mm']<t['compression_at_stem_edge_mm']<t['total_travel_min_mm'],kind
assert sum(p['quantity'] for p in printing)==60==slicing['printed_pieces']
assert all(p['exit_code']==0 and not p['slice_warnings'] for p in slicing['parts'])
assert drc['passed'] and drc['error_count']==0 and drc['warning_count']==0
assert erc['total_nets']==18 and not erc['floating_pins'] and not erc['wires_without_netlist'] and erc['native_erc']['error_count']==0
assert all(cam['geometryChecks'].values())
for f in cam['files']:
    data=(root/'pcb/gerbers_release_candidate'/f['name']).read_bytes()
    assert len(data)==f['bytes'] and hashlib.sha256(data).hexdigest()==f['sha256'],f['name']
native=root/backup['package']; assert hashlib.sha256(native.read_bytes()).hexdigest()==backup['sha256']
with zipfile.ZipFile(native) as z: assert z.testzip() is None
assert backup['live_geometry_snapshot_match'] and backup['pcb_components']==21
assert backup['bom_instance_overrides_verified']=={'diodes':'BAT43 C2969830','resistors':'47k C173021'}
log=(root/'tests/scan_sim.log').read_text(encoding='utf-8')
assert 'PIANO25_SCAN_PASS checks=85' in log and '# Errors: 0, Warnings: 0' in log
adc=(root/'src/constraints/piano25_gpio_fragment.adc').read_text()
ports=re.findall(r'set_pin_assignment \{ ([^}]+) \}',adc)
assert set(ports)=={f'{name}[{i}]' for name in ('row','col') for i in range(5)}
assert adc.count('PULLTYPE = NONE')==10
total=sum(Decimal(str(i['planned_cny'])) for i in costs['items'])
assert total==Decimal(str(costs['conditional_total_cny']))
assert not costs['budget_verified'] and not costs['quote_obtained'] and not costs['purchases_made']
report={'status':'DIGITAL_EVIDENCE_CONSISTENCY_PASS_NOT_PRODUCTION_RELEASE',
 'pcb_mm':c['board_candidate']['size_mm'],'boards':5,'cad_components':200,'printed_pieces':60,
 'cad_bbox_mm':cad['assembly_bbox_mm']['size'],'nominal_pose_checks':5,'intermediate_samples':9,
 'pcb_drc_errors':0,'pcb_drc_warnings':0,'erc_errors':0,'erc_warnings_unresolved':erc['native_erc']['warning_count'],
 'rtl_checks':85,'reference_print_mass_g':slicing['total_g'],'conditional_cost_cny':float(total),
 'budget_verified':False,'physical_tested':False,'production_release':False,'native_project_restore_tested':False,
 'limitations':['No continuous/asynchronous motion or tolerances/forces validation','Unconfirmed stock/landed quotes',
 'Generic connector/hardware proxies','Diode short-lead solder qualification open','Full-temperature voltage/RC and board bring-up open',
 'TD synthesis, bitstream and MIDI/audio/main-game integration not performed']}
(root/'tests/digital_acceptance_audit.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n',encoding='utf-8')
print(json.dumps(report,ensure_ascii=False,indent=2))
