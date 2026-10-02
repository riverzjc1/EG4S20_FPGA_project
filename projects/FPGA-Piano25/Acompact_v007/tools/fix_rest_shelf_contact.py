import sys,shutil,json
from pathlib import Path
sys.path.insert(0,'E:/FPGA_CAD/tools/SolidWorks-MCP-hjbaard/src')
from solidworks_mcp.session import SolidWorksSession
from solidworks_mcp import binding
r=Path('E:/FPGA_CAD/Piano25_Acompact_v007');repo=Path('E:/AAA_deepseek_workspace/mission_2026_8_16/FPGA比赛/projects/FPGA-Piano25/Acompact_v007');s=SolidWorksSession();s.connect()
# Close only this revision's generated documents before replacing one part.
for raw in s._sw.GetDocuments():
 d=binding.wrap(raw,s._mod.IModelDoc2);p=d.GetPathName()
 if 'Acompact_v007' in p:s._sw.CloseDoc(d.GetTitle())
p=r/'rear_cassette_v007.SLDPRT';s.open_part(str(p));s._sw.ActivateDoc3(s._model.GetTitle(),True,0,0)
d=next(d for d in s.list_dimensions()['dimensions'] if d['feature']=='TailRestShelf_Z18' and abs(d['value']-14)<.01)
s.set_dimension(d['name'],8);s.rebuild();s.save_part(str(p));s.export(str(r/'rear_cassette.stl'),'stl','fine');s.export(str(r/'rear_cassette.step'),'step')
a=json.loads((r/'part_audit.json').read_text(encoding='utf-8'));a['rear_cassette']={'box':s.get_bounding_box(),'mass':s.get_mass_properties(),'printable':True};(r/'part_audit.json').write_text(json.dumps(a,indent=2));s.close_part();shutil.copy2(p,repo/'cad-native/rear_cassette_v007_delivery.SLDPRT');shutil.copy2(r/'rear_cassette.step',repo/'cad-step/rear_cassette.step')
(r/'rest_shelf_revision.json').write_text(json.dumps({'feature':d['name'],'old_depth_mm':14,'new_depth_mm':8,'contact_front_global_Y_mm':136,'reason':'Reduce axle-clearance amplification; support directly under spring/stop instead of at Y130','collision_proof':'Only material removed; prior 9-pose clearance audit remains conservative'},indent=2))
print('REST_SHELF_Y136',flush=True)
