"""Analyze the actual PCM (10ms spectral-flux hops), select a playable chart.
No BPM grid is used. CSV is the source of truth; generated ROM is lane sorted.
"""
from pathlib import Path
import csv, json, hashlib, sys
import numpy as np
from PIL import Image, ImageDraw

root=Path(__file__).resolve().parents[1]
out=root/'assets/chart/demo_song_01';out.mkdir(parents=True,exist_ok=True)
pcm=root/'assets/audio/demo_song_01/demo_song_01_48k_mono_s16le.pcm'
source=out/'chart.csv'
compile_only='--compile-only' in sys.argv
if compile_only:
    with source.open(encoding='utf-8') as f:rows=list(csv.DictReader(f))
    for r in rows:r['sample_index']=int(r['sample_index']);r['lane']=int(r['lane'])
else:
    x=np.frombuffer(pcm.read_bytes(),dtype='<i2').astype(float)/32768
    hop=480;nfft=2048
    frames=np.lib.stride_tricks.sliding_window_view(x,nfft)[::hop]
    spec=np.abs(np.fft.rfft(frames*np.hanning(nfft),axis=1))
    freq=np.fft.rfftfreq(nfft,1/48000)
    flux=np.maximum(np.diff(np.log1p(spec*20),axis=0,prepend=np.log1p(spec[:1]*20)),0)
    low=flux[:,(freq>=35)&(freq<220)].mean(axis=1)
    high=flux[:,(freq>=500)&(freq<10000)].mean(axis=1)
    score=low/np.percentile(low,90)+high/np.percentile(high,90)
    energy=np.sqrt((frames**2).mean(axis=1))
    times=np.arange(len(score))*hop/48000+nfft/96000
    candidates=[i for i in range(2,len(score)-2) if score[i]==max(score[i-2:i+3]) and score[i]>np.percentile(score,65) and 1.2<times[i]<37.7]
    # Rank local audio onsets within measured sections; denser main energetic middle.
    sections=[(1.2,8,12),(8,16,16),(16,28,28),(28,37.7,20)]
    selected=[]
    for lo,hi,quota in sections:
        local=[]
        for i in sorted((i for i in candidates if lo<=times[i]<hi),key=lambda i:score[i],reverse=True):
            if all(abs(times[i]-times[j])>=.27 for j in local):local.append(i)
            if len(local)==quota:break
        selected.extend(local)
    selected.sort(key=lambda i:times[i])
    rows=[];last=[-10.]*4
    for k,i in enumerate(selected):
        # Lane alternation follows low/upper-band dominance, avoids repeated-lane
        # overlapping +/-300ms windows; exact event times remain measured peaks.
        preferred=(0 if low[i]/np.percentile(low,90)>high[i]/np.percentile(high,90) else 2)+(k%2)
        choices=sorted(range(4),key=lambda lane:(lane!=preferred,last[lane]))
        lane=next(l for l in choices if times[i]-last[l]>=.65)
        sample=int(round(times[i]*48000));last[lane]=times[i]
        rows.append({'sample_index':sample,'time_ms':round(sample/48,3),'lane':lane,'onset_score':round(float(score[i]),4),'reason':'low-band transient' if preferred<2 else 'upper-band transient'})
    # A few strongest real transients get two-lane accents, never fabricated times.
    for row in sorted(rows,key=lambda r:r['onset_score'],reverse=True)[:8]:
        t=row['sample_index']/48000
        for lane in range(4):
            if lane!=row['lane'] and all(abs(r['sample_index']/48000-t)>=.65 for r in rows if r['lane']==lane):
                rows.append(dict(row,lane=lane,reason='same measured strong onset: two-lane accent'));break
    rows.sort(key=lambda r:(r['sample_index'],r['lane']))
    assert 60<=len(rows)<=100
    source=out/'chart.csv'
    with source.open('w',newline='',encoding='utf-8') as f:
        w=csv.DictWriter(f,fieldnames=list(rows[0]));w.writeheader();w.writerows(rows)
lanes=[[r['sample_index'] for r in rows if r['lane']==lane] for lane in range(4)]
assert max(map(len,lanes))<=31, '5-bit lane cursor reserves index31 as end'
assert rows==sorted(rows,key=lambda r:(r['sample_index'],r['lane']))
assert all(0<=r['lane']<4 and 48000<=r['sample_index']<1905600 for r in rows)
assert all(all(b-a>28800 for a,b in zip(events,events[1:])) for events in lanes), 'lane judgement windows must not overlap'
rtl=['// Generated from assets/chart/demo_song_01/chart.csv. Samples at 48kHz.',
     'module m2v_chart_rom(input wire [1:0] lane,input wire [4:0] index,output reg [20:0] target,output reg [5:0] count);',
     'always @(*)begin','case(lane)']
for lane,events in enumerate(lanes):rtl.append(f"2'd{lane}:count=6'd{len(events)};")
rtl+=['endcase','target=21\'h1fffff;','case({lane,index})']
for lane,events in enumerate(lanes):
    for index,t in enumerate(events):rtl.append(f"7'd{lane*32+index}:target=21'd{t};")
rtl+=['default:target=21\'h1fffff;','endcase','end','endmodule']
(root/'src/hdl/m2v_chart_rom.v').write_text('\n'.join(rtl)+'\n',encoding='utf-8')
(out/'chart.mem').write_text(''.join(f'{r["sample_index"]:06x}{r["lane"]:x}\n' for r in rows),encoding='ascii')
if compile_only:
    print('Compiled chart CSV notes='+str(len(rows)));sys.exit(0)
report={'pcmSha256':hashlib.sha256(pcm.read_bytes()).hexdigest(),'sampleRate':48000,'duration':len(x)/48000,'method':'Actual PCM log spectral positive flux; 2048 FFT/Hann, 480 hop; local maxima, >=270ms total gap; lane gaps >=650ms; selected stronger section-local transients, no BPM grid','notes':len(rows),'perLane':list(map(len,lanes)),'firstSeconds':rows[0]['sample_index']/48000,'lastSeconds':rows[-1]['sample_index']/48000,'twoLaneAccents':len(rows)-len(selected),'sections':[{'from':lo,'to':hi,'rmsMean':float(energy[(times>=lo)&(times<hi)].mean()),'onsets':sum(lo<=r['sample_index']/48000<hi for r in rows)} for lo,hi,_ in sections],'confidence':'Audio-derived chart candidate; physical sound-to-cue latency and musical interpretation NEEDS HUMAN REVIEW; no claimed listening','chartSha256':hashlib.sha256(source.read_bytes()).hexdigest()}
(out/'analysis.json').write_text(json.dumps(report,indent=2),encoding='utf-8')
# Audio-derived reference plot, not aesthetic scoring.
im=Image.new('RGB',(1200,400),(8,15,28));d=ImageDraw.Draw(im)
for i in range(1199):
    a=int(i/1200*len(score));b=int((i+1)/1200*len(score))
    v=min(float(score[a:max(a+1,b)].max())/6,1)
    d.line((i,160,i,160-v*125),fill=(60,120,160))
for r in rows:
    px=int(r['sample_index']/1920000*1200);py=205+r['lane']*40
    d.rectangle((px-2,py,px+2,py+16),fill=['#ff648a','#ffb74d','#5ce1e6','#aa8cff'][r['lane']])
for sec in range(0,41,5):d.text((sec*30,370),str(sec)+'s',fill='white')
im.save(out/'audio_onsets_chart.png')
print(json.dumps(report,indent=2))
