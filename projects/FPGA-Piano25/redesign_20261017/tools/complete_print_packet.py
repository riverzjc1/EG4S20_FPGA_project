"""Reuse installed X1C/PETG profiles; build and actually slice local 3MFs."""
from pathlib import Path
import json,struct,copy,zipfile,subprocess,shutil,hashlib,sys
from xml.etree import ElementTree as ET
import numpy as np
complete_module='--complete-module' in sys.argv
full_repair='--full-repair' in sys.argv
if complete_module == full_repair:
 raise SystemExit('Choose --complete-module (M0 v05) or --full-repair (remaining v06); legacy jobs are retired.')
R=Path(__file__).resolve().parents[1];P=R/'print_packet';E=R/'evidence'
W=R/'build'/('M0_v05' if complete_module else 'Full_v06');W.mkdir(parents=True,exist_ok=True)
manifest=json.loads((P/'print_manifest.json').read_text(encoding='utf-8'))
if complete_module:
 fix=json.loads((E/'m0_stop_fix_20261019.json').read_text())
 for row in manifest:
  if row['part']=='guided_rear_stop_v03':
   row.update(file='guided_rear_stop_M0_v05.stl',source_volume_mm3=fix['cleaned_volume_mm3'])
by={r['part']:r for r in manifest}
if full_repair:
 fix=json.loads((E/'full_structure_v06.json').read_text())
 by['guided_rear_stop_v03'].update(file='guided_rear_stop_v06.stl',source_volume_mm3=fix['stop_volume_mm3'])
dt=np.dtype([('n','<f4',3),('v','<f4',(3,3)),('a','<u2')]);meshreport=[]
for r in manifest:
 b=(P/r['file']).read_bytes();n=struct.unpack('<I',b[80:84])[0];assert len(b)==84+50*n
 a=np.frombuffer(b,dt,count=n,offset=84)['v'].astype(float);v,ix=np.unique(np.round(a.reshape(-1,3),5),axis=0,return_inverse=True);f=ix.reshape(-1,3)
 edges=np.sort(np.concatenate([f[:,[0,1]],f[:,[1,2]],f[:,[2,0]]]),axis=1);counts=np.unique(edges,axis=0,return_counts=True)[1]
 vol=float(np.einsum('ij,ij->i',a[:,0],np.cross(a[:,1],a[:,2])).sum()/6)
 assert np.all(counts==2) and vol>0,(r['part'],'nonmanifold')
 # Watertight meshes may still contain disconnected floating solids.
 parent=np.arange(len(v))
 def root(i):
  while parent[i]!=i:
   parent[i]=parent[parent[i]];i=parent[i]
  return i
 for ia,ib,ic in f:
  ra,rb,rc=root(ia),root(ib),root(ic);parent[rb]=ra;parent[rc]=ra
 components=len({root(i) for i in range(len(v))})
 if r['part'].startswith(('open_base','guided_rear_stop','removable_bearing','module_join')):
  assert components==1,(r['file'],'disconnected solid components',components)
 r['bounds_mm']=(a.max((0,1))-a.min((0,1))).tolist()
 if 'source_volume_mm3' in r:assert abs(vol/r['source_volume_mm3']-1)<.005,(r['part'],vol,r['source_volume_mm3'])
 meshreport.append({'part':r['part'],'file':r['file'],'connected_components':components,'watertight':True,'volume_mm3':vol,'triangles':n,'bounds_mm':r['bounds_mm'],'sha256':hashlib.sha256(b).hexdigest()})
 shutil.copy2(P/r['file'],W/r['file'])
(E/('full_v06_mesh_checks.json' if full_repair else 'complete_module_mesh_checks.json' if complete_module else 'complete_mesh_checks.json')).write_text(json.dumps(meshreport,indent=2))
if not complete_module and not full_repair:(P/'print_manifest.json').write_text(json.dumps(manifest,ensure_ascii=False,indent=2),encoding='utf-8')
proc=json.loads((P/'profiles/process_no_inner.json').read_text());proc.update(wall_loops='4',sparse_infill_density='25%',sparse_infill_pattern='gyroid',brim_type='outer_only',brim_width='5')
(W/'process.json').write_text(json.dumps(proc,indent=2))
def obj(n,x,y):
 r=by[n];return {'path':str(W/r['file']),'count':1,'filaments':[r['filament']],'pos_x':[x],'pos_y':[y],'pos_z':[0],'print_params':{'enable_support':'0' if r['support']=='none' else '1','support_type':'normal(auto)','support_on_build_plate_only':'0' if full_repair and n=='guided_rear_stop_v03' else '1','support_style':'snug','support_threshold_angle':'20','support_top_z_distance':'0.3','support_bottom_z_distance':'0.3','support_object_xy_distance':'0.5','support_base_pattern_spacing':'3','support_interface_spacing':'0.7','support_interface_top_layers':'2','support_remove_small_overhang':'1','bridge_no_support':'1'}}
def plate(name,objects):return {'plate_name':name,'need_arrange':False,'objects':objects,'plate_params':{'print_sequence':'by layer'}}
trial={'plates':[plate('Trial_1_Module_4_Parts',[obj('open_base_v04',35,35),obj('guided_rear_stop_v03',120,140),obj('removable_bearing_v04',130,65),obj('removable_bearing_v04',155,65)])]}
full={'plates':[plate('A_Bases_3',[obj('open_base_v04',x,39) for x in (25,99.4,173.8)]),plate('B_Bases_1' if full_repair else 'B_Bases_2',[obj('open_base_v04',x,39) for x in ((90,) if full_repair else (50,135))])]}
smalls=[obj('guided_rear_stop_v03',25+(i%3)*74.4,30+(i//3)*45) for i in range(4 if full_repair else 5)]
smalls += [obj('removable_bearing_v04',20+i*22,125) for i in range(8 if full_repair else 10)]
smalls += [obj('module_join_v03',35+(i%4)*55,185+(i//4)*28) for i in range(8)]
full['plates'].append(plate('C_Stops4_Bearings8_Joins8' if full_repair else 'C_Stops5_Bearings10_Joins8',smalls))
whites=[r['part'] for r in manifest if r['part'].startswith('white') for _ in range(r['print_quantity'])]
blacks=[r['part'] for r in manifest if r['part'].startswith('black') for _ in range(r['print_quantity'])]
for i in range(0,len(whites),8):
 names=whites[i:i+8];span=sum(by[n]['bounds_mm'][0] for n in names)+12*(len(names)-1);x=(256-span)/2;objects=[]
 for n in names:objects.append(obj(n,x,57));x+=by[n]['bounds_mm'][0]+12
 full['plates'].append(plate('D_White_Remaining_'+str(i//8+1),objects))
full['plates'].append(plate('E_Black_Remaining_8',[obj(n,80+(i%4)*27,24+(i//4)*112) for i,n in enumerate(blacks)]))
# A complete test assembly reuses the user's five physical keys.
module=trial
ns={'m':'http://schemas.microsoft.com/3dmanufacturing/core/2015/02'};ET.register_namespace('',ns['m']);ET.register_namespace('p','http://schemas.microsoft.com/3dmanufacturing/production/2015/06')
import os
app=os.environ.get('BAMBU_STUDIO_EXE','E:/Program Files/Bambu Studio/bambu-studio.exe')
def run(args,log):
 p=subprocess.run([app]+args,capture_output=True,text=True,encoding='utf-8',errors='replace',cwd=str(Path(app).parent),timeout=900)
 log.write_text(p.stdout+'\n'+p.stderr,encoding='utf-8');return p
def paint(path):
 with zipfile.ZipFile(path) as z:payload={n:z.read(n) for n in z.namelist()}
 tree=ET.fromstring(payload['3D/3dmodel.model']);meta=ET.fromstring(payload['Metadata/model_settings.config']);objs={o.get('id'):o for o in tree.findall('m:resources/m:object',ns)};summary=[]
 for o in meta.findall('object'):
  md={m.get('key'):m.get('value') for m in o.findall('metadata')};name=md.get('name','')
  kind='stop' if 'guided_rear_stop' in name else 'bearing' if 'removable_bearing_v04' in name else None
  if not kind:continue
  comp=objs[o.get('id')].find('m:components/m:component',ns);fn=comp.get('{http://schemas.microsoft.com/3dmanufacturing/production/2015/06}path').lstrip('/')
  sub=ET.fromstring(payload[fn]);mesh=sub.find('.//m:mesh',ns);v=np.array([[float(p.get(k)) for k in ('x','y','z')] for p in mesh.findall('m:vertices/m:vertex',ns)]);v-=v.min(0);forced=0
  for t in mesh.findall('m:triangles/m:triangle',ns):
   a=v[[int(t.get(k)) for k in ('v1','v2','v3')]];normal=np.cross(a[1]-a[0],a[2]-a[0]);normal/=max(1e-12,np.linalg.norm(normal))
   yes=normal[2]<-.99 and np.all(abs(a[:,2]-(24.8 if kind=='stop' else 20.6))<.005)
   if full_repair and kind=='stop' and normal[2]<-.99 and np.all(abs(a[:,2]-10.7)<.005):
    yes=yes or a[:,0].max()<4.31 or a[:,0].min()>55.09
   t.set('paint_supports','4' if yes else '8');forced+=int(yes)
  assert forced>0,(name,'no forced exterior support')
  payload[fn]=ET.tostring(sub,encoding='utf-8',xml_declaration=True);summary.append({'object':name,'forced_triangles':forced,'blocked_other_faces':True})
 with zipfile.ZipFile(path,'w',zipfile.ZIP_DEFLATED) as z:
  for n,b in payload.items():z.writestr(n,b)
 return summary
audits=[]
jobs=[('04_Full_Remaining_v06_X1C_PETG',full)] if full_repair else [('03_Complete_5Key_Module_X1C_PETG',module)] if complete_module else [('01_Trial_Module_X1C_PETG',trial),('02_Full25_Remaining_X1C_PETG',full)]
for label,spec in jobs:
 specpath=W/(label+'.json');specpath.write_text(json.dumps(spec,indent=2));filename=label+'.3mf';project=W/filename
 if True:  # Rebuild from the current meshes, including assembly-path reliefs.
  run(['--load-assemble-list',str(specpath),'--load-settings',str(P/'profiles/machine_X1C.json')+';'+str(W/'process.json'),'--load-filaments',str(P/'profiles/PETG_white.json')+';'+str(P/'profiles/PETG_black.json'),'--curr-bed-type','Textured PEI Plate','--outputdir',str(W),'--export-3mf',filename],W/(label+'_build.log'))
 assert project.exists()
 paints=paint(project);check=W/('slice_'+label);check.mkdir(exist_ok=True);print('SLICING',label,len(spec['plates']),flush=True)
 run(['--arrange','0','--slice','0','--outputdir',str(check),'--export-3mf',filename,str(project)],check/'slice.log')
 result=json.loads((check/'result.json').read_text());assert result['return_code']==0,result
 assert len(result['sliced_plates'])==len(spec['plates'])
 with zipfile.ZipFile(check/filename) as z:assert z.testzip() is None
 shutil.copy2(check/filename,P/filename)
 audits.append({'file':filename,'painted_objects':paints,'result':result,'warnings':[p.get('warning_message') for p in result['sliced_plates'] if p.get('warning_message')],'machine_send':False})
 (E/('full_v06_slicing.json' if full_repair else 'complete_module_slicing.json' if complete_module else 'complete_slicing.json')).write_text(json.dumps(audits,indent=2),encoding='utf-8');print('SLICE_COMPLETE',label,flush=True)
