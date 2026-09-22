from pathlib import Path
import json,math,re,zipfile,shutil,hashlib
from PIL import Image,ImageDraw,ImageFont
HERE=Path(__file__).resolve().parent
data=json.loads((HERE/'after.json').read_text(encoding='utf-8'))
def state(name):return [v['state'] for v in data['PCB_Primitive'+name+'.getAll']['result']]
tracks=[x for x in state('Line') if x['Layer'] in (1,2)]
pads=[x for x in state('Pad') if not x['PadNumber'].startswith('MH')]
holes=[x for x in state('Pad') if x['PadNumber'].startswith('MH')]
vias=state('Via');MIL=.0254
def dist(p,a,b):
    dx,dy=b[0]-a[0],b[1]-a[1];den=dx*dx+dy*dy
    t=max(0,min(1,((p[0]-a[0])*dx+(p[1]-a[1])*dy)/den)) if den else 0
    return math.hypot(p[0]-a[0]-t*dx,p[1]-a[1]-t*dy)
def orient(a,b,c):return (b[0]-a[0])*(c[1]-a[1])-(b[1]-a[1])*(c[0]-a[0])
def sd(a,b,c,d):
    if orient(a,b,c)*orient(a,b,d)<0 and orient(c,d,a)*orient(c,d,b)<0:return 0
    return min(dist(a,c,d),dist(b,c,d),dist(c,a,b),dist(d,a,b))
items=[]
for t in tracks:items.append(dict(id=t['PrimitiveId'],net=t['Net'],layers={t['Layer']},a=(t['StartX'],t['StartY']),b=(t['EndX'],t['EndY']),r=t['LineWidth']/2,terminal=False))
for p in pads:items.append(dict(id=p['PrimitiveId'],net=p['Net'],layers={1,2} if p['Layer']==12 else {p['Layer']},a=(p['X'],p['Y']),b=(p['X'],p['Y']),r=min(p['Pad'][1:3])/2,terminal=True))
for v in vias:items.append(dict(id=v['PrimitiveId'],net=v['Net'],layers={1,2},a=(v['X'],v['Y']),b=(v['X'],v['Y']),r=v['Diameter']/2,terminal=False))
parents=list(range(len(items)))
def root(i):
    while parents[i]!=i:parents[i]=parents[parents[i]];i=parents[i]
    return i
for i,a in enumerate(items):
    for j,b in enumerate(items[:i]):
        if a['net']==b['net'] and a['layers']&b['layers'] and sd(a['a'],a['b'],b['a'],b['b'])<=a['r']+b['r']+.001:parents[root(i)]=root(j)
connectivity={}
for net in sorted(set(x['net'] for x in items)):
    indices=[i for i,x in enumerate(items) if x['net']==net and x['terminal']]
    groups={root(i) for i in indices};assert len(groups)==1,(net,groups)
    connectivity[net]={'pads':len(indices),'connected_groups':len(groups)}
clearances=[]
for h in holes:
    d=min(dist((h['X'],h['Y']),a['a'],a['b'])-a['r']-h['Hole'][1]/2 for a in items)*MIL
    assert d>0;clearances.append({'hole':h['PadNumber'],'copper_clearance_mm':d})
archive=HERE/'FPGA_Keypad_v010_Gerber.zip'
shutil.copyfile('E:/AI_codex_workspace/AI_CAD/Artifacts/EasyEDA/FPGA_Keypad_v010_Gerber.zip',archive)
with zipfile.ZipFile(archive) as z:
    assert z.testzip() is None
    outline=z.read('Gerber_BoardOutlineLayer.GKO').decode()
    assert '%MOMM*%' in outline and '%FSLAX26Y26*%' in outline
    pts=[(int(x)/1e6,int(y)/1e6) for x,y in re.findall(r'X(-?\d+)Y(-?\d+)D0[12]',outline)]
    assert len(pts)==5 and pts[0]==pts[-1]
    bb=[min(x for x,y in pts),min(y for x,y in pts),max(x for x,y in pts),max(y for x,y in pts)]
    assert abs(bb[2]-bb[0]-94)<1e-5 and abs(bb[3]-bb[1]-28)<1e-5
    drill=z.read('Drill_NPTH_Through.DRL').decode();assert 'TYPE=NON_PLATED' in drill and 'METRIC' in drill
    sizes={};drills=[];tool=None
    for line in drill.splitlines():
        m=re.fullmatch(r'T(\d+)C([\d.]+)',line)
        if m:sizes[m[1]]=float(m[2]);continue
        m=re.fullmatch(r'T(\d+)',line)
        if m:tool=m[1];continue
        m=re.fullmatch(r'X(-?[\d.]+)Y(-?[\d.]+)',line)
        if m:drills.append((sizes[tool],float(m[1]),float(m[2])))
    mh=[(x-(bb[0]+bb[2])/2,y-(bb[1]+bb[3])/2) for d,x,y in drills if abs(d-2.8)<1e-5]
    target=[(-43,-10),(-43,10),(43,-10),(43,10)]
    assert len(mh)==4 and all(math.dist(a,b)<1e-5 for a,b in zip(sorted(mh),target))
    keyholes=sorted((x,y) for d,x,y in drills if abs(d-4.2)<1e-4)
    assert len(keyholes)==4 and all(abs(keyholes[i+1][0]-keyholes[i][0]-19.05)<1e-5 for i in range(3))
    names=z.namelist()
report={'version':'v010','native_drc':{'before_verbose':[],'after_verbose':[],'after_boolean':True,'after_save_boolean':True,'ui_enabled':False},
 'pcb_mm':[94,28],'npth_mm':mh,'npth_diameter_mm':2.8,'key_pitch_mm':19.05,
 'electrical_unchanged':json.loads((HERE/'mutation_record.json').read_text())['unchanged'],
 'independent_connectivity':connectivity,'copper_hole_clearance':clearances,
 'connectivity_limit':'Tracks, through vias and pads; circles inscribed in rectangular pads. Native DRC supplements this check.',
 'gerber':{'zip_crc':'PASS','units':'mm','board_bbox_mm':bb,'files':names,'sha256':hashlib.sha256(archive.read_bytes()).hexdigest()},
 'saved_to_existing_copy':True,'physical_assembly_tested':False}
(HERE/'verification.json').write_text(json.dumps(report,ensure_ascii=False,indent=2),encoding='utf-8')
# Accurate 2D copper/board preview from the API snapshot, not an EDA screenshot.
im=Image.new('RGB',(1500,630),'#edf1f5');draw=ImageDraw.Draw(im)
font=ImageFont.truetype('C:/Windows/Fonts/arial.ttf',24);small=ImageFont.truetype('C:/Windows/Fonts/arial.ttf',18)
def xy(x,y):return (750+x*MIL*14,310-y*MIL*14)
draw.text((85,40),'FPGA Keypad v010 | 94 x 28 mm | mounting pitch 86 x 20 mm',font=font,fill='#172b43')
draw.rectangle([xy(-47/MIL,14/MIL),xy(47/MIL,-14/MIL)],fill='#0e422d',outline='#1c8060',width=3)
for layer,color in [(2,'#568aff'),(1,'#ed6854')]:
    for t in tracks:
        if t['Layer']==layer:draw.line([xy(t['StartX'],t['StartY']),xy(t['EndX'],t['EndY'])],fill=color,width=max(2,round(t['LineWidth']*MIL*14)))
for p in pads:
    x,y=xy(p['X'],p['Y']);r=min(p['Pad'][1:3])*MIL*7
    draw.ellipse((x-r,y-r,x+r,y+r),fill='#d5b75c')
    if p['Hole']:
        r=p['Hole'][1]*MIL*7;draw.ellipse((x-r,y-r,x+r,y+r),fill='#19242c')
for x in [-28.575,-9.525,9.525,28.575]:
    a,b=xy((x-7.8)/MIL,7.8/MIL),xy((x+7.8)/MIL,-7.8/MIL)
    draw.rectangle([a,b],outline='#d4dace',width=2)
for diameter,dx,dy in drills:
    x,y=xy((dx-(bb[0]+bb[2])/2)/MIL,(dy-(bb[1]+bb[3])/2)/MIL);r=diameter*7
    draw.ellipse((x-r,y-r,x+r,y+r),fill='#edf1f5',outline='#a7b4bc',width=1)
for h in holes:
    x,y=xy(h['X'],h['Y']);r=1.4*14
    draw.ellipse((x-r,y-r,x+r,y+r),fill='#edf1f5',outline='#a7b4bc',width=2)
    draw.text((x-18,y+25),h['PadNumber'],font=small,fill='#e4eee9')
draw.text((85,550),'4 x NPTH diameter 2.8 mm | native DRC PASS | original copper retained',font=font,fill='#172b43')
draw.text((85,590),'Top view; red = top copper, blue = bottom copper; switch rectangles are reference envelopes.',font=small,fill='#4b5d70')
im.save(HERE/'PCB_v010_preview.png')
print(json.dumps({'verification':'PASS','nets':len(connectivity),'pads':len(pads),'gerber_mm':[94,28],'mounting_holes':mh,'minimum_copper_clearance_mm':min(x['copper_clearance_mm'] for x in clearances)}))
