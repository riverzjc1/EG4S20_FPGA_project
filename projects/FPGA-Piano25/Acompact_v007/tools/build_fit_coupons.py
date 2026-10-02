import sys,json,shutil
from pathlib import Path
sys.path.insert(0,'E:/FPGA_CAD/tools/SolidWorks-MCP-hjbaard/src')
from solidworks_mcp.session import SolidWorksSession
r=Path('E:/FPGA_CAD/Piano25_Acompact_v007');s=SolidWorksSession();s.connect();s._sw.CommandInProgress=True
for stem,source in [('fit_tail_sample','white_L0_R0'),('fit_cassette_sample','rear_cassette')]:
 p=r/(stem+'_v007.SLDPRT');shutil.copy2(r/(source+'_v007.SLDPRT'),p);s.open_part(str(p));s._sw.ActivateDoc3(s._model.GetTitle(),True,0,0)
 if stem=='fit_tail_sample':s.cut_profile_through_plane([[0,-1,-3],[0,112,-3],[0,112,16],[0,-1,16]],'right',None,'RemoveFrontForFitCoupon')
 else:s.cut_profile_on_face([[20,-1,35.5],[60,-1,35.5],[60,31,35.5],[20,31,35.5]],'+z',None,'TwoSlotFitCoupon')
 s.rebuild();s.save_part(str(p));s.export(str(r/(stem+'.stl')),'stl','fine');s.export(str(r/(stem+'.step')),'step');s.close_part();print(stem,flush=True)
for h in (.4,1.0):
 stem='shim_strip_'+str(h).replace('.','p');s.new_part();s.add_extruded_profile([[0,0],[4,0],[4,20],[0,20]],h,'CutFive4x4Shims')
 s.save_part(str(r/(stem+'_v007.SLDPRT')));s.export(str(r/(stem+'.stl')),'stl','fine');s.export(str(r/(stem+'.step')),'step');s.close_part();print(stem,flush=True)
s._sw.CommandInProgress=False
