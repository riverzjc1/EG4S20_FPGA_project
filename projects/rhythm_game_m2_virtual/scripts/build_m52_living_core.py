"""M5.2 fixed 64x64 core profile; offline blending, RGB565, no runtime alpha.

Two-second AI video becomes a smooth four-second breathing loop through cosine
time mapping. Only the sphere body is admitted, leaving orbital art stationary.
The intro is a one-shot ignition and resolve made from the same registered core.
"""
from pathlib import Path
import argparse,subprocess,tempfile,json,wave,hashlib,math
import numpy as np
from PIL import Image,ImageDraw
p=argparse.ArgumentParser();p.add_argument('--assets',required=True);p.add_argument('--ffmpeg',required=True);p.add_argument('--sfx-hex',required=True)
a=p.parse_args();root=Path(a.assets);F=a.ffmpeg
def cmd(*args):subprocess.run([F,'-v','error','-y',*map(str,args)],check=True)
def pcm_wav(path,data):
 with wave.open(str(path),'wb') as w:w.setparams((1,2,48000,len(data)//2,'NONE','not compressed'));w.writeframes(data)
def pack(frames,d,lba):
 d.mkdir(exist_ok=True);words=[];decoded=[]
 for i,im in enumerate(frames):
  v=np.asarray(im.resize((64,64),Image.Resampling.LANCZOS));rgb=v[:,:,:3].astype('uint16');alpha=v[:,:,3]
  q=((rgb[:,:,0]>>3)<<11)|((rgb[:,:,1]>>2)<<5)|(rgb[:,:,2]>>3)
  # Magenta is transparent; preserve both genuine black and near-key artwork.
  q=np.where(alpha<128,0xf81f,np.where(q==0xf81f,0xf81e,q)).astype('<u2')
  data=q.tobytes();hdr=bytearray(512);hdr[:8]=b'HDV1'+bytes([i,64,64,1]);hdr[8:10]=(sum(data)&65535).to_bytes(2,'little');words.append(bytes(hdr)+data)
  decoded_rgb=np.dstack([((q>>11)&31)*255//31,((q>>5)&63)*255//63,(q&31)*255//31]).astype('uint8')
  img=Image.fromarray(np.dstack([decoded_rgb,np.where(q==0xf81f,0,255).astype('uint8')]))
  img.save(d/f'frame_{i:03d}.png');decoded.append(img)
 data=b''.join(words);(d/'local_animation.bin').write_bytes(data)
 report={'profile':'core64','source':[64,64],'display_rect':[256,160,128,128],'fps':30,'frames':120,'loop_seconds':4,'format':'RGB565 little endian','chroma_key':'F81F','black_opaque':True,'frame_bytes':8704,'bytes':len(data),'sectors':len(data)//512,'lba':lba,'MB_per_s':.26112,'runtime_alpha':False,'sha256':hashlib.sha256(data).hexdigest()}
 (d/'manifest.json').write_text(json.dumps(report,indent=2));return decoded,report
def preview(base,decoded,d):
 with tempfile.TemporaryDirectory() as temp:
  t=Path(temp)
  sheet=Image.new('RGB',(960,780));dr=ImageDraw.Draw(sheet)
  for i,q in enumerate(decoded):
   im=base.copy();patch=q.resize((128,128),Image.Resampling.NEAREST);im.paste(patch,(256,160),patch);im.save(t/f'{i:03d}.png')
   if i in [0,15,30,45,60,75,90,105,119]:
    k=[0,15,30,45,60,75,90,105,119].index(i);sheet.paste(im.resize((320,240)),(k%3*320,k//3*260));dr.text((k%3*320,k//3*260+241),f'{i/30:.2f}s RGB565',fill='white')
  cmd('-framerate',30,'-i',t/'%03d.png','-c:v','libx264','-crf',18,'-pix_fmt','yuv420p',d/'hardware_preview.mp4')
  cmd('-i',d/'hardware_preview.mp4','-vf','fps=15,scale=640:480:flags=lanczos','-loop',0,d/'hardware_preview.gif')
  sheet.save(d/'contact_sheet.png')
reports=[];sources=[]
yy,xx=np.mgrid[:128,:128];radius=((xx-64)/36)**2+((yy-52)/39)**2
mask=np.clip((1-radius)/.25,0,1)
body=np.clip((1-((xx-64)/37)**2-((yy-52)/40)**2)/.28,0,1)
def living_body(patch,phase):
 # Offline video effect: restrained internal liquid refraction, with the
 # exterior silhouette and orbital ribbons locked to the formal plate.
 sx=np.clip(xx+3*np.sin(phase+(yy-52)/11)*body,0,127)
 sy=np.clip(yy+2.5*np.cos(phase+(xx-64)/13)*body,0,127)
 ix=sx.astype(int);iy=sy.astype(int);fx=(sx-ix)[:,:,None];fy=(sy-iy)[:,:,None]
 q=patch[iy,ix]*(1-fx)*(1-fy)+patch[iy,np.minimum(ix+1,127)]*fx*(1-fy)+patch[np.minimum(iy+1,127),ix]*(1-fx)*fy+patch[np.minimum(iy+1,127),np.minimum(ix+1,127)]*fx*fy
 gain=1+body*(.15*np.sin(phase)+.10*np.cos(phase*2+(xx-64)/15+(yy-52)/17))
 return np.clip(q*gain[:,:,None],0,255)
for song,lba in [(1,94208),(2,98304)]:
 d=root/f'song0{song}';base=Image.open(d/'background.png').convert('RGB');plate=np.array(base,dtype=float);patch=plate[160:288,256:384]
 with tempfile.TemporaryDirectory() as temp:
  t=Path(temp);cmd('-i',d/'ltx_living_core_raw.mp4',t/'%03d.png')
  source=np.stack([np.array(Image.open(f).convert('RGB'),dtype=float) for f in sorted(t.glob('*.png'))]);sources.append(source)
  frames=[]
  for i in range(120):
   u=(.5-.5*math.cos(2*math.pi*i/120))*(len(source)-1);j=int(u);f=u-j
   motion=source[j]*(1-f)+source[min(j+1,len(source)-1)]*f
   nucleus=living_body(motion[160:288,256:384],2*math.pi*i/120)
   rgba=np.dstack([np.clip(patch*(1-mask[:,:,None])+nucleus*mask[:,:,None],0,255).astype('uint8'),np.where(mask>.01,255,0).astype('uint8')])
   frames.append(Image.fromarray(rgba))
  decoded,report=pack(frames,d/'hybrid',lba);preview(base,decoded,d)
  region=source[:,182:250,285:355]
  report.update(source_video_bytes=(d/'ltx_living_core_raw.mp4').stat().st_size,source_frames=len(source),source_fps=24,source_duration_s=len(source)/24,core_mean_temporal_delta=float(np.abs(np.diff(region,axis=0)).mean()),core_mean_temporal_std=float(region.std(axis=0).mean()),method='AI sphere-body motion; offline liquid refraction and spatial luminous breathing inside nucleus; feathered composite; cosine forward/backward timeline')
  (d/'video-analysis.json').write_text(json.dumps(report,indent=2));reports.append(report)
# Startup: visible rising light throughout the actual sphere, then resolve onto
# the formal still plate. Background, ribbons and UI never move.
d=root/'intro';d.mkdir(exist_ok=True);base=Image.open(root/'song01/background.png').convert('RGB');plate=np.array(base,dtype=float);patch=plate[160:288,256:384];frames=[]
source=sources[0]
for i in range(120):
 t=i/30;u=min(i/90,1)*(len(source)-1);j=int(u);f=u-j;video=source[j]*(1-f)+source[min(j+1,len(source)-1)]*f
 resolve=np.clip((4-t)/.7,0,1);motion=patch*(1-resolve)+video[160:288,256:384]*resolve
 ignition=.25+.75*np.clip(t/1.25,0,1);pulse=1+.12*math.sin(math.pi*np.clip((t-1.2)/1.4,0,1))
 colour=np.clip(motion*ignition*pulse,0,255);blended=patch*(1-mask[:,:,None])+colour*mask[:,:,None]
 frames.append(Image.fromarray(np.dstack([blended.astype('uint8'),np.where((mask>.01)&(i<119),255,0).astype('uint8')])))
decoded,report=pack(frames,d/'hybrid',102400);report['loop']=False;preview(base,decoded,d);reports.append(report)
audio=root/'audio';audio.mkdir(exist_ok=True)
cmd('-i',audio/'acestep_startup_raw.wav','-af','atempo=1.28,afade=t=in:d=0.012,afade=t=out:st=3.75:d=0.25','-ar',48000,'-ac',1,'-t',4,audio/'intro.wav')
with wave.open(str(audio/'intro.wav')) as w:data=w.readframes(w.getnframes())
data=(data+bytes(384000))[:384000];pcm_wav(audio/'intro.wav',data);(audio/'intro.pcm').write_bytes(data)
cmd('-i',audio/'acestep_menu_raw.wav','-ar',48000,'-ac',1,'-t',16,audio/'menu_uncut.wav')
with wave.open(str(audio/'menu_uncut.wav')) as w:raw=np.frombuffer(w.readframes(w.getnframes()),dtype='<i2').astype(float)
if len(raw)<768000:raise ValueError('Menu source shorter than sixteen seconds')
raw=raw[:768000];n=12000;mix=np.linspace(0,1,n);loop=np.concatenate([raw[n:-n],raw[-n:]*(1-mix)+raw[:n]*mix])
# Quarter-second equal-duration overlap removes the hard cut. Actual loop15.75s.
loop*=.55;data=np.clip(loop,-32768,32767).astype('<i2').tobytes();pcm_wav(audio/'menu_loop.wav',data);(audio/'menu.pcm').write_bytes(data)
cmd('-i',audio/'menu_loop.wav','-c:a','libmp3lame','-b:a','192k',audio/'menu_preview.mp3')
effects=[]
for length,frequencies,amplitude in [(1024,[880,1320],1700),(512,[130,260],2000),(512,[95],1100)]:
 t=np.arange(length)/48000;envelope=np.sin(np.linspace(0,math.pi,length))**2*np.exp(-t*100)
 signal=sum(np.sin(2*math.pi*f*t) for f in frequencies)/len(frequencies);effects.extend((signal*envelope*amplitude).astype('<i2'))
q=np.array(effects,dtype='<i2');Path(a.sfx_hex).write_text('\n'.join(f'{int(x)&65535:04x}' for x in q)+'\n',encoding='ascii')
pcm_wav(audio/'effects_preview.wav',np.concatenate([q[:1024],np.zeros(12000,dtype='<i2'),q[1024:1536],np.zeros(12000,dtype='<i2'),q[1536:]]).astype('<i2').tobytes())
for name in ['intro','menu']:
 data=(audio/f'{name}.pcm').read_bytes();v=np.frombuffer(data,dtype='<i2').astype(float)/32768
 reports.append({'name':name,'samples':len(v),'seconds':len(v)/48000,'peak':float(abs(v).max()),'rms':float(np.sqrt(np.mean(v*v))),'clipped':int((abs(v)>=1).sum()),'sha256':hashlib.sha256(data).hexdigest(),'source':'existing ACE-Step XL Turbo','listening':'NEEDS HUMAN REVIEW; waveform checks only'})
(root/'asset-report.json').write_text(json.dumps(reports,indent=2));print(json.dumps(reports,indent=2))
Path(a.sfx_hex).with_name('m2v_hybrid_package.vh').write_text('''// M5.2 fixed living-core profile; regenerated by build_m52_living_core.py.
`define HDV_FRAMES 120
`define HDV_SAMPLES_PER_FRAME 1600
`define HDV_LBA 32'd94208
`define HDV_JUDGE_BOTTOM 1
`define HDV_SONG2_LBA 32'd98304
`define HDV_INTRO_LBA 32'd102400
`define HDV_MENU_AUDIO_LBA 32'd106496
`define HDV_MENU_SAMPLES 756000
`define HDV_INTRO_AUDIO_LBA 32'd116736
`define HDV_INTRO_SAMPLES 192000
''',encoding='ascii')
