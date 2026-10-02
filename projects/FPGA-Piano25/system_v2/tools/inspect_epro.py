import zipfile, json, collections
z=zipfile.ZipFile('E:/FPGA_CAD/backups/Piano25_pre_system_v2_20260929_025933/FPGA-Piano25-Scan-v001_pre_v2.epro2')
print(z.read('project2.json').decode()[:13000])
doc={};counts=collections.Counter()
for line in z.read('FPGA-Piano25-Scan-v001.epru').decode().splitlines():
    head,sep,body=line.partition('||')
    if not sep: continue
    h=json.loads(head);body=body.rstrip('|')
    if h.get('type')=='DOCHEAD':
        print('DOC',body[:1000]);doc=json.loads(body);counts.clear()
    elif doc.get('docType') in ('BOARD','FOOTPRINT') or (doc.get('docType')=='PCB' and h.get('type')!='DOCTYPE'):
        kind=h.get('type');counts[kind]+=1
        if counts[kind]<=2:print(head,body[:2000])
