from pathlib import Path
import hashlib,json,zipfile
HERE=Path(__file__).resolve().parent
files=[HERE/'README.md',HERE/'build_full_case.py',HERE/'cad_utils.py',HERE/'check_exports.py',HERE/'render_full_case.py']
for pattern in ('*_v009.3mf','*_v009.step','*_v009_mm.stl','*_v009.png'):
    files.extend((HERE/'mechanical').glob(pattern))
files.extend(HERE/'mechanical'/n for n in ('FullCover_v009.FCStd','verification.json','export_readback.json'))
files.extend(HERE.parent/'v007/pcb'/n for n in ('PCB_mechanical_contract_v007.json','PCB_mechanical_v007_94x28_NPTH2p8.dxf','PCB_mounting_holes_v007_mm.csv','README_PCB_v007.md'))
files.extend([HERE.parent/'v007/docs/MATERIALS_AND_WIRING.md',HERE.parent/'v001/sources/kailh_red.pdf'])
# Rebuildability of the inherited component envelopes.
files.append(HERE.parent/'v003/glue_open_base/verification.json')
files.append(HERE.parent/'v008/build_enclosure.py')
manifest={str(f.relative_to(HERE.parent)).replace('\\','/'):{'bytes':f.stat().st_size,'sha256':hashlib.sha256(f.read_bytes()).hexdigest()} for f in files}
archive=HERE/'FPGA_Keypad_FullCover_v009.zip'
with zipfile.ZipFile(archive,'w',zipfile.ZIP_DEFLATED) as z:
    for f in files:z.write(f,str(f.relative_to(HERE.parent)))
    z.writestr('manifest.json',json.dumps(manifest,ensure_ascii=False,indent=2))
with zipfile.ZipFile(archive) as z:
    assert z.testzip() is None
    for name,info in manifest.items():assert hashlib.sha256(z.read(name)).hexdigest()==info['sha256']
print(json.dumps({'archive':str(archive),'files':len(files),'bytes':archive.stat().st_size,'integrity':'PASS'}))
