from pathlib import Path
import json,zipfile,re,shutil,math
p=Path(__file__).resolve().parent
b=json.loads((p/'before_outline_cleanup.json').read_text());a=json.loads((p/'after_outline_cleanup.json').read_text())
def states(s,k):return [x['state'] for x in s['PCB_Primitive'+k+'.getAll']['result']]
assert [x for x in states(a,'Line') if x['Layer']==11]==[]
assert [x for x in states(a,'Line') if x['Layer']!=11]==[x for x in states(b,'Line') if x['Layer']!=11]
assert states(a,'Pad')==states(b,'Pad')
assert states(a,'Polyline')==states(b,'Polyline')
assert len(states(a,'Polyline'))==1
zpath=p/'FPGA_Keypad_v011_Gerber.zip'
shutil.copyfile('E:/AI_codex_workspace/AI_CAD/Artifacts/EasyEDA/FPGA_Keypad_v011_Gerber.zip',zpath)
with zipfile.ZipFile(zpath) as z:
 assert z.testzip() is None
 g=z.read('Gerber_BoardOutlineLayer.GKO').decode();assert '%MOMM*%' in g and '%FSLAX26Y26*%' in g
 pts=[(int(x)/1e6,int(y)/1e6) for x,y in re.findall(r'X(-?\d+)Y(-?\d+)D0[12]',g)]
 assert len(pts)==5 and pts[0]==pts[-1],pts
 width=max(x for x,y in pts)-min(x for x,y in pts);height=max(y for x,y in pts)-min(y for x,y in pts)
 assert abs(width-94)<1e-5 and abs(height-28)<1e-5
 drill=z.read('Drill_NPTH_Through.DRL').decode();assert 'TYPE=NON_PLATED' in drill
 tool=None;size={};holes=[]
 for line in drill.splitlines():
  m=re.fullmatch(r'T(\d+)C([\d.]+)',line)
  if m:size[m[1]]=float(m[2]);continue
  m=re.fullmatch(r'T(\d+)',line)
  if m:tool=m[1];continue
  m=re.fullmatch(r'X(-?[\d.]+)Y(-?[\d.]+)',line)
  if m and abs(size[tool]-2.8)<1e-5:holes.append(tuple(map(float,m.groups())))
 assert len(holes)==4
 cx=(max(x for x,y in pts)+min(x for x,y in pts))/2;cy=(max(y for x,y in pts)+min(y for x,y in pts))/2
 centered=sorted((x-cx,y-cy) for x,y in holes)
 assert all(math.dist(x,y)<1e-5 for x,y in zip(centered,[(-43,-10),(-43,10),(43,-10),(43,10)]))
report={'kept_user_outline':'1830ff679095b1d2','deleted_old_line_count':4,'remaining_board_lines':0,'remaining_board_polylines':1,'board_mm':[width,height],'mounting_holes_mm':centered,'pads_unchanged':True,'copper_lines_unchanged':True,'native_drc_passed':True,'native_drc_details':[],'saved':True,'gerber_zip_crc':'PASS','note':'board_dimensions reports has_outline=true; its mounting_hole_count=0 is not reliable for NPTH pads, checked pads and Excellon directly.'}
(p/'verification.json').write_text(json.dumps(report,ensure_ascii=False,indent=2),encoding='utf-8');print(json.dumps(report))
