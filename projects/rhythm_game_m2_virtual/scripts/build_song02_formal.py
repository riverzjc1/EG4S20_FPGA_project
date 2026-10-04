"""Song02 Formal Chart: measured audio events, four musical roles, no interpolation.
Historical CSVs and PCM are never modified. Uses numpy/Pillow only.
"""
from pathlib import Path
import csv, hashlib, json
import numpy as np
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[1]
PKG = ROOT / 'assets/songs/song02_v10'
OUT = PKG / 'chart/formal'
OUT.mkdir(parents=True, exist_ok=True)
pcm = PKG / 'audio/song02_48k_mono_s16le.pcm'
x = np.frombuffer(pcm.read_bytes(), '<i2').astype(np.float32) / 32768
hop, fft = 240, 2048
frames = np.lib.stride_tricks.sliding_window_view(x, fft)[::hop]
spec = np.abs(np.fft.rfft(frames * np.hanning(fft), axis=1))
freq = np.fft.rfftfreq(fft, 1 / 48000)
log = np.log1p(spec * 20)
flux = np.maximum(np.diff(log, axis=0, prepend=log[:1]), 0)
bands = [(35, 180), (180, 700), (700, 3000), (3000, 11000)]
strength = np.stack([flux[:, (freq >= a) & (freq < b)].mean(axis=1) for a, b in bands], axis=1)
strength /= np.maximum(np.percentile(strength, 90, axis=0), 1e-6)
score = strength @ np.array([1.1, .8, .9, .8])
time = np.arange(len(score)) * hop / 48000 + fft / 96000
# Each section selects strongest separated audible attacks; no beat-grid insertion.
sections = [(1, 10, 18), (10, 30, 46), (30, 45, 33), (45, 60, 38), (60, 80, 63), (80, 89, 20)]
peaks = [i for i in range(3, len(score)-3)
         if score[i] == max(score[i-3:i+4]) and score[i] > np.percentile(score, 55)]
chosen = []
for lo, hi, quota in sections:
    local = []
    for i in sorted((i for i in peaks if lo <= time[i] < hi), key=lambda i: score[i], reverse=True):
        if all(abs(time[i]-time[j]) >= .165 for j in local):
            local.append(i)
        if len(local) == quota:
            break
    if len(local) != quota:
        raise ValueError(f'Insufficient measured attacks in {lo}-{hi}: {len(local)}')
    chosen.extend(local)
chosen.sort(key=lambda i: time[i])
# Four lanes provide four non-overlapping recovery windows. Resolve occasional
# section-boundary clusters by keeping the strongest measured attacks.
while True:
    crowded = next((chosen[k:k+5] for k in range(len(chosen)-4)
                    if time[chosen[k+4]]-time[chosen[k]] < .725), None)
    if crowded is None:
        break
    chosen.remove(min(crowded, key=lambda i: score[i]))
rows, last = [], [-10.] * 4
roles = ['low/bass attack', 'body/snare-range attack', 'melody/arpeggio attack', 'high percussion attack']
for i in chosen:
    role = int(np.argmax(strength[i]))
    # Spectral role determines preferred key; previous hand and recovery break ties.
    eligible = [l for l in range(4) if time[i]-last[l] >= .72]
    if not eligible:
        raise ValueError(f'Lane recovery conflict at {time[i]}')
    lane = min(eligible, key=lambda l: (l != role, l//2 == rows[-1]['lane']//2 if rows else False, last[l]))
    sample = int(round(time[i] * 48000))
    rows.append(dict(sample_index=sample, time_ms=round(sample/48, 3), lane=lane,
                     onset_score=round(float(score[i]), 4), role=roles[role], accent=False))
    last[lane] = time[i]
# Sparse two-key accents require simultaneous independently strong low and upper attacks.
for i in sorted(chosen, key=lambda i: min(strength[i, 0], max(strength[i, 2:])), reverse=True):
    if sum(r['accent'] for r in rows) >= 12:
        break
    if strength[i, 0] < 1.0 or max(strength[i, 2:]) < 1.0:
        continue
    sample = int(round(time[i]*48000))
    base = next(r for r in rows if r['sample_index'] == sample)
    choices = [l for l in range(4) if l != base['lane'] and
               all(abs(r['sample_index']-sample) >= 34560 for r in rows if r['lane'] == l)]
    if choices:
        lane = min(choices, key=lambda l: (l//2 == base['lane']//2, l))
        rows.append(dict(base, lane=lane, accent=True, role='coincident low + upper accent'))
rows.sort(key=lambda r: (r['sample_index'], r['lane']))
with (OUT/'chart.csv').open('w', newline='', encoding='utf-8') as f:
    w = csv.DictWriter(f, fieldnames=list(rows[0])); w.writeheader(); w.writerows(rows)
lanes = [[r['sample_index'] for r in rows if r['lane'] == l] for l in range(4)]
assert 180 <= len(rows) <= 260 and max(map(len, lanes)) < 255
rtl = ['// Song02 Formal Chart; generated from actual PCM attacks. Historical charts retained.',
       'module m2v_song02_chart_rom #(parameter FORMAL_CHART=0)(input wire [1:0] lane,input wire [7:0] index,output reg [22:0] target,output reg [8:0] count);',
       'generate if(FORMAL_CHART) begin',
       'always @(*) begin', 'case(lane)']
rtl += [f"2'd{l}:count=9'd{len(v)};" for l, v in enumerate(lanes)]
rtl += ['endcase', "target=23'h7fffff;", 'case({lane,index})']
rtl += [f"10'd{l*256+k}:target=23'd{t};" for l,v in enumerate(lanes) for k,t in enumerate(v)]
rtl += ["default:target=23'h7fffff;", 'endcase', 'end', 'end else begin', 'always @(*) begin', 'case(lane)']
old = list(csv.DictReader((PKG/'chart/two_key.csv').read_text(encoding='utf-8-sig').splitlines()))
old_lanes = [[int(r['sample_index']) for r in old if int(r['lane']) == l] for l in range(4)]
rtl += [f"2'd{l}:count=9'd{len(v)};" for l,v in enumerate(old_lanes)]
rtl += ['endcase', "target=23'h7fffff;", 'case({lane,index})']
rtl += [f"10'd{l*256+k}:target=23'd{t};" for l,v in enumerate(old_lanes) for k,t in enumerate(v)]
rtl += ["default:target=23'h7fffff;", 'endcase', 'end', 'end endgenerate', 'endmodule']
(ROOT/'src/hdl/m2v_song02_chart_rom.v').write_text('\n'.join(rtl)+'\n')
(OUT/'chart.mem').write_text(''.join(f"{r['sample_index']:06x}{r['lane']:x}\n" for r in rows))
unique = sorted(set(r['sample_index'] for r in rows))
bins = [sum(a*48000 <= r['sample_index'] < (a+10)*48000 for r in rows) for a in range(0,90,10)]
report = dict(notes=len(rows), lane_counts=list(map(len, lanes)), double_key_events=len(rows)-len(unique),
              min_global_interval_ms=min(b-a for a,b in zip(unique, unique[1:]))/48,
              min_same_lane_interval_ms=min(b-a for v in lanes for a,b in zip(v,v[1:]))/48,
              notes_per_10s=bins, densest_10s=[int(np.argmax(bins))*10, max(bins)],
              quietest_10s=[int(np.argmin(bins))*10, min(bins)], climax_range_s=[60,80],
              climax_notes=sum(60*48000 <= r['sample_index'] < 80*48000 for r in rows),
              approach_ms=400, max_visible_future_notes=1, manual_good_window_ms=300,
              unreadable_overlap_count=sum(b-a < 33600 for v in lanes for a,b in zip(v,v[1:])),
              pcm_sha256=hashlib.sha256(pcm.read_bytes()).hexdigest(),
              method='5ms hop, 2048 Hann FFT positive log spectral flux; strongest section-local attacks, >=165ms distinct events within each section (boundary bursts may be shorter), >=720ms same lane; four spectral roles and hand recovery; sparse coincident-band doubles; no BPM interpolation/random lanes',
              limitation='Band roles are acoustic evidence, not separated stems or claimed listening. Section boundaries/density are design choices; human audition/playtest remains required.',
              historical_files={p.name: hashlib.sha256(p.read_bytes()).hexdigest() for p in [PKG/'chart/two_key.csv',PKG/'chart/original_120.csv']})
(OUT/'analysis.json').write_text(json.dumps(report, indent=2)+'\n')
im=Image.new('RGB',(1440,520),(12,21,35)); d=ImageDraw.Draw(im)
d.text((30,16),'Song02 Formal Chart / measured audio attacks / 90s', fill='white')
for px in range(1380):
    a=int(px/1380*len(score)); b=max(a+1,int((px+1)/1380*len(score)))
    v=min(float(score[a:b].max())/10,1)
    d.line((30+px,170,30+px,170-v*110),fill=(54,127,158))
colors=['#ff779b','#ffd080','#75e2e6','#bda2ff']
for l in range(4):
    y=220+l*55;d.text((5,y),str(l+1),fill=colors[l]);d.line((30,y+14,1410,y+14),fill=(36,48,66))
for r in rows:
    px=30+int(r['sample_index']/4320000*1380);y=220+r['lane']*55
    d.rectangle((px-2,y,px+2,y+26),fill=colors[r['lane']])
for s in range(0,91,10):d.text((30+s/90*1380,465),f'{s}s',fill='white')
d.text((30,495),f"{len(rows)} notes / lanes {list(map(len,lanes))} / 400ms approach / 720ms lane recovery",fill='white')
im.save(OUT/'timeline.png')
print(json.dumps(report,indent=2))
