"""Package current verified artifacts, excluding active SolidWorks lock files."""
import json,hashlib,shutil,zipfile
from pathlib import Path
root=Path(__file__).resolve().parent;repo=root.parents[2]
guide=(repo/'docs/25键钢琴_v006_SolidWorks机构修正与装配_2026-09-30.md').read_text(encoding='utf-8-sig')
guide=guide.replace('../projects/FPGA-Piano25/Acompact_v006/','').replace('25键钢琴_v005_五板试制材料清单_2026-09-30.md','ELECTRICAL_BOM_zh.md')
(root/'ASSEMBLY_zh.md').write_text(guide,encoding='utf-8')
bom=(repo/'docs/25键钢琴_v005_五板试制材料清单_2026-09-30.md').read_text(encoding='utf-8-sig')
electrical=bom[bom.index('## 可以先做的五板电气试制'):bom.index('## 接线、固定与打印件')]
electrical=electrical.replace('../projects/FPGA-Piano25/Acompact_v005/pcb/','pcb_reference/').replace('25键钢琴_v005_五板同版长柄微动设计_2026-09-30.md','ASSEMBLY_zh.md')
wiring='|材料|数量|说明|\n|---|---:|---|\n'+'\n'.join(line for line in bom.splitlines() if line.startswith('|') and any(s in line for s in ('XHP-6','SXH-001T','6 芯柔性线','开发板端')))
wiring=wiring.replace('25键钢琴_v005_五板同版长柄微动设计_2026-09-30.md','ASSEMBLY_zh.md')
text='# 电气材料与线束：沿用v005\n\n机械件用 [v006装配说明](ASSEMBLY_zh.md)。开关代理封装尚未用实物核对；PCB是电气/孔位试板，整机价格未确认。\n\n'+electrical+'\n## 线束\n\n'+wiring+'\n\nM0/M1不装B0；M2/M3不装B1；M4不装B2。每板W0/W1/W2全装，C2均不装。\n\nHX4S20C J1：29=3V3，30/12=GND，5=CLK，6=LOAD_N，7=DATA；11脚5V不接。\n'
(root/'ELECTRICAL_BOM_zh.md').write_text(text,encoding='utf-8')
(root/'pcb_reference').mkdir(exist_ok=True)
gerber=repo/'projects/FPGA-Piano25/Acompact_v005/pcb/piano25_v005_beautified_57x96_gerber.zip'
shutil.copy2(gerber,root/'pcb_reference'/gerber.name)
files=[p for p in root.rglob('*') if p.is_file() and 'delivery' not in p.relative_to(root).parts and '__pycache__' not in p.parts and not p.name.startswith('~$') and p.name!='artifact_manifest.json']
manifest=[{'path':p.relative_to(root).as_posix(),'bytes':p.stat().st_size,'sha256':hashlib.sha256(p.read_bytes()).hexdigest()} for p in sorted(files)]
(root/'artifact_manifest.json').write_text(json.dumps(manifest,ensure_ascii=False,indent=2),encoding='utf-8')
(root/'delivery').mkdir(exist_ok=True)
target=root/'delivery/Piano25_v006_mechanical_prototype_20260930.zip'
with zipfile.ZipFile(target,'w',zipfile.ZIP_DEFLATED) as z:
    for p in files+[root/'artifact_manifest.json']:z.write(p,p.relative_to(root).as_posix())
with zipfile.ZipFile(target) as z:assert z.testzip() is None
digest=hashlib.sha256(target.read_bytes()).hexdigest()
(root/'delivery/SHA256.txt').write_text(digest+'  '+target.name+'\n',encoding='utf-8')
print('RELEASE',len(files)+1,'files',target.stat().st_size,'bytes',digest,flush=True)
