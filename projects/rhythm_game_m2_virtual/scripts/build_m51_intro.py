from pathlib import Path
import subprocess,json,hashlib,wave,math
import numpy as np
from PIL import Image,ImageDraw
import sys
sys.path.insert(0,str(Path(__file__).resolve().parent))
from prepare_hybrid_visuals import pack
import argparse,tempfile
p=argparse.ArgumentParser(description='Current M5.1 two-second intro profile: fixed plate + masked core light')
for k in ['video','audio','background','ffmpeg','out']:p.add_argument('--'+k,required=True)
args=p.parse_args();F=args.ffmpeg;out=Path(args.out);out.mkdir(parents=True,exist_ok=True)
raw=Path(args.video);raw_audio=Path(args.audio)
(out/'source').mkdir(exist_ok=True)
import shutil
shutil.copy(raw,out/'source/ltx_intro_640x480_24fps.mp4');shutil.copy(raw_audio,out/'source/acestep_startup_raw.wav')
tmp=tempfile.TemporaryDirectory(prefix='m51_intro_');frames=Path(tmp.name)
subprocess.run([F,'-v','error','-i',str(raw),'-vf','fps=30','-frames:v','60',str(frames/'%04d.png')],check=True)
a=np.stack([np.asarray(Image.open(p).convert('RGB')) for p in sorted(frames.glob('*.png'))]).astype(float)
base=np.asarray(Image.open(args.background).convert('RGB')).astype(float)
if a.shape!=(60,480,640,3) or base.shape!=(480,640,3):
 raise ValueError('Current intro profile needs a registered 640x480 video of at least two seconds')
with wave.open(str(raw_audio)) as raw_wav:
 raw_duration=raw_wav.getnframes()/raw_wav.getframerate()
tempo=math.sqrt(raw_duration/2)
if not .5<=tempo<=2:
 raise ValueError('Current two-stage intro tempo fit requires source duration 0.5..8s')
# Motion evidence only, not a subjective aesthetic score.
changes=np.mean(np.abs(np.diff(a,axis=0)),axis=(0,3));block=[]
for y in range(0,480,32):
 for x in range(0,640,32):block.append({'rect':[x,y,32,32],'mean_delta':float(changes[y:y+32,x:x+32].mean())})
block.sort(key=lambda d:d['mean_delta'],reverse=True)
scene=[float(np.abs(a[i]-a[i-1]).mean()) for i in range(1,len(a))]
# The approved plate is immutable. A feathered PC composite admits only light
# motion inside the core, never registering/moving architecture against it.
yy,xx=np.mgrid[:64,:128];r=((xx-64)/32)**2+((yy-14)/30)**2
mask=np.clip((1-r)/.28,0,1)*np.clip(yy/5,0,1)*np.clip((63-yy)/5,0,1)
images=[];previews=[]
for i,fr in enumerate(a):
 t=i/30
 blend=min(t/.20,1)*min(max((2-t)/.55,0),1)
 patch=base[200:264,256:384]*(1-mask[:,:,None]*blend)+fr[200:264,256:384]*mask[:,:,None]*blend
 # Opaque PC blended interior with binary chroma at outer boundary; no runtime alpha.
 alpha=np.where((mask>.02) & (blend>0) & (i<59),255,0).astype('uint8')
 rgba=np.dstack([np.clip(patch,0,255).astype('uint8'),alpha])
 images.append(Image.fromarray(rgba).resize((64,32),Image.Resampling.LANCZOS))
manifest=pack(images,out/'hybrid',30,86016,[256,200,128,64],profile='intro')
# Decode final hardware words, composite them over the exact formal plate.
for i in range(60):
 im=Image.fromarray(base.astype('uint8')); p=Image.open(out/f'hybrid/local_{i:04d}.png').resize((128,64),Image.Resampling.NEAREST);im.paste(p,(256,200),p)
 im.save(frames/f'preview_{i:04d}.png')
subprocess.run([F,'-v','error','-y','-i',str(raw_audio),'-af',f'atempo={tempo},atempo={tempo},afade=t=in:d=0.012,afade=t=out:st=1.85:d=0.15','-ar','48000','-ac','1','-t','2',str(out/'intro.wav')],check=True)
with wave.open(str(out/'intro.wav')) as w:
 data=w.readframes(w.getnframes());rate=w.getframerate();n=w.getnframes()
 if n<96000:data+=bytes((96000-n)*2)
 data=data[:192000]
with wave.open(str(out/'intro.wav'),'wb') as w:w.setparams((1,2,48000,96000,'NONE','not compressed'));w.writeframes(data)
(out/'intro_48k_mono_s16le.pcm').write_bytes(data)
subprocess.run([F,'-v','error','-y','-framerate','30','-i',str(frames/'preview_%04d.png'),'-i',str(out/'intro.wav'),'-frames:v','60','-c:v','libx264','-crf','18','-pix_fmt','yuv420p','-c:a','aac','-shortest',str(out/'intro_preview.mp4')],check=True)
sheet=Image.new('RGB',(960,780));d=ImageDraw.Draw(sheet)
for k,i in enumerate([0,8,16,24,32,40,48,56,59]):
 sheet.paste(Image.open(frames/f'preview_{i:04d}.png').resize((320,240)),((k%3)*320,(k//3)*260));d.text(((k%3)*320,(k//3)*260+240),f'{i/30:.2f}s hardware RGB565',fill='white')
sheet.save(out/'contact_sheet.png')
samples=np.frombuffer(data,dtype='<i2').astype(float)/32768
report={'source_video_bytes':raw.stat().st_size,'source_frames':49,'source_fps':24,'source_duration_s':49/24,'keyframes_retained':1,'full_screen_fps':0,'chosen_local_rect':[256,200,128,64],'local_fps':30,'local_frames':60,'motion_blocks_top8':block[:8],'scene_delta_max':max(scene),'scene_cut_threshold':20,'cuts_detected':sum(x>20 for x in scene),'strategy':'immutable approved first-frame plate; localized feathered PC composite inside core; 0.2s entry and 0.55s resolve; last sprite transparent','hardware_reads_intro_bytes':276480+192000,'runtime_alpha':False,'source_video_sha256':hashlib.sha256(raw.read_bytes()).hexdigest()}
(out/'video-analysis.json').write_text(json.dumps(report,indent=2))
q={'brief':'MUSIC_BRIEF.md','source_model':'ACE-Step 1.5 XL Turbo','seed':2026100401,'requested_duration_s':2,'raw_actual_duration_s':raw_duration,'processing':f'pitch-preserving atempo{tempo} twice to fit source into2s, 12ms fade in/150ms fade out, mono','samples':96000,'rate':48000,'channels':1,'peak':float(abs(samples).max()),'rms':float(np.sqrt(np.mean(samples*samples))),'clipped_samples':int(sum(abs(samples)>=1)),'last_sample':float(samples[-1]),'qc':'NEEDS HUMAN REVIEW','listening':'No audio-capable listening tool available; actual waveform technical checks only, subjective sound quality/vocal artifacts unverified','pcm_sha256':hashlib.sha256(data).hexdigest()}
(out/'music-report.json').write_text(json.dumps(q,indent=2));print(json.dumps(report,indent=2));print(q)

tmp.cleanup()
