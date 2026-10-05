"""Losslessly pack only the two frozen formal ROM charts into one 512x18 ERAM."""
from pathlib import Path
import re,json,hashlib
root=Path(__file__).resolve().parents[1]
words=[0]*512;counts=[];sources=[]
for song,name in enumerate(('m2v_chart_rom.v','m2v_song02_chart_rom.v')):
    path=root/'src/hdl'/name;text=path.read_text(encoding='utf-8-sig')
    if song:text=text.split('end else begin',1)[0]
    found=re.findall(r"(?:7|10)'d(\d+):target=(?:21|23)'d(\d+)",text)
    assert len(found)==(84 if song==0 else 226)
    per_lane=[0]*4
    for key,sample in found:
        key,sample=int(key),int(sample);lane=key>>(8 if song else 5);index=key&((255) if song else 31)
        assert lane<4 and index<64 and sample%16==0
        encoded=sample//16
        assert 0<=encoded<(1<<18)
        words[(song<<8)|(lane<<6)|index]=encoded;per_lane[lane]+=1
    counts.append(per_lane);sources.append({'path':name,'sha256':hashlib.sha256(path.read_bytes()).hexdigest()})
path=root/'src/board/m2v_builtin_chart.hex';path.write_text(''.join(f'{v:05x}\n' for v in words),encoding='ascii')
print(json.dumps({'notes':sum(map(sum,counts)),'counts':counts,'sources':sources,'output_sha256':hashlib.sha256(path.read_bytes()).hexdigest()}))
