"""Revise existing native SW features in a batch; preserve original assemblies."""
import sys,json,math,shutil,time
from pathlib import Path
sys.path.insert(0,'E:/FPGA_CAD/tools/SolidWorks-MCP-hjbaard/src')
from solidworks_mcp.session import SolidWorksSession
from solidworks_mcp import binding
root=Path('E:/FPGA_CAD/Piano25_Acompact_v007')
old=Path('E:/FPGA_CAD/Piano25_Acompact_v006')
repo=Path('E:/AAA_deepseek_workspace/mission_2026_8_16/FPGA比赛/projects/FPGA-Piano25/Acompact_v006/cad-native')
s=SolidWorksSession();s.connect();s._sw.CommandInProgress=True
meta=json.loads((old/'assembly_components.json').read_text(encoding='utf-8'))
oldpaths=sorted({Path(i['result']['component']['path']) for i in meta['inserted']})
paths={p:root/(p.stem.replace('v006','v007')+'_v007.SLDPRT') for p in oldpaths}
records=[];parts={}
for p,new in paths.items():
 stem=p.stem;shutil.copy2(repo/(stem+'_delivery.SLDPRT'),new)
 s.open_part(str(new));s._sw.ActivateDoc3(s._model.GetTitle(),True,0,0)
 dims=s.list_dimensions()['dimensions'];fmap={f.Name:[x.Name for x in s._sub_features(f)] for f in s._iter_features()}
 owners={sk:feat for feat,subs in fmap.items() for sk in subs}
 changed=[]
 for d in dims:
  feat=owners.get(d['feature'],d['feature']);role=d['name'].split('@')[0];v=d['value'];nv=v
  if stem.startswith('white_'):
   if feat=='KeyAndHingeTail' and role.startswith('x'):
    if abs(v-9.25)<1e-4:nv=8.8
    elif abs(v-2.75)<1e-4:nv=3.1
    elif abs(v-3)<1e-4:nv=2.6
    elif abs(v-4)<1e-4:nv=3.3
   if feat=='SteelAxle_D3_Clearance' and role=='diameter':nv=3.6
   if feat=='ReturnSpringSeat' and role=='diameter':nv=5.6
   if feat=='LongLeverContactRail_Final' and role.startswith('x'):nv=2.2
  elif stem.startswith('black_'):
   if feat in ('BlackKeyAndTail','RaisedBlackCap') and role.startswith('x'):
    if abs(v-5)<1e-4:nv=4.6
    elif abs(v-2.75)<1e-4:nv=3.1
   if feat=='SteelAxle_D3_Clearance' and role=='diameter':nv=3.6
   if feat=='ReturnSpringSeat' and role=='diameter':nv=5.6
   if feat=='LongLeverContactRail_Final' and role.startswith('x'):
    nv=2.2 if stem=='black_offset0' else (0.8 if role=='x0' else 5.2)
  elif stem.startswith('base_'):
   if feat.startswith('PCBSpacer_') and role=='diameter':nv=8
   if feat.startswith('PCBMount_') and role=='diameter':nv=4.4
   if feat.startswith(('CassetteMount_','Join_')) and role=='diameter':nv=4.2
   if feat=='OuterCheek' and stem=='base_left' and role=='x1':nv=2.5
   if feat=='OuterCheek' and stem=='base_right' and role=='x0':nv=58.5
  elif stem=='rear_cassette':
   if feat=='CommonAxleBore' and role=='diameter':nv=3.6
   if feat=='AxleBearing_0' and role=='x1':nv=1.25
   if feat=='AxleBearing_55.5' and role=='x0':nv=55.75
   if feat.startswith('TailSideGuide_') and role.startswith('x'):
    n=int(feat.split('_')[-1]);nv=(1.25 if n==0 else 55.75 if n==6 and role=='x0' else 57 if n==6 else 9.5*n+(-1.25 if role=='x0' else 1.25))
   if feat.startswith(('AdjustableStop_','CassetteFastener_')) and role=='diameter':nv=3.6 if feat.startswith('Adjustable') else 4.2
   if feat.startswith('SpringRoofSeat_') and role=='diameter':nv=5.6
   if feat.startswith('CaptiveM3Nut_') and role[0] in 'xy':
    cx=float(feat.split('_')[-1]);center=cx if role[0]=='x' else 18
    nv=center+(v-center)*(6.1/5.8)
  elif stem=='join_strap' and role=='diameter':nv=4.2
  elif stem=='spring_envelope' and role=='diameter':nv=5 if abs(v-4)<.01 else 4.2 if abs(v-3.4)<.01 else v
  elif stem=='steel_axle' and abs(v-295)<.01:nv=297
  if abs(nv-v)>1e-5:
   dim=binding.wrap(s._model.Parameter(d['name']),s._mod.IDimension);dim.SystemValue=nv*.001
   assert abs(dim.SystemValue*1000-nv)<1e-4,(stem,d['name'],nv,dim.SystemValue)
   changed.append({'feature':feat,'dimension':d['name'],'old_mm':v,'new_mm':nv})
 s.rebuild();s._model.MaterialPropertyValues=list((.94,.94,.9) if stem.startswith('white') else (.05,.3,.16) if stem.startswith('pcb') else (.63,.65,.68) if stem in ('steel_axle','shaft_collar_envelope','spring_envelope','stop_screw_envelope','m3_nut_envelope') else (.055,.06,.065))+[.5,.8,.25,.15,0,0]
 s.save_part(str(new));s.export(str(root/(stem.replace('v006','v007')+'.step')),'step')
 printable=stem.startswith(('white_','black_','base_')) or stem in ('rear_cassette','rear_cover','join_strap')
 if printable:s.export(str(root/(stem+'.stl')),'stl','fine')
 parts[stem]={'box':s.get_bounding_box(),'mass':s.get_mass_properties(),'printable':printable}
 records.append({'part':stem,'changes':changed});s.close_part()
 (root/'dimension_revision.json').write_text(json.dumps(records,ensure_ascii=False,indent=2),encoding='utf-8')
 (root/'part_audit.json').write_text(json.dumps(parts,ensure_ascii=False,indent=2),encoding='utf-8')
 print('REVISED',stem,len(changed),flush=True)
asm=root/'piano25_functional_v007.SLDASM';shutil.copy2(old/'piano25_functional_v006.SLDASM',asm)
for p,new in paths.items():assert s._sw.ReplaceReferencedDocument(str(asm),str(p),str(new)),p
s.open_assembly(str(asm));comps=s.list_components()['components'];used=set();transforms=[]
for item in meta['inserted']:
 oldp=Path(item['result']['component']['path']);new=paths[oldp];xyz=item['xyz'];stem=item['stem']
 candidates=[c for c in comps if Path(c['path']).resolve()==new.resolve() and c['name'] not in used]
 c=min(candidates,key=lambda c:sum((a-b)**2 for a,b in zip(c['position_mm'],xyz)));used.add(c['name'])
 assert sum((a-b)**2 for a,b in zip(c['position_mm'],xyz))<1e-5,(stem,c,xyz)
 oldname=item['result']['component']['name'];item['result']['component']=c
 xx=xyz[0]
 if stem=='pcb':m=round((xx+1)/57);dx=.4*m-.05*(m-2)
 elif stem in ('jst','dip_socket','dip_chip','pcb_screw_head','switch'):m=math.floor((xx+0.01)/57);dx=.4*m-.05*(m-2)
 elif stem.startswith('base_'):m=round(xx/57);dx=.4*m
 elif stem in ('rear_cassette','rear_cover'):m=round((xx-4.75)/57);dx=.4*m
 elif stem=='join_strap':m=round(xx/57);dx=.4*(m-.5)
 elif stem=='rubber_foot_envelope':m=round((xx-28.5)/57);dx=.4*m
 elif stem=='shaft_collar_envelope':dx=2 if xx>0 else -.4
 elif stem=='steel_axle':dx=0
 else:m=math.floor((xx-4.75+.01)/57);dx=.4*m
 item['xyz']=[xx+dx,xyz[1],xyz[2]]
 t={'name':c['name'],'x_mm':xx+dx,'y_mm':xyz[1],'z_mm':xyz[2]}
 if stem in ('steel_axle','shaft_collar_envelope'):t['ry_deg']=90
 transforms.append(t)
 for key in meta['keys']:
  if key['result']['component']['name']==oldname:key['x']+=dx;key['result']['component']=c
s.set_component_transforms(transforms);s.rebuild();s.save_assembly(str(asm));s.export(str(root/'piano25_functional_v007.step'),'step')
(root/'assembly_components.json').write_text(json.dumps(meta,ensure_ascii=False,indent=2),encoding='utf-8')
audit={'components':s.list_components(),'bbox':s.get_assembly_bounding_box(),'rest':s.check_interference()}
(root/'assembly_static_audit.json').write_text(json.dumps(audit,ensure_ascii=False,indent=2),encoding='utf-8')
print('ASSEMBLY',audit['components']['count'],'INTERFERENCE',audit['rest']['count'],flush=True)
s._sw.CommandInProgress=False
