"""Copy six REAL native plates; compress only cut deadlines for S4 runtime."""
import argparse,hashlib,json,struct
from pathlib import Path
p=argparse.ArgumentParser();p.add_argument('--payload',type=Path,required=True);p.add_argument('--out',type=Path,required=True);a=p.parse_args()
source=a.payload.read_bytes();size=1801*512
if len(source)!=48*size:raise ValueError('Expected production 48-plate native payload')
fixture=source[:3*size]+source[24*size:27*size]
(a.out/'op_media.bin').write_bytes(fixture)
events=b''.join(struct.pack('<IBBH',sample,1,3,i) for i,sample in enumerate([0,5000,12000]))
(a.out/'song02_op_events.hex').write_text(''.join(f'{b:02x}\n' for b in events+bytes(1024-len(events))),encoding='ascii')
(a.out/'op-fixture.json').write_text(json.dumps({'source_sha256':hashlib.sha256(source).hexdigest(),'fixture_sha256':hashlib.sha256(fixture).hexdigest(),'images':'actual production PLAY0..2 and LISTEN0..2','deadlines':'test-only 0/5000/12000 samples, stress late fill; production all48 tested separately'},indent=2))
