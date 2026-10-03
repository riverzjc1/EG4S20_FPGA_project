import json
from pathlib import Path
checks=0
for combo in range(256):
    for hits in range(5):
        previous=any(combo<t<=combo+hits for t in (10,20,30,50))
        needed=next((t-combo for t in (10,20,30,50) if 1<=t-combo<=4),0)
        assert previous==(needed!=0 and hits>=needed)
        checks+=1
Path(__file__).with_name('result.json').write_text(json.dumps({'status':'PASS','cases':checks,'scope':'milestone pulse only; hits=0..4, combo=0..255'}))
print('PASS',checks)
