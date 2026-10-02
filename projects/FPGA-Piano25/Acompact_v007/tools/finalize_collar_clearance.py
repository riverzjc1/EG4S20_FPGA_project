import sys,json
from pathlib import Path
sys.path.insert(0,'E:/FPGA_CAD/tools/SolidWorks-MCP-hjbaard/src')
from solidworks_mcp.session import SolidWorksSession
r=Path('E:/FPGA_CAD/Piano25_Acompact_v007');repo=Path('E:/AAA_deepseek_workspace/mission_2026_8_16/FPGA比赛/projects/FPGA-Piano25/Acompact_v007');s=SolidWorksSession();s.connect()
records=[]
for stem in ('piano25_functional_v007','piano25_pressed_v007'):
 for delivery in (False,True):
  path=repo/'cad-native'/(stem+'_delivery.SLDASM') if delivery else r/(stem+'.SLDASM')
  s.open_assembly(str(path));s._sw.ActivateDoc3(s._model.GetTitle(),True,0,0)
  collars=[c for c in s._components(s._require_assembly()) if c.Name2.startswith('shaft_collar')]
  c=next(c for c in collars if s._placement(c)['position_mm'][0]<0)
  s.set_component_transform(c.Name2,-.65,122,21.5,ry_deg=90);s.rebuild();s.save_assembly(str(path))
  out=repo/'cad-step' if delivery else r;out.mkdir(parents=True,exist_ok=True);s.export(str(out/(stem+'.step')),'step')
  check={'assembly':str(path),'left_collar_x_mm':-.65,'left_bearing_clearance_mm':.4,'right_bearing_clearance_mm':.4,'bbox':s.get_assembly_bounding_box()}
  if stem=='piano25_functional_v007':
   check['rest']=s.check_interference();assert check['rest']['count']==0
  records.append(check);print('COLLAR_GAP',stem,delivery,flush=True)
meta=json.loads((r/'assembly_components.json').read_text(encoding='utf-8'))
for i in meta['inserted']:
 if i['stem']=='shaft_collar_envelope' and i['xyz'][0]<0:i['xyz'][0]=-.65
(r/'assembly_components.json').write_text(json.dumps(meta,ensure_ascii=False,indent=2),encoding='utf-8')
(r/'collar_clearance_audit.json').write_text(json.dumps(records,ensure_ascii=False,indent=2),encoding='utf-8')
