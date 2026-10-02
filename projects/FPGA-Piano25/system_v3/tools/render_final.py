"""Engineering previews from actual STL triangles and assembly placements.
No generated product imagery; proxies remain proxies. Also 1:1 base drill PDF.
"""
import json,os
from pathlib import Path
import numpy as np,struct,math
from PIL import Image
from reportlab.pdfgen import canvas
from reportlab.lib.units import mm
ROOT=Path(os.environ.get('PIANO25_OUTPUT_DIR','E:/FPGA_CAD/Piano25_system_v3/final_cli'))
OUT=ROOT/'previews';OUT.mkdir(exist_ok=True)
instances=json.loads((ROOT/'instances.json').read_text())
palette={'white_short':'#f5f4ee','black_left':'#252831','black_right':'#252831',
 'module_frame_r2':'#718392','white_keeper':'#6a7d8b','black_keeper':'#6a7d8b',
 'base_reference':'#ad9473','pcb_proxy':'#287f5e','switch_housing_proxy':'#adb6bb',
 'stem_proxy':'#cf4c43','header_proxy':'#33333d','plug_proxy':'#4b4b55',
 'lower_spacer':'#949ea8','diode_proxy':'#bc8a55','resistor_proxy':'#819897',
 'bolt_m3x20_proxy':'#aebbc5','nut_m3_proxy':'#aebbc5','rubber_foot_proxy':'#33333d'}
def triangles(path):
 data=path.read_bytes()
 count=struct.unpack('<I',data[80:84])[0] if len(data)>=84 else 0
 if len(data)==84+50*count:
  dtype=np.dtype([('normal','<f4',3),('vertices','<f4',(3,3)),('attribute','<u2')])
  return np.frombuffer(data,offset=84,dtype=dtype,count=count)['vertices'].astype(float)
 vertices=[list(map(float,line.split()[1:])) for line in data.decode('ascii').splitlines() if line.strip().startswith('vertex')]
 return np.array(vertices).reshape(-1,3,3)
meshes={p:triangles(ROOT/(p+'.stl')) for p in {i['part'] for i in instances}}
for view,elev,azim in [('assembly_iso',32,-64),('assembly_top',90,-90),('module_exploded',24,-64)]:
 e,a=math.radians(elev),math.radians(azim)
 camera=np.array([math.cos(e)*math.cos(a),math.cos(e)*math.sin(a),math.sin(e)])
 right=np.array([-math.sin(a),math.cos(a),0]);up=np.cross(camera,right)
 polygons=[]
 for p in instances:
  if view=='module_exploded' and p['module']!=0:continue
  shift=np.array([p['x'],p['y'],p['z']])
  if view=='module_exploded':
   shift[2]+={'pcb_proxy':5,'switch_housing_proxy':18,'stem_proxy':18,
       'module_frame_r2':22,'white_short':46,'black_left':46,'black_right':46,
       'white_keeper':67,'black_keeper':67,'header_proxy':5,'plug_proxy':60,
       'diode_proxy':5,'resistor_proxy':5}.get(p['part'],0)
  facets=meshes[p['part']]+shift
  normals=np.cross(facets[:,1]-facets[:,0],facets[:,2]-facets[:,0]);normals/=np.maximum(np.linalg.norm(normals,axis=1)[:,None],1e-12)
  base=np.array([int(palette[p['part']][i:i+2],16) for i in (1,3,5)])
  for triangle,normal in zip(facets,normals):
   if normal@camera<=1e-6:continue
   projected=np.column_stack([triangle@right,-triangle@up])
   shade=.68+.32*max(0,normal@np.array([.25,-.4,.88]))
   color='#'+''.join(f'{int(v):02x}' for v in np.clip(base*shade,0,255))
   polygons.append((float(triangle.mean(axis=0)@camera),projected,color,triangle@camera))
 points=np.concatenate([p[1] for p in polygons]);minimum=points.min(axis=0);maximum=points.max(axis=0)
 width,height=(1800,650) if view!='module_exploded' else (1000,1200)
 scale=min((width-100)/(maximum[0]-minimum[0]),(height-160)/(maximum[1]-minimum[1]))
 offset=np.array([(width-scale*(maximum[0]-minimum[0]))/2,95+(height-160-scale*(maximum[1]-minimum[1]))/2])
 paths=[]
 # Pixel depth buffer avoids average-depth triangle sorting artifacts on keys.
 pixels=np.full((height,width,3),[244,246,248],dtype=np.uint8)
 zbuffer=np.full((height,width),-np.inf)
 for depth,pts,color,vertex_depth in sorted(polygons,key=lambda p:p[0]):
  screen=(pts-minimum)*scale+offset
  paths.append('<polygon points="'+ ' '.join(f'{x:.2f},{y:.2f}' for x,y in screen)+'" fill="'+color+'" stroke="'+color+'" stroke-width="0.55"/>')
  low=np.maximum(np.floor(screen.min(axis=0)).astype(int),0)
  high=np.minimum(np.ceil(screen.max(axis=0)).astype(int),[width-1,height-1])
  if np.any(high<low):continue
  u,v,w=screen
  denominator=(v[1]-w[1])*(u[0]-w[0])+(w[0]-v[0])*(u[1]-w[1])
  if abs(denominator)<1e-9:continue
  xx,yy=np.meshgrid(np.arange(low[0],high[0]+1)+.5,np.arange(low[1],high[1]+1)+.5)
  b0=((v[1]-w[1])*(xx-w[0])+(w[0]-v[0])*(yy-w[1]))/denominator
  b1=((w[1]-u[1])*(xx-w[0])+(u[0]-w[0])*(yy-w[1]))/denominator;b2=1-b0-b1
  z=b0*vertex_depth[0]+b1*vertex_depth[1]+b2*vertex_depth[2]
  region=zbuffer[low[1]:high[1]+1,low[0]:high[0]+1]
  selected=(b0>=-1e-8)&(b1>=-1e-8)&(b2>=-1e-8)&(z>region)
  region[selected]=z[selected]
  pixels[low[1]:high[1]+1,low[0]:high[0]+1][selected]=[int(color[i:i+2],16) for i in (1,3,5)]
 svg=f'<svg xmlns="http://www.w3.org/2000/svg" width="{width}" height="{height}" viewBox="0 0 {width} {height}"><rect width="100%" height="100%" fill="#f4f6f8"/>'
 svg+='<text x="40" y="48" font-family="Arial" font-size="26" fill="#243648">PIANO25 v3 | actual CAD geometry</text>'
 svg+='<text x="40" y="77" font-family="Arial" font-size="17" fill="#536675">5 x 66 x 70 mm PCBs; overall 330 x 78 x 50.6 mm</text>'
 svg+=''.join(paths)+f'<text x="40" y="{height-28}" font-family="Arial" font-size="16" fill="#536675">Digital prototype. Hardware models are envelope proxies; physical fit is not verified.</text></svg>'
 (OUT/(view+'.svg')).write_text(svg,encoding='utf-8')
 # Labels are vector overlaid in the companion .svg. PNG geometry is z-buffered.
 from PIL import ImageDraw,ImageFont
 image=Image.fromarray(pixels);draw=ImageDraw.Draw(image)
 font=ImageFont.truetype('C:/Windows/Fonts/arial.ttf',26);small=ImageFont.truetype('C:/Windows/Fonts/arial.ttf',17)
 draw.text((40,24),'PIANO25 v3 | actual CAD geometry',fill='#243648',font=font)
 draw.text((40,60),'5 x 66 x 70 mm PCBs; overall 330 x 78 x 50.6 mm',fill='#536675',font=small)
 draw.text((40,height-43),'Digital prototype. Hardware models are envelopes; physical fit is not verified.',fill='#536675',font=small)
 image.save(OUT/(view+'.png'))
# A3 accommodates 330 mm width without splitting; all dimensions literal mm.
pdf=canvas.Canvas(str(OUT/'base_drill_1to1_A3.pdf'),pagesize=(420*mm,297*mm))
pdf.setFont('Helvetica',12);pdf.drawString(30*mm,270*mm,'PIANO25 v3: 330 x 78 x 3 mm base drilling reference, scale 1:1')
pdf.drawString(30*mm,261*mm,'Print Actual Size / 100%, no fit-to-page. Verify 50 mm scale before drilling.')
pdf.translate(30*mm,130*mm);pdf.rect(0,0,330*mm,78*mm)
for m in range(5):
 for x,y in [(3.5,3.5),(62.5,3.5),(3.5,66.5),(62.5,66.5)]:
  X=(x+66*m)*mm;Y=(78-y)*mm
  pdf.circle(X,Y,1.6*mm);pdf.line(X-3*mm,Y,X+3*mm,Y);pdf.line(X,Y-3*mm,X,Y+3*mm)
pdf.line(0,-15*mm,50*mm,-15*mm);pdf.line(0,-17*mm,0,-13*mm);pdf.line(50*mm,-17*mm,50*mm,-13*mm)
pdf.drawString(10*mm,-22*mm,'50 mm check');pdf.drawString(0,-32*mm,'20 holes: nominal 3.2 mm. Test M3 fastener fit; do not use this template for PCB fabrication.')
pdf.showPage();pdf.save()
print('PREVIEWS_GENERATED',OUT)
