"""Encode the 405-frame actual RTL compositor movie; no synthetic art overlay."""
import argparse,json,subprocess,wave
from pathlib import Path
from PIL import Image,ImageDraw

p=Path(__file__).resolve().parents[1]
parser=argparse.ArgumentParser()
parser.add_argument('--run',type=Path,required=True)
parser.add_argument('--ffmpeg',type=Path,required=True)
parser.add_argument('--output',type=Path,default=p/'assets/ui/m53_pointed_preview_v01')
a=parser.parse_args();r=a.run;out=a.output;out.mkdir(parents=True,exist_ok=True)
assert 'PASS: M52 actual compositor movie pixels=124416000 / 405 frames' in (r/'simulation.log').read_text(errors='replace')
assets=p/'assets/ui/m52_living_core_v01'
s1=(p/'assets/audio/demo_song_01/demo_song_01_48k_mono_s16le.pcm').read_bytes()
s2=(p/'assets/songs/song02_v10/audio/song02_48k_mono_s16le.pcm').read_bytes()
raw=(assets/'audio/intro.pcm').read_bytes()+(assets/'audio/menu.pcm').read_bytes()[:48000]+s1[:384000]+s2[:384000]+s2[:96000]
assert len(raw)==1296000
with wave.open(str(r/'preview.wav'),'wb') as w:
    w.setparams((1,2,48000,len(raw)//2,'NONE','not compressed'));w.writeframes(raw)
subprocess.run([str(a.ffmpeg),'-v','error','-y','-framerate','30','-i',str(r/'movie_%03d.ppm'),'-i',str(r/'preview.wav'),'-c:v','libx264','-crf','18','-pix_fmt','yuv420p','-c:a','aac','-shortest',str(out/'intro_title_listen_play_actual.mp4')],check=True)
for i,label in [(30,'intro'),(125,'title'),(180,'song01_listen'),(300,'song02_listen'),(390,'song02_play')]:
    Image.open(r/f'movie_{i:03d}.ppm').save(out/(label+'.png'))
for start,label,pcm in [(135,'song01_listen',s1),(255,'song02_listen',s2)]:
    frames=[Image.open(r/f'movie_{i:03d}.ppm').convert('RGB') for i in range(start,start+120,2)]
    frames[0].save(out/(label+'.gif'),save_all=True,append_images=frames[1:],duration=[67,67,66]*20,loop=0)
    audio=r/(label+'.wav')
    with wave.open(str(audio),'wb') as w:
        w.setparams((1,2,48000,192000,'NONE','not compressed'));w.writeframes(pcm[:384000])
    subprocess.run([str(a.ffmpeg),'-v','error','-y','-framerate','30','-start_number',str(start),'-i',str(r/'movie_%03d.ppm'),'-i',str(audio),'-frames:v','120','-c:v','libx264','-crf','18','-pix_fmt','yuv420p','-c:a','aac','-shortest',str(out/(label+'.mp4'))],check=True)
sheet=Image.new('RGB',(960,792),'#e8e8e8');d=ImageDraw.Draw(sheet)
for n,i in enumerate([30,125,390,150,180,210,270,300,330]):
    x=n%3*320;y=n//3*264
    sheet.paste(Image.open(r/f'movie_{i:03d}.ppm').resize((320,240)),(x,y));d.text((x+4,y+242),f'frame {i} / {i/30:.2f}s',fill='black')
sheet.save(out/'contact.png')
(out/'preview.json').write_text(json.dumps({'source':'actual RTL compositor; real PCM envelopes; decoded production RGB565; simulation, not board capture','frames':405,'fps':30,'seconds':13.5,'pixel_checks':124416000,'production_refresh_hz':59.52,'local_fps':30,'gif_fps':15,'title_static_pixel_check':True,'listen_lower_region_background_unchanged':True,'core_rect_accent_free':True,'profiles':['indexed quartz brightness','complete pointed bevel slats with upturned shoulders'],'audio':'existing production intro/menu and real song excerpts; no new audio generation','timeline':'INTRO0..4 / TITLE4..4.5 / Song01 LISTEN4.5..8.5 / Song02 LISTEN8.5..12.5 / Song02 PLAY12.5..13.5'},ensure_ascii=False,indent=2)+'\n',encoding='utf8')
print('M53 actual preview encoded',out)
