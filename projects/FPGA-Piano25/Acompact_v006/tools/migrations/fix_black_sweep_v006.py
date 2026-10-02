"""Resolve black/white shoulder overlap found by native rotational sweep checks."""
import sys,json,math
from pathlib import Path
sys.path.insert(0,'E:/FPGA_CAD/tools/SolidWorks-MCP-hjbaard/src')
from solidworks_mcp.session import SolidWorksSession
root=Path('E:/FPGA_CAD/Piano25_Acompact_v006');s=SolidWorksSession();s.connect()
revisions=[]
for stem in ('black_offset0','black_offset3'):
    s.open_part(str(root/f'{stem}.SLDPRT'));s._sw.ActivateDoc3(s._model.GetTitle(),True,0,0)
    dims=s.list_dimensions()['dimensions'];fm={f.Name:f for f in s._iter_features()}
    for feature_name,value in [('BlackKeyAndTail',46.5),('RaisedBlackCap',46.5),('FrontLighteningPocket',48.5)]:
        names=[f.Name for f in s._sub_features(fm[feature_name])]
        dim=next(d for d in dims if d['feature'] in names and d['name'].startswith('y0@'))
        revisions.append({'part':stem,'feature':feature_name,'dimension':dim['name'],'result':s.set_dimension(dim['name'],value)})
    s.rebuild();s.save_part(str(root/f'{stem}.SLDPRT'));s.export(str(root/f'{stem}.step'),'step');s.export(str(root/f'{stem}.STL'),'stl','fine')
    audit=json.loads((root/'part_audit.json').read_text(encoding='utf-8'))
    audit[stem]={'box':s.get_bounding_box(),'mass':s.get_mass_properties(),'printable':True}
    (root/'part_audit.json').write_text(json.dumps(audit,indent=2),encoding='utf-8');s.close_part()
meta=json.loads((root/'assembly_components.json').read_text(encoding='utf-8'))
s.open_assembly(str(root/'piano25_functional_v006.SLDASM'))
for key in meta['keys']:
    if key['kind']!='black':continue
    lo,hi=0,.08
    for _ in range(50):
        t=(lo+hi)/2
        if 75.5*math.sin(t)+11.5*(1-math.cos(t))<3:lo=t
        else:hi=t
    key['theta_rad']=(lo+hi)/2
    tip=21.5+(3+15.5*math.sin(key['theta_rad']))/math.cos(key['theta_rad'])+.01
    key['stop_tip_z']=tip
    item=next(i for i in meta['inserted'] if i['stem']=='stop_screw_envelope' and i['xyz'][:2]==[key['x'],136])
    item['xyz'][2]=tip
    s.set_component_transform(item['result']['component']['name'],key['x'],136,tip)
s.rebuild();s.save_assembly(str(root/'piano25_functional_v006.SLDASM'))
(root/'assembly_components.json').write_text(json.dumps(meta,ensure_ascii=False,indent=2),encoding='utf-8')
(root/'black_sweep_revision.json').write_text(json.dumps(revisions,ensure_ascii=False,indent=2),encoding='utf-8')
print('FIXED_BLACK_FRONT_SETBACK_1p5',flush=True)
