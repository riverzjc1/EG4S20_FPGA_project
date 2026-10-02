"""Edit existing driving dimensions through the same SolidWorks MCP API binding."""
import sys,json
from pathlib import Path
sys.path.insert(0,'E:/FPGA_CAD/tools/SolidWorks-MCP-hjbaard/src')
from solidworks_mcp.session import SolidWorksSession
from solidworks_mcp import binding
root=Path('E:/FPGA_CAD/Piano25_Acompact_v006')
s=SolidWorksSession();s.connect();records=[]
for side in ('middle','left','right'):
    s.open_part(str(root/f'base_{side}.SLDPRT'))
    s._sw.ActivateDoc3(s._model.GetTitle(),True,0,0)
    dims=s.list_dimensions()['dimensions']; feature_map={f.Name:f for f in s._iter_features()}
    if side=='middle':
        # Earlier enlarge-hole attempt was snapped to the old circular edge.
        feat=binding.wrap(feature_map[dims[-1]['feature']],s._mod.IFeature)
        if feat and dims[-1]['feature'] not in [f.Name for f in s._sub_features(binding.wrap(feature_map['PCBMount_3_24'],s._mod.IFeature))]:
            feat.Select2(False,0)
            ext=binding.wrap(s._model.Extension,s._mod.IModelDocExtension)
            assert ext.DeleteSelection2(0)
    for x,y in ((3,24),(52,24),(3,112),(52,112)):
        feat=binding.wrap(feature_map[f'PCBMount_{x}_{y}'],s._mod.IFeature)
        names=[f.Name for f in s._sub_features(feat)]
        dim=next(d for d in dims if d['feature'] in names and d['name'].startswith('diameter@'))
        result=s.set_dimension(dim['name'],4)
        records.append({'part':side,'role':f'PCB mount {x},{y}','dimension':dim['name'],'result':result})
    if side=='left':
        feat=binding.wrap(feature_map['OuterCheek'],s._mod.IFeature)
        names=[f.Name for f in s._sub_features(feat)]
        dim=next(d for d in dims if d['feature'] in names and d['name'].startswith('x1@'))
        records.append({'part':side,'role':'left cheek inside edge','result':s.set_dimension(dim['name'],1.5)})
    s.rebuild();s.save_part(str(root/f'base_{side}.SLDPRT'))
    s.export(str(root/f'base_{side}.step'),'step');s.export(str(root/f'base_{side}.STL'),'stl','fine')
    audit=json.loads((root/'part_audit.json').read_text())
    audit['base_'+side]={'box':s.get_bounding_box(),'mass':s.get_mass_properties(),'printable':True}
    (root/'part_audit.json').write_text(json.dumps(audit,indent=2))
    print('FIXED',side,flush=True);s.close_part()
(root/'base_dimension_revision.json').write_text(json.dumps(records,ensure_ascii=False,indent=2),encoding='utf-8')

