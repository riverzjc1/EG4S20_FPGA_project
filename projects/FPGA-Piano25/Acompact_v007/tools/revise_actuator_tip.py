import sys,json
from pathlib import Path
sys.path.insert(0,'E:/FPGA_CAD/tools/SolidWorks-MCP-hjbaard/src')
from solidworks_mcp.session import SolidWorksSession
from solidworks_mcp import binding
r=Path('E:/FPGA_CAD/Piano25_Acompact_v007');s=SolidWorksSession();s.connect();s._sw.CommandInProgress=True;records=[]
for stem in [f'white_L{l}_R{rr}' for l in (0,1) for rr in (0,1)]+['black_offset0','black_offset3']:
 p=r/(stem+'_v007.SLDPRT');s.open_part(str(p));s._sw.ActivateDoc3(s._model.GetTitle(),True,0,0)
 fmap={f.Name:f for f in s._iter_features()};owners={x.Name:f.Name for f in fmap.values() for x in s._sub_features(f)};ds=s.list_dimensions()['dimensions'];changed=[]
 old=fmap.get('SwitchContact_Height2p2')
 if old:
  ok=old.SetSuppression2(0,2,None);assert ok,'old circular actuator suppression failed'
 for d in ds:
  feat=owners.get(d['feature'],d['feature']);role=d['name'].split('@')[0];v=d['value'];nv=v
  if feat=='LongLeverContactRail_Final':
   if role=='y0':nv=51.2 if stem.startswith('white') else 81.2
   if role=='y2':nv=55.2 if stem.startswith('white') else 85.2
   if d['feature']=='LongLeverContactRail_Final' and abs(v-2.2)<.01:nv=1.6
  if stem.startswith('black') and feat=='RearLighteningPocket' and role=='y0':nv=86
  if abs(nv-v)>1e-5:
   dim=binding.wrap(s._model.Parameter(d['name']),s._mod.IDimension);dim.SystemValue=nv*.001;assert abs(dim.SystemValue*1000-nv)<1e-4
   changed.append({'feature':feat,'dimension':d['name'],'old_mm':v,'new_mm':nv})
 s.rebuild();s.save_part(str(p));s.export(str(r/(stem+'.step')),'step');s.export(str(r/(stem+'.stl')),'stl','fine')
 a=json.loads((r/'part_audit.json').read_text(encoding='utf-8'));a[stem]={'box':s.get_bounding_box(),'mass':s.get_mass_properties(),'printable':True};(r/'part_audit.json').write_text(json.dumps(a,ensure_ascii=False,indent=2),encoding='utf-8')
 s.close_part();records.append({'stem':stem,'changes':changed,'old_circular_actuator_suppressed':bool(old)});print('TIP_CONTACT',stem,len(changed),flush=True)
(r/'actuator_revision.json').write_text(json.dumps(records,ensure_ascii=False,indent=2),encoding='utf-8');s._sw.CommandInProgress=False
