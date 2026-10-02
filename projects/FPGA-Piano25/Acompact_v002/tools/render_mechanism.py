"""Render native layout meshes with a depth buffer. No generative imagery."""
import json, struct, math, os
from pathlib import Path
import numpy as np
from PIL import Image,ImageDraw,ImageFont
R=Path(os.environ.get('PIANO_A_OUT','E:/FPGA_CAD/Piano25_Acompact_v002/cad'))
O=R/'previews';O.mkdir(exist_ok=True)
comps=json.loads((R/'components.json').read_text())
def triangles(p):
 data=p.read_bytes();n=struct.unpack('<I',data[80:84])[0]
 if len(data)==84+50*n:
  dt=np.dtype([('n','<f4',3),('v','<f4',(3,3)),('a','<u2')]);return np.frombuffer(data,offset=84,dtype=dt,count=n)['v'].astype(float)
 return np.array([list(map(float,l.split()[1:])) for l in data.decode().splitlines() if l.strip().startswith('vertex')]).reshape(-1,3,3)
mesh={c['name']:triangles(R/c['file']) for c in comps}
for view,elev,azim in [('assembled',32,-72),('top',90,-90),('inside',42,-70),('one_key',22,-18)]:
 e,a=map(math.radians,[elev,azim]);cam=np.array([math.cos(e)*math.cos(a),math.cos(e)*math.sin(a),math.sin(e)])
 right=np.array([-math.sin(a),math.cos(a),0]);up=np.cross(cam,right)
 polys=[]
 for c in comps:
  if view=='inside' and c['kind'] in ['key','cover']:continue
  if view=='one_key' and c['name'] not in ['white_48','black_49','switch_body_48','switch_body_49','stem_48','stem_49','pcb_0','tray_0','shaft_3x300','stop_screw_48','stop_screw_49']:continue
  facets=mesh[c['name']].copy()
  if view=='one_key' and c['kind'] in ['pcb','frame','shaft']:
   # Rendering crop only, not a manufactured part.
   facets[:,:,0]=np.clip(facets[:,:,0],10,33)
  if view=='inside':
   if c['kind']=='case' and c['name'].startswith(('side','front')):continue
  normals=np.cross(facets[:,1]-facets[:,0],facets[:,2]-facets[:,0]);normals/=np.maximum(np.linalg.norm(normals,axis=1)[:,None],1e-12)
  color=np.array([int(c['color'][i:i+2],16) for i in [1,3,5]])
  for t,n in zip(facets,normals):
   if n@cam<=1e-7:continue
   pts=np.column_stack([t@right,-t@up]);shade=.73+.27*max(0,n@np.array([-.2,-.5,.84]))
   polys.append((pts,t@cam,np.clip(color*shade,0,255).astype(np.uint8)))
 allp=np.concatenate([p[0] for p in polys]);mn=allp.min(0);mx=allp.max(0)
 W,H=(1600,690) if view!='one_key' else (1000,750)
 scale=min((W-100)/(mx[0]-mn[0]),(H-180)/(mx[1]-mn[1]));off=np.array([(W-scale*(mx[0]-mn[0]))/2,105])
 pixels=np.full((H,W,3),[241,239,234],np.uint8);zbuf=np.full((H,W),-np.inf)
 for pts,z,col in polys:
  ss=(pts-mn)*scale+off;lo=np.maximum(np.floor(ss.min(0)).astype(int),0);hi=np.minimum(np.ceil(ss.max(0)).astype(int),[W-1,H-1])
  if np.any(hi<lo):continue
  u,v,w=ss;den=(v[1]-w[1])*(u[0]-w[0])+(w[0]-v[0])*(u[1]-w[1])
  if abs(den)<1e-9:continue
  xx,yy=np.meshgrid(np.arange(lo[0],hi[0]+1)+.5,np.arange(lo[1],hi[1]+1)+.5)
  b0=((v[1]-w[1])*(xx-w[0])+(w[0]-v[0])*(yy-w[1]))/den
  b1=((w[1]-u[1])*(xx-w[0])+(u[0]-w[0])*(yy-w[1]))/den;b2=1-b0-b1
  zz=b0*z[0]+b1*z[1]+b2*z[2];reg=zbuf[lo[1]:hi[1]+1,lo[0]:hi[0]+1]
  yes=(b0>=-1e-8)&(b1>=-1e-8)&(b2>=-1e-8)&(zz>reg)
  reg[yes]=zz[yes];pixels[lo[1]:hi[1]+1,lo[0]:hi[0]+1][yes]=col
 im=Image.fromarray(pixels);d=ImageDraw.Draw(im)
 font=ImageFont.truetype('C:/Windows/Fonts/msyh.ttc',24);small=ImageFont.truetype('C:/Windows/Fonts/msyh.ttc',16)
 title={'assembled':'A 紧凑版 v002 / 实际机构模型','top':'25键 / 确定性俯视布局','inside':'内部排布 / 3块同版小PCB','one_key':'白键＋黑键 / 枢轴与可调止挡'}[view]
 d.text((40,24),title,fill='#29343a',font=font)
 d.text((40,63),'303 × 96 × 41.8 mm（含脚垫，不含线尾） · 19 mm 白键节距',fill='#5c6365',font=small)
 d.text((40,H-47),'工程样机：金属共轴、螺钉固定、上下限位；需完成首件试按与止挡校准。',fill='#5c6365',font=small)
 im.save(O/(view+'.png'))
print('PASS_RENDERED_FOUR_CAD_LAYOUT_VIEWS')
