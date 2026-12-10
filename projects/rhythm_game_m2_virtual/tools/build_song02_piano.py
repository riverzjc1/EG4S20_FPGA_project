"""Stage a 16-bar or four-page 32-bar Song02 piano arrangement.

Harmonic analysis supplies a melody candidate, then register, rhythm and
cadences are arranged for the existing 25-key instrument. This is an
arrangement, not a claim of exact polyphonic audio-to-MIDI transcription.
GUIDE contains target+backing; PRACTICE contains backing only. The FPGA adds
the target via real key events, so Auto never doubles the recorded melody.
"""
from pathlib import Path
import argparse, hashlib, io, json, struct, sys, wave, zipfile
import numpy as np
from scipy import signal
from PIL import Image, ImageDraw, ImageFont

ROOT=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT/'tools/m6_chart'))
from piano_data import GROUP, decode
from song_library import prepare, make_stage, parse


def midi_file(notes, bpm):
    def vlq(n):
        b=[n&127];n>>=7
        while n:b.insert(0,128|(n&127));n>>=7
        return bytes(b)
    tempo=round(60_000_000/bpm)
    events=[(0,b'\xff\x51\x03'+tempo.to_bytes(3,'big')),
            (0,b'\xff\x58\x04\x04\x02\x18\x08'),(0,b'\xff\x59\x02\x01\x00'),
            (0,b'\xc0\x00'),(0,b'\xc1\x00')]
    for pitch,start,duration,velocity,channel in notes:
        events.extend([(round(start*bpm*8),bytes([0x90|channel,pitch,velocity])),
                       (round((start+duration)*bpm*8),bytes([0x80|channel,pitch,0]))])
    track=bytearray();last=0
    for tick,data in sorted(events,key=lambda v:v[0]):
        track+=vlq(tick-last)+data;last=tick
    track+=b'\x00\xff\x2f\x00'
    return b'MThd'+struct.pack('>IHHH',6,0,1,480)+b'MTrk'+struct.pack('>I',len(track))+track


def paged_score(melody, chords, names, g_major):
    """Four readable eight-bar pages in one BMP; the FPGA crops quadrants."""
    atlas=Image.new('RGB',(1280,960),'#faf9f4');pages=[]
    font=ImageFont.truetype('C:/Windows/Fonts/msyh.ttc',18)
    small=ImageFont.truetype('C:/Windows/Fonts/msyh.ttc',13)
    music=ImageFont.truetype('C:/Windows/Fonts/seguisym.ttf',37)
    accidental=ImageFont.truetype('C:/Windows/Fonts/seguisym.ttf',18)
    ink='#344c45';muted='#718d7b';diatonic={0:0,1:0,2:1,3:1,4:2,5:3,6:3,7:4,8:4,9:5,10:5,11:6}
    for page in range(4):
        image=Image.new('RGB',(640,480),'#faf9f4');d=ImageDraw.Draw(image)
        section=('主题 · 上','主题 · 下','展开','回归与收束')[page]
        d.text((28,14),'曲目二 · 钢琴演奏',font=font,fill=ink)
        d.text((28,46),f'G大调 / 4拍 / 90 BPM / {section}',font=small,fill=muted)
        for row in range(4):
            top=100+row*78
            for line in range(5):d.line((58,top+line*7,614,top+line*7),fill=ink)
            d.text((18,top-12),'𝄞',font=music,fill=ink);d.text((42,top-7),'♯',font=accidental,fill=ink)
            for bar in range(2):
                index=page*8+row*2+bar;xx=64+bar*272;root,minor=chords[index]
                d.line((xx,top-2,xx,top+30),fill=ink)
                d.text((xx+5,top-24),f'{index+1}  {names[root]}'+('m' if minor else ''),font=small,fill=muted)
            d.line((608,top-2,608,top+30),fill=ink)
            for column in range(8):
                n=page*32+row*8+column;xx=84+column*68
                for pitch in ((melody[n],) if n<127 else (55,59,67)):
                    step=(pitch//12-5)*7+diatonic[pitch%12]-2;yy=top+28-step*7//2
                    d.ellipse((xx-5,yy-4,xx+5,yy+3),fill=ink);d.line((xx+5,yy,xx+5,yy-26),fill=ink)
                    for ledger in range(top+35,yy+1,7):d.line((xx-8,ledger,xx+8,ledger),fill=ink)
                    if pitch%12 not in g_major:d.text((xx-15,yy-10),'♮' if pitch%12==5 else '♯',font=accidental,fill=ink)
        d.text((28,412),f'第 {page+1} / 4 页 · 第 {page*8+1}—{page*8+8} 小节 · 随音乐换页',font=small,fill=muted)
        d.text((28,442),'KEY4 代奏当前音   SW3 自动演奏   SW2 暂停',font=small,fill=muted)
        pages.append(image);atlas.paste(image,((page%2)*640,(page//2)*480))
    return atlas,pages


def build(out, paged_long=False):
    out.mkdir(parents=True,exist_ok=False)
    source=ROOT/'assets/songs/song02_v10/audio/song02_48k_mono_s16le.pcm'
    original=np.frombuffer(source.read_bytes(),'<i2').astype(float)/32768
    # Source metadata: G major, 174 BPM. Revoice a 16-bar phrase at 100 BPM.
    bpm=90 if paged_long else 100;beat=60/bpm;rate=48000;lead=2.;bars=32 if paged_long else 16
    source_start=8.;source_beat=60/174
    x=signal.resample_poly(original,1,3)
    freq=np.fft.rfftfreq(4096,1/16000)
    pitches=np.arange(48,85);templates=[]
    for pitch in pitches:
        f=440*2**((pitch-69)/12);t=np.zeros_like(freq)
        for harmonic in range(1,7):
            t+=np.exp(-.5*((freq-f*harmonic)/5)**2)/harmonic**.8
        templates.append(t/np.linalg.norm(t))
    templates=np.array(templates)
    features=[]
    for n in range(64):
        spectra=[]
        for offset in (.08,.17,.25):
            center=round((source_start+n*source_beat+offset)*16000)
            block=x[center-2048:center+2048]*np.hanning(4096)
            s=np.abs(np.fft.rfft(block))
            s=np.sqrt(s/(signal.medfilt(s,65)+.04))
            spectra.append(templates@s)
        features.append(np.mean(spectra,axis=0))
    features=np.array(features)
    # Follow a singable upper line; favor measured salience and small steps.
    candidates=np.arange(60,85)
    salience=features[:,12:].copy();salience-=salience.min(axis=1,keepdims=True)
    salience/=np.maximum(salience.max(axis=1,keepdims=True),1e-8)
    g_major={7,9,11,0,2,4,6}
    cost=np.full((64,25),np.inf);previous=np.zeros((64,25),int)
    emission=-salience*2.5+np.array([0 if p%12 in g_major else .4 for p in candidates])
    cost[0]=emission[0]
    for n in range(1,64):
        for j,pitch in enumerate(candidates):
            jump=np.abs(candidates-pitch)
            c=cost[n-1]+jump*.035+(jump>7)*.6+(jump==0)*.24
            k=int(np.argmin(c));cost[n,j]=c[k]+emission[n,j];previous[n,j]=k
    indices=[int(np.argmin(cost[-1]))]
    for n in range(63,0,-1):indices.append(int(previous[n,indices[-1]]))
    melody=[int(candidates[i]) for i in reversed(indices)]
    melody=[p-12 if p>72 else p for p in melody]
    # Preserve the measured contour, close with an explicit dominant-tonic phrase.
    melody[-8:]=[62,66,69,66,67,71,69,67]
    chroma=np.zeros((16,12))
    for n,f in enumerate(features):
        for p,v in zip(pitches,f):chroma[n//4,p%12]+=v
    names=['C','C#','D','Eb','E','F','F#','G','Ab','A','Bb','B']
    chords=[]
    for bar in range(16):
        options=[]
        for root,minor in [(7,0),(0,0),(2,0),(4,1),(9,1),(11,1)]:
            pcs=[root,(root+(3 if minor else 4))%12,(root+7)%12]
            score=sum(chroma[bar,p] for p in pcs)+sum(melody[bar*4+i]%12 in pcs for i in range(4))*.7
            options.append((score,root,minor))
        _,root,minor=max(options);chords.append((root,minor))
    chords[-2:]=[(2,0),(7,0)]
    if paged_long:
        # A contrasting eight-bar bridge, then a varied return of the closing theme.
        bridge=[64,67,71,69,67,64,62,60,62,67,69,71,69,66,64,62,
                60,64,69,67,64,67,66,64,62,66,69,72,71,69,66,62]
        reprise=melody[32:].copy();reprise[:8]=[67,71,69,67,64,67,66,64]
        melody+=bridge+reprise
        chords += [(4,1),(0,0),(7,0),(2,0),(9,1),(4,1),(2,0),(2,0)]+chords[8:16]
    samples=round((lead+len(melody)*beat+3)*rate);samples=(samples+255)//256*256
    backing=np.zeros(samples);target=np.zeros(samples)
    midi=[];groups=[];rng=np.random.default_rng(20261031)
    if paged_long:
        roots=[];loops=json.loads((ROOT/'src/board/piano-samples-manifest.json').read_text(encoding='utf-8'))['roots']
        for root in range(3):
            values=np.concatenate([np.array([int(v,16) for v in (ROOT/f'src/board/piano_sample_{root*4+b:02d}.hex').read_text().split()],dtype=np.int32) for b in range(4)])
            roots.append(np.where(values>=32768,values-65536,values)/32768.)
    def tone(dst,pitch,start,duration,gain):
        start=round(start*rate);length=min(round((duration+.16)*rate),samples-start)
        t=np.arange(length)/rate;f=440*2**((pitch-69)/12)
        release=np.minimum(1,np.maximum(0,(duration+.12-t)/.12))
        a=np.minimum(1,t/.003)*release
        if paged_long:
            root=min(range(3),key=lambda i:abs(pitch-(48+i*12)));loop=loops[root]
            position=np.arange(length)*.5*2**((pitch-loop['root_midi'])/12)
            position=np.where(position<8191,position,loop['loop_start']+(position-8191)%(8191-loop['loop_start']))
            lower=position.astype(np.int32);fraction=position-lower
            voice=(roots[root][lower]*(1-fraction)+roots[root][lower+1]*fraction)*np.exp(-t*.7)
        else:
            voice=np.zeros(length)
            for h,weight in enumerate((1,.3,.13,.07,.035),1):
                voice+=weight*np.sin(2*np.pi*f*h*(1+.00013*h*h)*t)*np.exp(-(1.3+.75*h)*t)
            voice+=rng.normal(0,.007,length)*np.exp(-t*100)
        dst[start:start+length]+=gain*a*voice
    for n,pitch in enumerate(melody):
        last=n==len(melody)-1
        start=lead+n*beat;gate=(.32 if paged_long else .27) if not last else 1.25
        chord=(pitch,) if not last else (55,59,67)
        mask=sum(1<<(p-48) for p in chord)
        row=(n%32)//8 if paged_long else n//16;column=n%8 if paged_long else n%16
        groups.append((round(start*rate),round(gate*rate),mask,(84+column*68) if paged_long else (76+column*34),120,row))
        for p in chord:
            tone(target,p,start,gate,.13/len(chord)**.5)
            midi.append((p,start,gate,84,0))
        root,minor=chords[n//4];base=36+root
        # Separate bass and broken inner voices occupy the spaces around melody.
        if n%4==0:tone(backing,base,start,.95,.10);midi.append((base,start,.95,58,1))
        upper=[base+12,base+12+(3 if minor else 4),base+19]
        inner=upper[(n+1)%3]
        tone(backing,inner,start+.13,.40,.055)
        midi.append((inner,start+.13,.40,44,1))
    peak=max(np.max(np.abs(backing+target)),1e-9)
    if paged_long:
        backing*=.12/max(np.max(np.abs(backing)),1e-9);target*=.16/max(np.max(np.abs(target)),1e-9)
    else:
        gain=.65/peak;backing*=gain;target*=gain
    def pcm(a):return np.round(a*32767).clip(-32768,32767).astype('<i2').tobytes()
    practice=pcm(backing);guide=pcm(backing+target)
    image=Image.new('RGB',(640,480),'#faf9f4');d=ImageDraw.Draw(image)
    font=ImageFont.truetype('C:/Windows/Fonts/msyh.ttc',18)
    small=ImageFont.truetype('C:/Windows/Fonts/msyh.ttc',12)
    music=ImageFont.truetype('C:/Windows/Fonts/seguisym.ttf',35)
    accidental=ImageFont.truetype('C:/Windows/Fonts/seguisym.ttf',16)
    ink='#344c45';muted='#718d7b'
    d.text((28,14),'曲目二 · 钢琴改编',font=font,fill=ink)
    d.text((28,45),'G大调  /  4拍  /  100 BPM  /  16小节选段  /  起奏前2秒',font=small,fill=muted)
    diatonic={0:0,1:0,2:1,3:1,4:2,5:3,6:3,7:4,8:4,9:5,10:5,11:6}
    for row in range(4):
        top=100+row*80
        for line in range(5):d.line((58,top+line*6,614,top+line*6),fill=ink)
        d.text((18,top-12),'𝄞',font=music,fill=ink);d.text((42,top-6),'♯',font=accidental,fill=ink)
        for bar in range(4):
            xx=64+bar*136;root,minor=chords[row*4+bar]
            d.line((xx,top-3,xx,top+26),fill=ink)
            d.text((xx+5,top-23),f'{row*4+bar+1}  {names[root]}'+('m' if minor else ''),font=small,fill=muted)
        for column in range(16):
            n=row*16+column;xx=76+column*34
            for pitch in ((melody[n],) if n<63 else (55,59,67)):
                octave=pitch//12;step=(octave-5)*7+diatonic.get(pitch%12,0)-2
                yy=top+24-step*3
                d.ellipse((xx-4,yy-3,xx+4,yy+3),fill=ink)
                d.line((xx+4,yy,xx+4,yy-20),fill=ink)
                if n<63:d.ellipse((xx-1,yy-25,xx+1,yy-23),fill=ink)
                for ledger in range(top+30,yy+1,6):d.line((xx-7,ledger,xx+7,ledger),fill=ink)
                if pitch%12 not in g_major:d.text((xx-12,yy-8),'♮' if pitch%12==5 else '♯',font=accidental,fill=ink)
    d.text((28,413),'跟随静态谱面自由演奏 · 不判定、不计分',font=small,fill=muted)
    d.text((28,442),'KEY4 代奏当前音   SW3 自动演奏   SW2 暂停   暂停后 KEY3 返回',font=small,fill=muted)
    if paged_long:
        image,pages=paged_score(melody,chords,names,g_major)
        for i,page in enumerate(pages):page.save(out/f'score-page-{i+1}.png')
    b=io.BytesIO();image.save(b,format='BMP');score=b.getvalue()
    data=b''.join(GROUP.pack(*g) for g in groups);decode(data,samples)
    files={'GUIDE.pcm':guide,'PRACTICE.pcm':practice,'PIANO.DAT':data,'SCORE.bmp':score}
    spec={'song_id':20,'title':'Song02 piano arrangement','sample_rate':rate,'audio_format':'s16le mono',
          'audio_samples':samples,'chart_notes':0,'capabilities':4,'piano_version':2 if paged_long else 1,
          'assets':{'audio':'PRACTICE.pcm' if paged_long else 'GUIDE.pcm','practice':'PRACTICE.pcm','piano':'PIANO.DAT','score':'SCORE.bmp'}}
    manifest={'audio_payload':{'sha256':hashlib.sha256(practice if paged_long else guide).hexdigest()},
              'piano_sha256':{n:hashlib.sha256(files[n]).hexdigest() for n in ('PRACTICE.pcm','PIANO.DAT','SCORE.bmp')}}
    pack=out/'song20-song02-piano.zip';prefix='song20-song02-piano'
    with zipfile.ZipFile(pack,'w',zipfile.ZIP_DEFLATED) as z:
        z.writestr('package-index.json',json.dumps({'tracks':[{'song':prefix,'generated_directory':'generated'}]}))
        z.writestr(prefix+'/song.json',json.dumps(spec))
        z.writestr(prefix+'/generated/manifest.json',json.dumps(manifest))
        for n,v in files.items():z.writestr(prefix+'/'+n,v)
    for n,v in files.items():(out/n).write_bytes(v)
    for n,a in [('piano-arrangement',backing+target),('backing-only',backing)]:
        with wave.open(str(out/f'{n}.wav'),'wb') as w:w.setnchannels(1);w.setsampwidth(2);w.setframerate(rate);w.writeframes(pcm(a))
    (out/'song02-piano.mid').write_bytes(midi_file(midi,bpm))
    (out/'piano.hex').write_text(''.join(f'{b:02x}\n' for b in data),encoding='ascii')
    image.save(out/'score-preview.png')
    item=prepare(pack,[20])[0];stage=bytearray(make_stage(item,3));stage[16]=0xa5
    assert parse(bytes(stage[:8192]))['piano_groups']==len(melody)
    (out/'committed-bank.bin').write_bytes(stage)
    report={'status':'STAGED_NOT_WRITTEN','subjective_qc':'NEEDS HUMAN REVIEW',
            'method':'Local harmonic salience + voice-leading arrangement; no audio-generation model; not exact transcription',
            'source_sha256':hashlib.sha256(source.read_bytes()).hexdigest(),'source_range_seconds':[source_start,source_start+64*source_beat],
            'bpm':bpm,'key':'G major','bars':bars,'groups':len(melody),'notes':sum(g[2].bit_count() for g in groups),
            'score_pages':4 if paged_long else 1,'piano_paged':paged_long,
            'samples':samples,'seconds':samples/rate,'peak':float(np.max(np.abs(backing+target))),
            'clipped_samples':int(np.count_nonzero(np.abs(backing+target)>=1)),
            'melody_midi':melody,'chords':[names[r]+('m' if m else '') for r,m in chords],
            'auto_audio':'FPGA plays PIANO.DAT target over PRACTICE only; GUIDE is offline reference',
            'sha256':{n:hashlib.sha256(v).hexdigest() for n,v in files.items()}}
    (out/'music-report.json').write_text(json.dumps(report,ensure_ascii=False,indent=2),encoding='utf-8')
    print(json.dumps({k:v for k,v in report.items() if k not in ('sha256','melody_midi')},ensure_ascii=False,indent=2))


if __name__=='__main__':
    ap=argparse.ArgumentParser();ap.add_argument('--out',type=Path,required=True);ap.add_argument('--paged-long',action='store_true')
    args=ap.parse_args();build(args.out,args.paged_long)
