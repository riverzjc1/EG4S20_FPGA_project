"""SolidWorks Pack and Go with renamed files, then independently reopen delivery."""
import sys,json,math,shutil
from pathlib import Path
sys.path.insert(0,'E:/FPGA_CAD/tools/SolidWorks-MCP-hjbaard/src')
from solidworks_mcp.session import SolidWorksSession
from solidworks_mcp import binding
root=Path('E:/FPGA_CAD/Piano25_Acompact_v006')
repo=Path('E:/AAA_deepseek_workspace/mission_2026_8_16/FPGA比赛/projects/FPGA-Piano25/Acompact_v006')
dest=repo/'cad-native';dest.mkdir(parents=True,exist_ok=True)
s=SolidWorksSession();s.connect();meta=json.loads((root/'assembly_components.json').read_text(encoding='utf-8'))
s.open_assembly(str(root/'piano25_functional_v006.SLDASM'))
def poses(fraction):
    result=[]
    for k in meta['keys']:
        t=k['theta_rad']*fraction
        result.append({'name':k['result']['component']['name'],'x_mm':k['x'],
          'y_mm':122-122*math.cos(t)+3.5*math.sin(t),
          'z_mm':21.5-122*math.sin(t)-3.5*math.cos(t),'rx_deg':math.degrees(t)})
    return result
pack=[]
for stem,fraction in [('piano25_pressed_v006',1),('piano25_functional_v006',0)]:
    s.set_component_transforms(poses(fraction));s.rebuild();s.save_assembly(str(root/f'{stem}.SLDASM'))
    s.export(str(root/f'{stem}.step'),'step')
    ext=binding.wrap(s._model.Extension,s._mod.IModelDocExtension)
    pg=binding.wrap(ext.GetPackAndGo(),s._mod.IPackAndGo)
    pg.FlattenToSingleFolder=True;pg.IncludeDrawings=False;pg.IncludeSimulationResults=False
    pg.AddSuffix='_delivery'
    assert pg.SetSaveToName(True,str(dest))
    statuses=ext.SavePackAndGo(pg)
    pack.append({'assembly':stem,'statuses':statuses,'documents':pg.GetDocumentNames()})
    assert statuses is not None and all(v==0 for v in statuses),statuses
    print('PACK',stem,len(statuses),flush=True)
# Unique suffix prevents SolidWorks from substituting the open working copy.
s.open_assembly(str(dest/'piano25_functional_v006_delivery.SLDASM'))
s._sw.ActivateDoc3(s._model.GetTitle(),True,0,0)
verify={'pack':pack,'components':s.list_components(),'bbox':s.get_assembly_bounding_box(),'rest':s.check_interference()}
assert verify['components']['count']==231 and verify['rest']['count']==0
paths=[Path(c['path']).resolve() for c in verify['components']['components']]
assert all(p.parent==dest.resolve() and p.exists() for p in paths)
(root/'delivery_native_audit.json').write_text(json.dumps(verify,ensure_ascii=False,indent=2),encoding='utf-8')
print('DELIVERY_REOPEN_PASS',len(paths),flush=True)
