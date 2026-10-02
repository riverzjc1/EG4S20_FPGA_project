import sys,json,math
from pathlib import Path
sys.path.insert(0,'E:/FPGA_CAD/tools/SolidWorks-MCP-hjbaard/src')
from solidworks_mcp.session import SolidWorksSession
r=Path('E:/FPGA_CAD/Piano25_Acompact_v007');s=SolidWorksSession();s.connect();s.open_assembly(str(r/'piano25_functional_v007.SLDASM'));m=json.loads((r/'assembly_components.json').read_text(encoding='utf-8'));lookup={i['result']['component']['name']:i['stem'] for i in m['inserted']};keys={k['result']['component']['name']:k for k in m['keys']}
move={'rear_cassette','rear_cover','steel_axle','shaft_collar_envelope','spring_envelope','m3_nut_envelope','stop_screw_envelope'};records={}
def make(lift,fraction):
 ts=[]
 for i in m['inserted']:
  name=i['result']['component']['name'];stem=i['stem'];x,y,z=i['xyz'];t={'name':name,'x_mm':x,'y_mm':y,'z_mm':z}
  if name in keys:
   k=keys[name];a=k['theta_rad']*fraction;t.update(y_mm=122-122*math.cos(a)+3.5*math.sin(a),z_mm=21.5-122*math.sin(a)-3.5*math.cos(a)+lift,rx_deg=math.degrees(a))
  elif stem in move:t['z_mm']+=lift
  if stem in ('steel_axle','shaft_collar_envelope'):t['ry_deg']=90
  ts.append(t)
 return ts
try:
 for label,fraction in [('lift_1mm_rest',0),('lift_1mm_down',1)]:
  s.set_component_transforms(make(1,fraction));s.rebuild();raw=s.check_interference();expected=[];unexpected=[]
  for pair in raw['interferences']:
   types=[lookup[n] for n in pair['components']]
   if fraction and any(t.startswith(('white_','black_')) for t in types) and any(t in ('switch','spring_envelope') for t in types):expected.append(pair)
   else:unexpected.append(pair)
  records[label]={'raw':raw,'expected':expected,'unexpected':unexpected};print(label,len(unexpected),flush=True)
finally:
 s.set_component_transforms(make(0,0));s.rebuild();s.save_assembly(str(r/'piano25_functional_v007.SLDASM'))
records['status']='PASS' if all(not x['unexpected'] for x in records.values()) else 'FAIL'
(r/'vertical_shim_audit.json').write_text(json.dumps(records,ensure_ascii=False,indent=2),encoding='utf-8');assert records['status']=='PASS'
repo=Path('E:/AAA_deepseek_workspace/mission_2026_8_16/FPGA比赛/projects/FPGA-Piano25/Acompact_v007');s.open_assembly(str(repo/'cad-native/piano25_functional_v007_delivery.SLDASM'));s._sw.ActivateDoc3(s._model.GetTitle(),True,0,0);s._sw.CommandInProgress=False
