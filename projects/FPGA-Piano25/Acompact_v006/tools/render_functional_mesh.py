"""Render actual SolidWorks-exported meshes; printed parts only, no invented geometry."""
import json,struct
from pathlib import Path
import numpy as np
from PIL import Image,ImageDraw
root=Path('E:/FPGA_CAD/Piano25_Acompact_v006')
printed={i['part'] for i in json.loads((root/'print_packet/print_manifest.json').read_text())}
meta=json.loads((root/'assembly_components.json').read_text(encoding='utf-8'))
camera=np.array([.32,-.62,.72]);camera/=np.linalg.norm(camera)
right=np.cross([0,0,1],camera);right/=np.linalg.norm(right);up=np.cross(camera,right)
light=np.array([-.25,-.35,.9]);light/=np.linalg.norm(light)
triangles=[];colors=[]
for c in meta['inserted']:
    stem=c['stem']
    if stem not in printed:continue
    b=(root/f'{stem}.STL').read_bytes();n=struct.unpack('<I',b[80:84])[0]
    dt=np.dtype([('normal','<f4',3),('v','<f4',(3,3)),('attr','<u2')])
    a=np.frombuffer(b,offset=84,dtype=dt,count=n)['v'].astype(float)+np.array(c['xyz'])
    nn=np.cross(a[:,1]-a[:,0],a[:,2]-a[:,0]);nn/=np.maximum(np.linalg.norm(nn,axis=1)[:,None],1e-10)
    keep=nn@camera>1e-7
    a=a[keep];nn=nn[keep]
    base=np.array([238,236,228] if stem.startswith('white') else [38,40,45] if stem.startswith('black') else [60,65,72])
    shade=.60+.40*np.maximum(nn@light,0)
    triangles.extend(a);colors.extend(np.clip(base*shade[:,None],0,255).astype('uint8'))
a=np.array(triangles);rgb=np.array(colors)
xy=np.stack([a@right,a@up],axis=-1)
mn=xy.min((0,1));mx=xy.max((0,1));scale=min(1440/(mx[0]-mn[0]),830/(mx[1]-mn[1]))
xy=(xy-(mn+mx)/2)*scale;xy[:,:,0]+=800;xy[:,:,1]=475-xy[:,:,1]
depth=a@camera
canvas=np.empty((1000,1600,3),dtype='uint8');canvas[:]=(246,247,249)
zbuffer=np.full((1000,1600),-np.inf,dtype='float32')
for i,p in enumerate(xy):
    xlo=max(0,int(np.floor(p[:,0].min())));xhi=min(1599,int(np.ceil(p[:,0].max())))
    ylo=max(0,int(np.floor(p[:,1].min())));yhi=min(999,int(np.ceil(p[:,1].max())))
    if xlo>xhi or ylo>yhi:continue
    denom=(p[1,1]-p[2,1])*(p[0,0]-p[2,0])+(p[2,0]-p[1,0])*(p[0,1]-p[2,1])
    if abs(denom)<1e-8:continue
    xx,yy=np.meshgrid(np.arange(xlo,xhi+1)+.5,np.arange(ylo,yhi+1)+.5)
    w0=((p[1,1]-p[2,1])*(xx-p[2,0])+(p[2,0]-p[1,0])*(yy-p[2,1]))/denom
    w1=((p[2,1]-p[0,1])*(xx-p[2,0])+(p[0,0]-p[2,0])*(yy-p[2,1]))/denom
    w2=1-w0-w1
    zd=w0*depth[i,0]+w1*depth[i,1]+w2*depth[i,2]
    buf=zbuffer[ylo:yhi+1,xlo:xhi+1]
    mask=(w0>=-1e-6)&(w1>=-1e-6)&(w2>=-1e-6)&(zd>buf)
    buf[mask]=zd[mask];canvas[ylo:yhi+1,xlo:xhi+1][mask]=rgb[i]
img=Image.fromarray(canvas);draw=ImageDraw.Draw(img)
draw.text((35,960),'v006 | actual SolidWorks STL exports | printed parts shown',fill=(65,68,75))
img.save(root/'piano25_printed_parts_preview.png')
print('RENDERED',len(a),'visible triangles',flush=True)
