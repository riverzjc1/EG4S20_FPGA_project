"""Repack the two archived AI master/sprite sheets; no music/RTL edits."""
from pathlib import Path
import json,hashlib,shutil
import numpy as np
from PIL import Image,ImageOps
project=Path(__file__).resolve().parents[1]
base=project/'assets/ui/themes_20261004'
yy,xx=np.indices((480,640));sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
manifest=[]
for index,song in enumerate(('demo_song_01','song02_v10')):
 d=base/f'song{index+1:02d}';static_lba=(4096,24576)[index];sequence_lba=(65536,73728)[index]
 master=ImageOps.fit(Image.open(d/'master/original.png').convert('RGB'),(1280,720),method=Image.Resampling.LANCZOS);master.save(d/'master/master_1280x720.png')
 im=ImageOps.fit(Image.open(d/'master/play_integrated.png').convert('RGB'),(640,480),method=Image.Resampling.LANCZOS);a=np.asarray(im).astype(float)
 gain=np.ones((480,640))*.80
 play=Image.fromarray(np.clip(a*gain[...,None],0,255).astype('uint8'));play.save(d/'play_640x480.bmp');play.save(project/'assets/songs'/song/'visual/play_background.bmp')
 blob=(d/'play_640x480.bmp').read_bytes();assert len(blob)==921654
 (d/f'background_lba{static_lba}.bin').write_bytes(blob+b'\0'*(1801*512-len(blob)))
 sheet=Image.open(d/'master/sequence_sheet.png').convert('RGB');w,h=sheet.size;payload=bytearray();frames=[]
 for n in range(4):
  box=(n%2*w//2,n//2*h//2,(n%2+1)*w//2,(n//2+1)*h//2)
  frame=ImageOps.fit(sheet.crop(box),(640,480),method=Image.Resampling.LANCZOS)
  gain=np.ones((480,640))*.80
  frame=Image.fromarray(np.clip(np.asarray(frame)*gain[...,None],0,255).astype('uint8'));p=d/'frames'/f'frame_{n:04d}.bmp';frame.save(p)
  blob=p.read_bytes();payload.extend(blob+b'\0'*(1801*512-len(blob)));frames.append({'file':p.relative_to(project).as_posix(),'lba':sequence_lba+n*1801,'sha256':sha(p)})
 (d/f'animation_lba{sequence_lba}.bin').write_bytes(payload)
 manifest.append({'song':index+1,'static_lba':static_lba,'sequence_lba':sequence_lba,'fps':2,'loop':True,'frames':frames,'source_sha256':sha(d/'master/original.png'),'sheet_sha256':sha(d/'master/sequence_sheet.png'),'adaptation':'1280x720 master; center crop4:3; Lanczos640x480; uniform80percent luminance only; no local masks','format':'BMP24 bottom-up54-byte header,1801 sectors/frame'})
shutil.copy2(base/'song01/animation_lba65536.bin',base/'title_animation_lba16384.bin')
(base/'manifest.json').write_bytes((json.dumps(manifest,indent=2)+'\n').encode())
print('PASS reproducible theme/watch packing')
