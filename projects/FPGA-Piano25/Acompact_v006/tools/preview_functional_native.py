"""Native shaded camera above the keys; hide reference glyphs through the CAD API."""
import sys,math,json
from pathlib import Path
sys.path.insert(0,'E:/FPGA_CAD/tools/SolidWorks-MCP-hjbaard/src')
from solidworks_mcp.session import SolidWorksSession
from solidworks_mcp import binding
root=Path('E:/FPGA_CAD/Piano25_Acompact_v006');s=SolidWorksSession();s.connect()
s.open_assembly(str(root/'piano25_functional_v006.SLDASM'))
s._sw.ActivateDoc3(s._model.GetTitle(),True,0,0)
model=s._model
for enum,value in [(198,True),(6,False),(4,False),(5,False),(196,False)]:
    model.SetUserPreferenceToggle(enum,value)
model.ClearSelection2(True)
view=binding.wrap(model.ActiveView,s._mod.IModelView)
view.DisplayMode=3
right=[.819152,.573576,0.0]
normal=[.461,-.659,.593];norm=math.sqrt(sum(v*v for v in normal));normal=[v/norm for v in normal]
# Re-orthogonalize from camera normal and world Z; rows are world basis mapped to screen.
right=[-normal[1],normal[0],0];norm=math.hypot(right[0],right[1]);right=[v/norm for v in right]
up=[normal[1]*right[2]-normal[2]*right[1],normal[2]*right[0]-normal[0]*right[2],normal[0]*right[1]-normal[1]*right[0]]
matrix=[right[0],up[0],normal[0],right[1],up[1],normal[1],right[2],up[2],normal[2],0,0,0,1,0,0,0]
util=binding.wrap(s._sw.GetMathUtility(),s._mod.IMathUtility)
print("STANDARD_VIEW",model.ShowNamedView2("*Front",1),flush=True)
model.ViewDisplayShaded()
model.ViewZoomtofit2()
model.GraphicsRedraw2()
s.export(str(root/"piano25_top_v006.png"),"png")
view.RotateAboutCenter(math.pi-.55,.35)
model.ViewZoomtofit2();model.GraphicsRedraw2()
s.export(str(root/'piano25_functional_v006.png'),'png')
s.save_assembly(str(root/'piano25_functional_v006.SLDASM'))
asm=s._require_assembly();covers=[]
for c in s._components(asm):
    if c.Name2.startswith('rear_cover-'):
        covers.append(c);c.Visible=0
model.GraphicsRedraw2();s.export(str(root/'piano25_mechanism_v006.png'),'png')
for c in covers:c.Visible=1
model.GraphicsRedraw2();s.save_assembly(str(root/'piano25_functional_v006.SLDASM'))
s.export(str(root/'piano25_functional_v006.step'),'step')
print('NATIVE_PREVIEWS_WRITTEN',flush=True)




