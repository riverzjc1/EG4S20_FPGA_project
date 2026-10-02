from pathlib import Path
import urllib.request,json,hashlib,concurrent.futures,fitz
P=Path(__file__).resolve().parents[1]/'refs';P.mkdir(parents=True,exist_ok=True)
sources={
 'Omron_D2F':'https://omronfs.omron.com/en_US/ecb/products/pdf/en-d2f.pdf',
 'Omron_SS':'https://omronfs.omron.com/en_US/ecb/products/pdf/en-ss.pdf',
 'Daier_micro_switch':'https://www.chinadaier.com/wp-content/uploads/2017/08/Micro-switch.pdf',
 'Daier_KW10':'https://www.chinadaier.com/wp-content/uploads/2017/07/KW10-E-catalogue.pdf',
 'Panasonic_AH1':'https://mediap.industry.panasonic.eu/assets/imported/industrial.panasonic.com/ac/cdn/e/control/switch/micro/catalog/sw_m_eng_ah1.pdf',
 'Panasonic_AEQ':'https://mediap.industry.panasonic.eu/assets/imported/industrial.panasonic.com/ac/cdn/e/control/switch/micro/catalog/sw_m_eng_aeq.pdf',
 'KLS7_KW10':'https://www.rcscomponents.kiev.ua/datasheets/kls7-kw10-datasheet.pdf',
 'ETC7_KW10':'https://etc-prd.oss-cn-hongkong.aliyuncs.com/file/20240528/ETC7-KW10.pdf',
}
def fetch(item):
 name,url=item
 try:
  f=P/(name+'.pdf')
  if f.exists():data=f.read_bytes()
  else:
   req=urllib.request.Request(url,headers={'User-Agent':'Mozilla/5.0'})
   data=urllib.request.urlopen(req,timeout=25).read()
  if not data.startswith(b'%PDF'):raise ValueError('not PDF')
  if not f.exists():f.write_bytes(data)
  d=fitz.open(f)
  (P/(name+'.txt')).write_text('\n\n'.join(f'=== PDF PAGE {i+1} ===\n'+p.get_text() for i,p in enumerate(d)),encoding='utf8')
  hits=[]
  for i,p in enumerate(d):
   t=p.get_text()
   if name!='Daier_micro_switch' or 'KW10' in t:
    p.get_pixmap(matrix=fitz.Matrix(2,2)).save(str(P/(name+f'_p{i+1:02d}.png')));hits.append(i+1)
  return dict(name=name,source=url,pages=len(d),bytes=len(data),sha256=hashlib.sha256(data).hexdigest(),rendered_pages=hits)
 except Exception as e:return dict(name=name,url=url,error=str(e))
with concurrent.futures.ThreadPoolExecutor(max_workers=3) as ex:rows=list(ex.map(fetch,sources.items()))
(P/'download_manifest.json').write_text(json.dumps(rows,indent=2),encoding='utf8')
print(json.dumps(rows,indent=2))
