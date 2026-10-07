"""Bake native-resolution OP plates and the shared player's immutable event ROM.

This writes ordinary files only. Raw TF deployment is a separate verified step.
The original PCM, chart, 20-song banks, and CUSTOM sectors are not modified.
"""
import argparse, csv, hashlib, io, json, struct
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

FIRST_LBA=147456
IMAGE_SECTORS=1801
VARIANTS=24

def play_plate(source):
    im=source.convert('RGBA')
    overlay=Image.new('RGBA',im.size)
    d=ImageDraw.Draw(overlay)
    for y in range(480):d.line((0,y,639,y),fill=(5,19,37,24+161*y//479))
    d.polygon([(0,0),(640,0),(640,58),(352,58),(330,44),(0,44)],fill=(7,22,41,240))
    bold=ImageFont.truetype('C:/Windows/Fonts/bahnschrift.ttf',22)
    small=ImageFont.truetype('C:/Windows/Fonts/bahnschrift.ttf',12)
    tiny=ImageFont.truetype('C:/Windows/Fonts/bahnschrift.ttf',10)
    d.text((20,8),'SONG 02',font=bold,fill=(245,251,255,255))
    d.text((21,33),'RUN TOWARD TOMORROW',font=tiny,fill=(255,211,132,255))
    d.text((608,139),'COMBO',font=small,anchor='ra',fill=(255,211,132,255))
    for lane,x in enumerate([128,256,384,512]):
        # Fixed lane ownership reuses the existing single-lane pixel decoder.
        d.polygon([(x-44,208),(x+44,208),(x+58,424),(x-58,424)],fill=(10,30,48,50))
        d.line([(x-48,208),(x-58,424)],fill=(170,212,223,72))
        d.polygon([(x-50,409),(x+48,409),(x+40,421),(x-58,421)],fill=(4,17,33,190),outline=(203,226,234,240),width=2)
        d.text((x-5,438),f'KEY {lane+1}',font=small,anchor='mm',fill=(185,210,218,230))
    return Image.alpha_composite(im,overlay).convert('RGB')

def build(preview,output,rom_output):
    if output.exists():raise ValueError('Use a fresh output directory')
    output.mkdir(parents=True)
    timeline=json.loads((preview/'timeline.json').read_text())
    if len(timeline)!=48 or timeline[0]['sample_position']!=0:raise ValueError('This candidate expects exactly 48 events beginning at zero')
    if any(b['sample_position']-a['sample_position']<64800 for a,b in zip(timeline,timeline[1:])):raise ValueError('Native RGB888 needs >=1.35 second holds')
    events=b''.join(struct.pack('<IBBH',r['sample_position'],1,3,r['asset']) for r in timeline)
    if any(not 0<=r['asset']<VARIANTS for r in timeline):raise ValueError('Image index outside compiled atlas')
    rom=events+bytes(1024-len(events));rom_output.parent.mkdir(parents=True,exist_ok=True)
    rom_output.write_text(''.join(f'{b:02x}\n' for b in rom),encoding='ascii')
    payload=output/'song02_op_lba147456.bin'
    plates=[]
    with payload.open('xb') as target:
        for mode in ['PLAY','LISTEN']:
            for i in range(VARIANTS):
                source=Image.open(preview/f'plate-{i:02d}.jpg').convert('RGB')
                if source.size!=(640,480):raise ValueError('640x480 is required; no resizing here')
                im=play_plate(source) if mode=='PLAY' else source
                f=io.BytesIO();im.save(f,format='BMP');raw=f.getvalue()
                assert len(raw)==921654
                block=raw+bytes(IMAGE_SECTORS*512-len(raw));target.write(block)
                plates.append({'mode':mode,'variant':i,'lba':FIRST_LBA+(i+(VARIANTS if mode=='LISTEN' else 0))*IMAGE_SECTORS,'sha256':hashlib.sha256(block).hexdigest()})
                if i in (0,2,20):im.save(output/f'{mode.lower()}-{i:02d}.png')
    end=FIRST_LBA*512+payload.stat().st_size
    assert FIRST_LBA*512>=72*1024*1024 and end<=128*1024*1024
    manifest={'purpose':'TEST CANDIDATE, requires SONG2_OP firmware','resolution':[640,480],'pixel_format':'BMP RGB888',
              'first_lba':FIRST_LBA,'offset':FIRST_LBA*512,'bytes':payload.stat().st_size,'end_exclusive':end,
              'sha256':hashlib.sha256(payload.read_bytes()).hexdigest(),'events':48,'variants_per_mode':VARIANTS,
              'payload':str(payload.resolve()),'rom':str(rom_output.resolve()),'rom_sha256':hashlib.sha256(rom_output.read_bytes()).hexdigest(),
              'preserve':'All bytes outside [offset,end_exclusive), especially PCM, CUSTOM and all 20 library songs','plates':plates}
    (output/'manifest.json').write_text(json.dumps(manifest,indent=2),encoding='utf-8')
    print(json.dumps({k:v for k,v in manifest.items() if k!='plates'},indent=2))

if __name__=='__main__':
    p=argparse.ArgumentParser();p.add_argument('--preview',type=Path,required=True);p.add_argument('--output',type=Path,required=True);p.add_argument('--rom-output',type=Path,required=True)
    a=p.parse_args();build(a.preview,a.output,a.rom_output)
