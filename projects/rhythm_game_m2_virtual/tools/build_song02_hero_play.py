"""Convert approved v02 art to shared PLAY/LISTEN actions; keep music/library untouched."""
import argparse, hashlib, io, json, math, struct
from pathlib import Path
from PIL import Image
from build_song02_op import play_plate

FIRST_LBA, SLOT_SECTORS = 147456, 1801

def build(source, output, baseline_rom, compiled):
    output.mkdir(parents=True, exist_ok=False)
    assets = source / 'assets'
    # ID order is stable; the two extra charge blends are scheduled by ID.
    specs = [
        ('draw-00',0,None), ('draw-00',.23,('draw-01',.5)),
        ('draw-01',.40,None), ('draw-01',.60,('draw-02',.5)),
        ('draw-02',.82,None), ('draw-03',1.12,None),
        ('draw-03',1.39,('draw-04',.5)), ('draw-04',1.60,None),
        ('upright',2.10,None), ('enemy',2.77,None), ('enemy',3.55,None),
        ('upright',4.155,None), ('charge-01',41.55,None),
        ('charge-02',41.95,None), ('charge-03',42.35,None),
        ('charge-04',42.75,None), ('charge-05',43.18,None),
        ('charge-06',43.65,None), ('victory-impact',81.385,None),
        ('defeat-close',82.08,None), ('victory-close',83.115,None),
        ('victory-final',83.8,None), ('charge-01',41.83,('charge-02',.5)),
        ('charge-03',42.65,('charge-04',.5)),
    ]
    def camera(t, name):
        if t<2.77:
            q=1-(1-min(1,t/2.77))**3
            return 1.16-.14*q,.445+.055*q,.52-.02*q
        if name=='enemy':
            q=1-(1-min(1,(t-2.77)/1.385))**3
            return 2.71-.09*q,.788+.012*q,.31+.03*q
        if name=='defeat-close': return 1.65,.70,.35
        if name=='victory-close': return 1.36,.36,.42
        if name=='victory-impact':return 1.04,.51,.51
        return 1.,.5,.5
    def frame(name):
        actual={'enemy':'master','defeat-close':'victory-impact','victory-close':'victory-final'}.get(name,name)
        return Image.open(assets/(actual+'.png')).convert('RGB').resize((1280,960),Image.Resampling.LANCZOS)
    payload=output/'song02-hero-play-lba147456.bin'
    plates=[]
    with payload.open('wb') as target:
      for mode in ('PLAY','LISTEN'):
        for index,(name,t,blend) in enumerate(specs):
            im=frame(name)
            if blend:im=Image.blend(im,frame(blend[0]),blend[1])
            z,cx,cy=camera(t,name);margin=.5/z
            cx=max(margin,min(1-margin,cx));cy=max(margin,min(1-margin,cy))
            im=im.crop(((cx-margin)*1280,(cy-margin)*960,(cx+margin)*1280,(cy+margin)*960)).resize((640,480),Image.Resampling.LANCZOS)
            if mode=='PLAY':im=play_plate(im)
            palette=im.quantize(colors=256,method=Image.Quantize.MEDIANCUT)
            indexed=im.quantize(palette=palette,dither=Image.Dither.FLOYDSTEINBERG)
            b=io.BytesIO();indexed.save(b,format='BMP');raw=b.getvalue()
            assert len(raw)==308278 and struct.unpack_from('<H',raw,28)[0]==8
            block=raw+bytes(SLOT_SECTORS*512-len(raw));target.write(block)
            (output/f'{mode.lower()}-{index:02d}.bmp').write_bytes(raw)
            if index in (0,8,11,14,17,18,21):indexed.convert('RGB').save(output/f'{mode.lower()}-{index:02d}.png')
            plates.append({'mode':mode,'id':index,'pose':name,'time':t,'lba':FIRST_LBA+(index+(24 if mode=='LISTEN' else 0))*SLOT_SECTORS,
                'bmp_bytes':len(raw),'bmp_sha256':hashlib.sha256(raw).hexdigest()})
    timeline=[(0,0),(.23,1),(.40,2),(.60,3),(.82,4),(1.12,5),(1.39,6),(1.60,7),(1.96,8),
        (2.77,9),(3.55,10),(4.155,11),(41.55,12),(41.83,22),(41.95,13),(42.35,14),(42.65,23),
        (42.75,15),(43.18,16),(43.65,17),(81.385,18),(82.08,19),(83.115,20),(83.8,21)]
    events=[(round(t*48000),1,3,i) for t,i in timeline]
    events += [(round(t*48000),3,3,mode) for t,mode in [(4.156,1),(35,3),(40.7,1),(41.2,0),(43.95,2),(81.386,0)]]
    events.sort(key=lambda e:e[0])
    while len(events)<48:events.append((4319999,0,3,0))
    original=bytes(int(s,16) for s in baseline_rom.read_text().split())
    assert len(original)==1024
    rom=original[:512]+b''.join(struct.pack('<IBBH',*e) for e in events)+bytes(128)
    assert len(rom)==1024 and rom[:512]==original[:512]
    compiled.mkdir(parents=True,exist_ok=True)
    (compiled/'song02_op_events.hex').write_text(''.join(f'{b:02x}\n' for b in rom),encoding='ascii')
    # One synchronous width table, addressed by orientation, position and live level.
    widths=[]
    for horizontal in range(2):
        for along in range(128):
            q=along/(93 if horizontal else 119)
            profile=math.sin(math.pi*q)**.55 if 0<q<1 else 0
            for level in range(16):
                widths.append(round(profile*((15+level*3.8) if horizontal else (7+level*2.7))))
    (compiled/'song02_sword_width.hex').write_text(''.join(f'{w:02x}\n' for w in widths),encoding='ascii')
    manifest={'purpose':'Song02 shared PLAY/LISTEN hero v02; requires matching SONG2_HERO bitstream','first_lba':FIRST_LBA,
        'offset':FIRST_LBA*512,'bytes':payload.stat().st_size,'payload':str(payload.resolve()),
        'sha256':hashlib.sha256(payload.read_bytes()).hexdigest(),'format':'640x480 indexed8 BMP, independent 256xRGB palette',
        'preserve':'Only the two reserved Song02 atlases are replaced; all bytes outside this patch, original PCM, charts and library unchanged',
        'source_preview':str(source.resolve()),'events':events,'plates':plates,
        'rom_sha256':hashlib.sha256(rom).hexdigest(),'old_listen_script_sha256':hashlib.sha256(original[:512]).hexdigest()}
    (output/'manifest.json').write_text(json.dumps(manifest,indent=2),encoding='utf-8')
    print(json.dumps({k:v for k,v in manifest.items() if k not in ('events','plates')},indent=2))

if __name__=='__main__':
    p=argparse.ArgumentParser();p.add_argument('--source',type=Path,required=True);p.add_argument('--output',type=Path,required=True)
    p.add_argument('--baseline-rom',type=Path,required=True);p.add_argument('--compiled',type=Path,required=True)
    a=p.parse_args();build(a.source,a.output,a.baseline_rom,a.compiled)
