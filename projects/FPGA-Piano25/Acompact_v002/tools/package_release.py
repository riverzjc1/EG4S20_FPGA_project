"""Package only verified final outputs; preserve all earlier project versions."""
from pathlib import Path
import json,hashlib,shutil,csv,math
S=Path('E:/FPGA_CAD/Piano25_Acompact_v002'); C=S/'cad'
R=Path('E:/AAA_deepseek_workspace/mission_2026_8_16/FPGA比赛/projects/FPGA-Piano25/Acompact_v002')
assert 'PASS_INDEPENDENT_MECHANISM_AUDIT 276' in (S/'audit_frozen.log').read_text(errors='replace')
a=json.loads((C/'mechanism_audit.json').read_text());mesh=json.loads((C/'mesh_audit.json').read_text());ret=json.loads((C/'retention_audit.json').read_text());sl=json.loads((C/'slice_reference/summary.json').read_text())
assert a['components']==276 and not a['static_hits'] and not a['motion_hits'] and a['native_step_volume_difference_mm3']<.02
assert mesh['status']==ret['status']=='PASS' and sl['printed_pieces']==31
assert all(p['result_parameters_confirmed'] and not p['slice_warnings'] for p in sl['parts'])
for folder in ['cad','cad/print_packet','previews','tools','references','tests','manufacturing_reference']:(R/folder).mkdir(parents=True,exist_ok=True)
parts=json.loads((C/'components.json').read_text())
for f in [p['file'] for p in parts]+['Piano25_A_mechanism_v002.FCStd','Piano25_A_mechanism_v002.step','components.json','geometry.json','key_mechanism.json','pcb_mechanical_drills.json','material_estimate.json']:
 shutil.copy2(C/f,R/'cad'/f)
for f in (C/'print_packet').iterdir():
 if f.suffix in ['.stl','.step','.json']:shutil.copy2(f,R/'cad/print_packet'/f.name)
for f in (C/'previews').glob('*.png'):shutil.copy2(f,R/'previews'/f.name)
for f in ['build_mechanism.py','audit_mechanism.py','audit_retention.py','check_meshes.py','prepare_print.py','render_mechanism.py','slice_reference.py','package_release.py']:shutil.copy2(S/f,R/'tools'/f)
for f in ['CPG151101D01.pdf','CPG151101D01.txt','page8.png']:shutil.copy2(S/'references'/f,R/'references'/f)
for f in ['mechanism_audit.json','static_audit.json','mesh_audit.json','retention_audit.json']:shutil.copy2(C/f,R/'tests'/f)
for f in ['summary.json','weight_results.json','machine_full.json','process_full.json','filament_PLA_full.json']:shutil.copy2(C/'slice_reference'/f,R/'tests'/('slice_'+f))
for f in ['audit_frozen.log','retention.log','slice_final.log']:shutil.copy2(S/f,R/'tests'/f)
nativehash=hashlib.sha256((C/'Piano25_A_mechanism_v002.FCStd').read_bytes()).hexdigest()
stephash=hashlib.sha256((C/'Piano25_A_mechanism_v002.step').read_bytes()).hexdigest()
summary=dict(status='PASS_DIGITAL_MECHANICAL_PROTOTYPE_NOT_MANUFACTURING_RELEASE',native_sha256=nativehash,step_sha256=stephash,units='mm',component_solids=276,printed_pieces=31,print_types=11,static_penetrations=0,sampled_key_fixed_checks=a['motion_bbox_pairs'],neighbour_key_states=a['neighbour_key_states'],motion_penetrations=0,verified_down_stops=25,verified_up_stops=25,verified_vertical_retentions=25,verified_lateral_retentions=25,mesh_closed_manifold_parts=len(mesh['parts']),native_step_volume_difference_mm3=a['native_step_volume_difference_mm3'],body_dimensions_mm=[303,96,41.8],pcb_dimensions_mm=[94.5,65,1.6],sliced_reference_g=sl['total_g'],slice_warnings=0,physical_printing_testing=False,pcb_erc_drc=False,final_supplier_quote=False)
(R/'tests/verification_summary.json').write_text(json.dumps(summary,indent=2))
(R/'references/sources.json').write_text(json.dumps(dict(switch=dict(mpn='CPG151101D01',supplier='HanElectricity',lcsc='C49234238',url='https://jlcpcb.com/partdetail/HanElectricity-CPG151101D01/C49234238',datasheet='CPG151101D01.pdf',relevant_pages=[3,8],pretravel_mm=[1.4,2.6],full_travel_mm=[3.6,4.4]),price=dict(url='https://lcsc.com/products/Mechanical-Keyboard-Shaft_11148.html',search_cached_unit_usd=.1008,quantity_tier=5,not_live_quote=True),checked_date='2026-09-29'),indent=2))
# DXF drawings use mm, are mechanical references, and intentionally carry no copper.
def dxf(polys,circles,path):
 t=['0','SECTION','2','HEADER','9','$ACADVER','1','AC1015','9','$INSUNITS','70','4','0','ENDSEC','0','SECTION','2','ENTITIES']
 for layer,xy in polys:
  t+=['0','LWPOLYLINE','8',layer,'90',str(len(xy)),'70','1']
  for x,y in xy:t+=['10',str(x),'20',str(y)]
 for x,y,r in circles:t+=['0','CIRCLE','8','DRILL_REFERENCE','10',str(x),'20',str(y),'30','0','40',str(r)]
 t+=['0','ENDSEC','0','EOF'];path.write_text('\n'.join(t)+'\n',encoding='ascii')
baseholes=[(8+95*m+dx,y,1.7) for m in range(3) for dx in [5,84] for y in [3.5,88]]
dxf([('OUTLINE',[(0,0),(303,0),(303,96),(0,96)])],baseholes,R/'manufacturing_reference/base_303x96x3_REFERENCE.dxf')
profile=[(0,0),(94.5,0),(94.5,30.1),(86.35,30.1),(86.35,37.9),(94.5,37.9),(94.5,65),(0,65)]
polys=[('OUTLINE',profile)];holes=[(x,y,1.7) for x in [14.25,71.25] for y in [4,61]]
for j in range(5):
 for black in [False,True]:
  x=(14.25 if black else 4.75)+19*j;y=34 if black else 8
  if not (black and j==4):polys.append(('CUTOUT',[(x-3.9,y-3.9),(x+3.9,y-3.9),(x+3.9,y+3.9),(x-3.9,y+3.9)]))
  sy=48 if black else 20
  offs=[(0,0,2.05)]+([(0,-3.8,.85),(-5.08,2.54,.85)] if black else [(-2.54,-5.08,.85),(3.8,0,.85)])
  holes.extend((x+dx,sy+dy,r) for dx,dy,r in offs)
dxf(polys,holes,R/'manufacturing_reference/pcb_94p5x65_MECHANICAL_ONLY.dxf')
with (R/'manufacturing_reference/base_holes_mm.csv').open('w',newline='',encoding='utf-8-sig') as f:
 w=csv.writer(f);w.writerow(['x_mm','y_mm','diameter_mm']);w.writerows((x,y,2*r) for x,y,r in baseholes)
print('PASS_PACKAGED',R,sl['total_g'])
