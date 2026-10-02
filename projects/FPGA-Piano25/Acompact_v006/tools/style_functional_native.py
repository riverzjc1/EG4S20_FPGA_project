"""Set native SolidWorks part colours and refresh the assembled preview."""
import sys,json
from pathlib import Path
sys.path.insert(0,'E:/FPGA_CAD/tools/SolidWorks-MCP-hjbaard/src')
from solidworks_mcp.session import SolidWorksSession
root=Path('E:/FPGA_CAD/Piano25_Acompact_v006')
s=SolidWorksSession();s.connect()
names=list(json.loads((root/'part_audit.json').read_text(encoding='utf-8')))+[
 'pcb_envelope_v006','jst_xh6_envelope_v006','dip16_socket_envelope_v006','m3_head_envelope_v006']
for name in names:
    s.open_part(str(root/f'{name}.SLDPRT'))
    s._sw.ActivateDoc3(s._model.GetTitle(),True,0,0)
    if name.startswith('white'):rgb=(.94,.94,.90)
    elif name.startswith('pcb_envelope'):rgb=(.05,.30,.16)
    elif name.startswith('jst_'):rgb=(.82,.84,.82)
    elif name in ('steel_axle','shaft_collar_envelope','spring_envelope','stop_screw_envelope','m3_nut_envelope','m3_head_envelope_v006'):rgb=(.63,.65,.68)
    else:rgb=(.055,.06,.065)
    s._model.MaterialPropertyValues=list(rgb)+[.5,.8,.25,.15,0,0]
    s._model.ClearSelection2(True);s.save_part(str(root/f'{name}.SLDPRT'))
    s.close_part()
    print('COLOUR',name,flush=True)
s.open_assembly(str(root/'piano25_functional_v006.SLDASM'))
s._sw.ActivateDoc3(s._model.GetTitle(),True,0,0)
s._model.ClearSelection2(True)
s.rebuild();s.save_assembly(str(root/'piano25_functional_v006.SLDASM'))
s.export(str(root/'piano25_functional_v006.step'),'step')
s.screenshot(str(root/'piano25_functional_v006.png'))
