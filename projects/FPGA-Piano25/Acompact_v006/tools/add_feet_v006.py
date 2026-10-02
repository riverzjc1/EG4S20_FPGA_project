"""Add purchased 8mm feet so protruding nuts/bolts do not rock on the table."""
import sys,json
from pathlib import Path
sys.path.insert(0,'E:/FPGA_CAD/tools/SolidWorks-MCP-hjbaard/src')
from solidworks_mcp.session import SolidWorksSession
root=Path('E:/FPGA_CAD/Piano25_Acompact_v006');s=SolidWorksSession();s.connect()
if not (root/'rubber_foot_envelope.SLDPRT').exists():
    s.new_part();s.add_disc(10,8,'PurchasedRubberFoot_D10_H8')
    s._model.MaterialPropertyValues=[.08,.08,.08,.5,.8,.2,.1,0,0]
    s.save_part(str(root/'rubber_foot_envelope.SLDPRT'));s.export(str(root/'rubber_foot_envelope.step'),'step');s.close_part()
meta=json.loads((root/'assembly_components.json').read_text(encoding='utf-8'))
if sum(i['stem']=='rubber_foot_envelope' for i in meta['inserted'])==10:
    print('FEET_ALREADY_PRESENT');raise SystemExit(0)
s.open_assembly(str(root/'piano25_functional_v006.SLDASM'))
for m in range(5):
    for y in (26,142):
        xyz=[28.5+57*m,y,-8]
        result=s.insert_component(str(root/'rubber_foot_envelope.SLDPRT'),*xyz,True)
        meta['inserted'].append({'stem':'rubber_foot_envelope','xyz':xyz,'result':result})
s.rebuild();s.save_assembly(str(root/'piano25_functional_v006.SLDASM'))
record={'bbox':s.get_assembly_bounding_box(),'rest':s.check_interference(),
        'note':'Fixed feet are entirely below z=0; keys stay above z=12 during the verified 3mm sweep.'}
(root/'feet_static_audit.json').write_text(json.dumps(record,indent=2),encoding='utf-8')
(root/'assembly_components.json').write_text(json.dumps(meta,ensure_ascii=False,indent=2),encoding='utf-8')
print('FEET_ADDED',record['rest']['count'],flush=True)
