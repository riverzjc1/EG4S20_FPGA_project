"""Portable native delivery via SolidWorks ReplaceReferencedDocument API.

GetPackAndGo on this installation rejects a no-argument call; save native copies,
replace their closed-document references, then reopen and verify every path.
"""
import sys,json,math,shutil
from pathlib import Path
sys.path.insert(0,'E:/FPGA_CAD/tools/SolidWorks-MCP-hjbaard/src')
from solidworks_mcp.session import SolidWorksSession
root=Path('E:/FPGA_CAD/Piano25_Acompact_v007')
repo=Path('E:/AAA_deepseek_workspace/mission_2026_8_16/FPGA比赛/projects/FPGA-Piano25/Acompact_v007')
dest=repo/'cad-native';dest.mkdir(parents=True,exist_ok=True)
s=SolidWorksSession();s.connect()
meta=json.loads((root/'assembly_components.json').read_text(encoding='utf-8'))
s.open_assembly(str(root/'piano25_functional_v007.SLDASM'))
for stem,fraction in [('piano25_pressed_v007',1),('piano25_functional_v007',0)]:
    transforms=[]
    for k in meta['keys']:
        t=k['theta_rad']*fraction
        transforms.append({'name':k['result']['component']['name'],'x_mm':k['x'],
          'y_mm':122-122*math.cos(t)+3.5*math.sin(t),
          'z_mm':21.5-122*math.sin(t)-3.5*math.cos(t),'rx_deg':math.degrees(t)})
    s.set_component_transforms(transforms);s.rebuild();s.save_assembly(str(root/f'{stem}.SLDASM'))
    s.export(str(root/f'{stem}.step'),'step')
parts=sorted({Path(i['result']['component']['path']) for i in meta['inserted']})
assert len(parts)==23,len(parts)
for p in parts:shutil.copy2(p,dest/f'{p.stem}_delivery{p.suffix}')
records=[]
for stem in ('piano25_functional_v007','piano25_pressed_v007'):
    target=dest/f'{stem}_delivery.SLDASM';shutil.copy2(root/f'{stem}.SLDASM',target)
    for p in parts:
        new=dest/f'{p.stem}_delivery{p.suffix}'
        ok=s._sw.ReplaceReferencedDocument(str(target),str(p),str(new))
        records.append({'assembly':stem,'old':str(p),'new':str(new),'ok':bool(ok)})
        assert ok,(stem,p)
    print('REFS_REPLACED',stem,flush=True)
result={'method':'ReplaceReferencedDocument; PackAndGo unavailable on this host','references':records}
for stem in ('piano25_pressed_v007','piano25_functional_v007'):
    s.open_assembly(str(dest/f'{stem}_delivery.SLDASM'))
    s._sw.ActivateDoc3(s._model.GetTitle(),True,0,0)
    comps=s.list_components();box=s.get_assembly_bounding_box()
    assert comps['count']==231
    assert all(Path(c['path']).parent.resolve()==dest.resolve() and Path(c['path']).exists() for c in comps['components'])
    check={'components':comps,'bbox':box}
    if stem=='piano25_functional_v007':
        check['rest']=s.check_interference();assert check['rest']['count']==0
    else:
        keys=[c for c in comps['components'] if Path(c['path']).name.startswith(('white_','black_'))]
        assert len(keys)==25
        assert all(c['rotation_deg'][0]>1 for c in keys)
    result[stem]=check
(root/'delivery_native_audit.json').write_text(json.dumps(result,ensure_ascii=False,indent=2),encoding='utf-8')
print('DELIVERY_REOPEN_PASS_231',flush=True)
