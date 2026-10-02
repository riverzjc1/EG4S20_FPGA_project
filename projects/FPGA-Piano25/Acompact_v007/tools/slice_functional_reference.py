"""Local Bambu CLI reference, not printer-ready vendor G-code or a price quote."""
import argparse,json,os,re,subprocess,zipfile
from pathlib import Path
p=argparse.ArgumentParser();p.add_argument('--cad',default='E:/FPGA_CAD/Piano25_Acompact_v007')
p.add_argument('--app',default='E:/Program Files/Bambu Studio/bambu-studio.exe')
p.add_argument('--resources',default='E:/Program Files/Bambu Studio/resources/profiles/BBL')
p.add_argument('--prepare-only',action='store_true');a=p.parse_args()
cad=Path(a.cad);out=cad/'slice_reference';out.mkdir(exist_ok=True)
profiles=Path(a.resources);index={f.stem:f for f in profiles.rglob('*.json')};cache={}

def flattened(name):
    if name in cache:return dict(cache[name])
    data=json.loads(index[name].read_text(encoding='utf-8'))
    base=flattened(data['inherits']) if data.get('inherits') else {}
    for include in data.get('include',[]):base.update(flattened(include))
    base.update(data);base.pop('inherits',None);base.pop('include',None)
    cache[name]=base
    return dict(base)

machine=flattened('Bambu Lab A1 0.4 nozzle')
process=flattened('0.20mm Standard @BBL A1')
process.update({'layer_height':'0.2','wall_loops':'4','top_shell_layers':'5','bottom_shell_layers':'5',
                'sparse_infill_density':'20%','brim_type':'outer_only','brim_width':'3','enable_support':'0'})
filaments={'PLA':flattened('Bambu PLA Basic @BBL A1'),
           'PETG':flattened('Bambu PETG HF @BBL A1')}
def save(name,data):
    file=out/f'{name}.json';file.write_text(json.dumps(data,indent=2),encoding='utf-8');return file
machinefile=save('machine_full',machine)
for name,data in filaments.items():save(f'filament_{name}_full',data)
save('process_full',process)
if a.prepare_only:
    print(json.dumps({'status':'PROFILES_PREPARED_NOT_SLICED','keys':[len(machine),len(process)],
                      'filament_density':[x.get('filament_density') for x in filaments.values()]}));raise SystemExit

manifest=json.loads((cad/'print_packet'/'print_manifest.json').read_text())
results=[]
for item in manifest:
    part=item['part'];folder=out/part;folder.mkdir(exist_ok=True)
    material='PLA'
    settings=dict(process);settings['sparse_infill_density']='25%' if material=='PETG' else '20%'
    if item.get('support_candidate'):settings.update({'enable_support':'1','support_on_build_plate_only':'0' if part=='rear_cassette' else '1'})
    processfile=save('process_current',settings)
    command=[a.app,'--arrange','1','--load-settings',f'{machinefile};{processfile}',
             '--load-filaments',str(out/f'filament_{material}_full.json'),
             '--curr-bed-type','Textured PEI Plate','--slice','0','--debug','2',
             '--outputdir',str(folder),'--export-3mf','reference.3mf',str(cad/'print_packet'/item['file'])]
    run=subprocess.run(command,cwd=folder,capture_output=True,text=True,encoding='utf-8',errors='replace',
                       timeout=180,creationflags=subprocess.CREATE_NO_WINDOW if os.name=='nt' else 0)
    (folder/'cli-output.txt').write_text(run.stdout+'\n'+run.stderr,encoding='utf-8')
    record={'part':part,'quantity':item['quantity'],'material':material,'exit_code':run.returncode,
            'command':command,'status':'NOT_CONFIRMED','filament_density':filaments[material].get('filament_density')}
    archive=folder/'reference.3mf'
    if archive.exists():
        with zipfile.ZipFile(archive) as z:
            for file in z.namelist():
                if file.endswith('.gcode'):
                    code=z.read(file).decode('utf-8',errors='replace')
                    mass=re.search(r';\s*total filament used \[g\]\s*=\s*([0-9.]+)',code)
                    if not mass:mass=re.search(r';\s*filament used \[g\]\s*=\s*([0-9.]+)',code)
                    if not mass:mass=re.search(r';\s*total filament weight \[g\]\s*[:=]\s*([0-9.]+)',code)
                    if mass:record.update({'status':'SLICED_LOCAL_REFERENCE','single_piece_g':float(mass.group(1))})
                    (folder/'weight-comments.txt').write_text('\n'.join(line for line in code.splitlines()
                      if line.startswith(';') and re.search(r'total filament|filament.*used|print.*time',line)),encoding='utf-8')
    resultfile=folder/'result.json'
    if record['status']=='SLICED_LOCAL_REFERENCE' and resultfile.exists():
        result=json.loads(resultfile.read_text(encoding='utf-8'))
        assert result['return_code']==0 and len(result['sliced_plates'])==1,result
        plate=result['sliced_plates'][0]
        detailed_mass=sum(f['total_used_g'] for f in plate['filaments'])
        assert abs(detailed_mass-record['single_piece_g'])<.02,(part,detailed_mass,record['single_piece_g'])
        assert result['wall_loops']==4 and abs(result['layer_height']-.2)<1e-5,result
        assert result['sparse_infill_density']==(25 if material=='PETG' else 20),result
        record.update({'single_piece_g':detailed_mass,'estimated_seconds':plate['total_predication'],
                       'slice_warnings':plate['warning_message'],'result_parameters_confirmed':True})
    results.append(record);(out/'weight_results.json').write_text(json.dumps(results,indent=2),encoding='utf-8')
    print(json.dumps({k:v for k,v in record.items() if k not in ('command',)},ensure_ascii=False),flush=True)
    if record['status']!='SLICED_LOCAL_REFERENCE':raise RuntimeError('CLI did not confirm a slice; do not invent mass.')
total=sum(r['quantity']*r['single_piece_g'] for r in results)
save('summary',{'status':'SLICED_LOCAL_REFERENCE_ONLY','printed_pieces':sum(r['quantity'] for r in results),'total_g':round(total,2),
               'parts':results,'includes':'single-piece brim/support estimates; not vendor batching or measured mass',
               'not_validated':'printer execution, physical strength/fit, actual vendor price'})
print('REFERENCE_TOTAL_G',round(total,2),flush=True)

