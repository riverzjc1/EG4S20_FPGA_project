"""Offline HDV1 packer. Video preprocessing uses an explicitly supplied ffmpeg.
RGB565 zero is transparent. Input RGBA sprites or registered full-frame patches;
no runtime alpha/codec. The current board profile is deliberately fixed 64x32.
"""
import argparse, hashlib, json, math, struct, subprocess, tempfile
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw

RECT = [480, 224, 128, 64]
INTRO_RECT = [256, 200, 128, 64]
SAFE_ZONES = {
    'core_spectrum': [232, 112, 176, 240],
    'combo': [40, 16, 200, 88],
    'mode': [444, 20, 172, 40],
    'judgement_bottom': [224, 354, 192, 40],
    'keys_cues': [64, 394, 512, 86],
}

def overlaps(a, b):
    return a[0] < b[0]+b[2] and b[0] < a[0]+a[2] and a[1] < b[1]+b[3] and b[1] < a[1]+a[3]

def candidate(index, count):
    # Continuous light travelling along the right perspective rail. Fixed camera,
    # stable background, periodic trajectories; no changing scene geometry.
    yy, xx = np.mgrid[:32, :64]
    light = np.zeros((32, 64), dtype=float)
    phase = index/count
    for k in range(3):
        t = (phase+k/3) % 1
        cx = 5+54*t
        cy = 7+15*t
        light += np.exp(-((xx-cx)/3.4)**2-((yy-cy)/.8)**2)*(.65+.35*math.sin(math.pi*t))
        light += .18*np.exp(-((xx-cx)/7)**2-((yy-cy)/1.5)**2)
    light = np.clip(light, 0, 1)
    rgba = np.zeros((32, 64, 4), dtype=np.uint8)
    rgba[:, :, :3] = ((.8+.2*light[:, :, None])*np.array([145, 255, 244])).astype(np.uint8)
    rgba[:, :, 3] = np.where(light>.22, 255, 0)
    return Image.fromarray(rgba)

def pack(images, out, fps, lba, rect, full_frames=None, full_fps=2, full_lba=82944, profile='song'):
    if fps not in (15, 24, 30) or 48000 % fps:
        raise ValueError('15, 24 or 30 FPS supported')
    if len(images)>60 or not images:
        raise ValueError('1..60 frames in current 6-bit board profile')
    if profile == 'song' and any(overlaps(rect, zone) for zone in SAFE_ZONES.values()):
        raise ValueError('Local rectangle crosses a protected visual safe zone')
    if rect != (INTRO_RECT if profile == 'intro' else RECT):
        raise ValueError('Rectangle must match a compiled song/intro profile, source 64x32')
    out.mkdir(parents=True, exist_ok=False)
    blob = bytearray()
    previews = []
    for index, image in enumerate(images):
        a = np.array(image.convert('RGBA').resize((64, 32), Image.Resampling.LANCZOS))
        rgb = a[:, :, :3].astype(np.uint16)
        words = ((rgb[:, :, 0]>>3)<<11) | ((rgb[:, :, 1]>>2)<<5) | (rgb[:, :, 2]>>3)
        # Reserve zero exclusively for transparency. Keep opaque dark/black
        # content opaque with the nearest non-key RGB565 value (blue LSB).
        words[(words == 0) & (a[:, :, 3] >= 128)] = 1
        words[a[:, :, 3]<128] = 0
        payload = words.astype('<u2').tobytes()
        header = bytearray(512)
        header[:10] = struct.pack('<4sBBBBH', b'HDV1', index, 64, 32, 0, sum(payload)&65535)
        blob.extend(header+payload)
        rr = ((words>>11)*255//31).astype(np.uint8)
        gg = (((words>>5)&63)*255//63).astype(np.uint8)
        bb = ((words&31)*255//31).astype(np.uint8)
        decoded = np.stack([rr, gg, bb, np.where(words!=0, 255, 0).astype(np.uint8)], axis=2)
        frame = Image.fromarray(decoded)
        frame.save(out/f'local_{index:04d}.png')
        previews.append(frame)
    (out/'local_animation.bin').write_bytes(blob)
    background_manifest=None
    if full_frames:
        full_out=out/'background_sequence';full_out.mkdir()
        background_blob=bytearray()
        for index, image in enumerate(full_frames):
            frame_path=full_out/f'frame_{index:04d}.bmp'
            image.convert('RGB').resize((640,480),Image.Resampling.LANCZOS).save(frame_path)
            bmp=frame_path.read_bytes()
            if len(bmp)!=921654:raise ValueError('BMP24 frame size')
            background_blob.extend(bmp+bytes(922112-len(bmp)))
        (out/'background_sequence.bin').write_bytes(background_blob)
        background_manifest=dict(file='background_sequence.bin',first_lba=full_lba,
            frame_sectors=1801,frames=len(full_frames),fps=full_fps,bytes=len(background_blob),
            sha256=hashlib.sha256(background_blob).hexdigest(),
            runtime='Optional existing BMP sequence profile; not enabled for PLAY in this release')
    manifest = dict(schema='HDV1', rect=rect, source_size=[64,32], fps=fps,
        samples_per_frame=48000//fps, frame_count=len(images), loop=profile!='intro',
        chroma_key='0000', format='rgb565-le top-down', frame_sectors=9,
        payload_bytes_per_frame=4096, storage_bytes_per_frame=4608,
        first_lba=lba, bytes=len(blob), sha256=hashlib.sha256(blob).hexdigest(),
        tf_bytes_per_second=4608*fps, safe_zones=SAFE_ZONES,
        background_sequence_fps=full_fps if full_frames else 0,
        background_sequence=background_manifest,
        background_bytes_per_frame=921654, background_sectors_per_frame=1801,
        timeline='Audio Master sample position, 48kHz; last complete frame on miss',
        runtime='compiled metadata, no FAT/JSON parsing on FPGA')
    (out/'manifest.json').write_text(json.dumps(manifest,indent=2)+'\n')
    (out/'m2v_hybrid_package.vh').write_text(
        f'`define HDV_FRAMES {len(images)}\n`define HDV_SAMPLES_PER_FRAME {48000//fps}\n`define HDV_LBA 32\'d{lba}\n`define HDV_JUDGE_BOTTOM 1\n')
    write_manifest=[dict(file='local_animation.bin',lba=lba,bytes=len(blob),sha256=hashlib.sha256(blob).hexdigest())]
    if background_manifest:
        if full_lba < lba+len(blob)//512:raise ValueError('Overlapping TF ranges')
        write_manifest.append(dict(file='background_sequence.bin',lba=full_lba,bytes=len(background_blob),sha256=background_manifest['sha256']))
    (out/'tf-manifest.json').write_text(json.dumps(write_manifest,indent=2)+'\n')
    return manifest

def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--source',type=Path,help='RGBA PNG directory, static image, or video')
    parser.add_argument('--profile',choices=['song','intro'],default='song')
    parser.add_argument('--package',type=Path,help='Read FPS/count/LBA/safe rectangle from song.json hybrid_visual')
    parser.add_argument('--out',type=Path,required=True)
    parser.add_argument('--fps',type=int,default=30)
    parser.add_argument('--frames',type=int,default=60)
    parser.add_argument('--lba',type=int,default=81920)
    parser.add_argument('--crop',type=int,nargs=4,help='Input full-frame crop x y w h; precomposed matching patch')
    parser.add_argument('--ffmpeg',help='ffmpeg executable for video extraction')
    parser.add_argument('--full-fps',type=int,default=0,help='Optional meaningful scene changes; disabled by default')
    parser.add_argument('--full-lba',type=int,default=82944)
    args=parser.parse_args()
    if args.package:
        config=json.loads(args.package.read_text(encoding='utf-8-sig'))['hybrid_visual']
        if config['local_animation_rect']!=RECT:parser.error('Song Package rectangle does not match current board profile')
        args.fps=config['local_animation_fps'];args.frames=config['local_animation_frames'];args.lba=config['local_animation_first_lba']
    with tempfile.TemporaryDirectory(prefix='hdv_') as temp:
        full=None
        if not args.source:
            images=[candidate(i,args.frames) for i in range(args.frames)]
        elif args.source.is_dir():
            images=[Image.open(f).convert('RGBA') for f in sorted(args.source.iterdir())
                if f.suffix.lower() in ('.png','.jpg','.jpeg','.bmp','.webp')][:args.frames]
        elif args.source.suffix.lower() in ('.png','.jpg','.jpeg','.bmp','.webp'):
            images=[Image.open(args.source).convert('RGBA')]
        else:
            if not args.ffmpeg:parser.error('Video requires --ffmpeg')
            subprocess.run([args.ffmpeg,'-v','error','-i',str(args.source),'-vf',f'fps={args.fps}',
                '-frames:v',str(args.frames),str(Path(temp)/'local_%04d.png')],check=True)
            images=[Image.open(f).convert('RGBA') for f in sorted(Path(temp).glob('local_*.png'))]
            if args.full_fps>0:
                subprocess.run([args.ffmpeg,'-v','error','-i',str(args.source),'-vf',f'fps={args.full_fps}',
                    '-frames:v','4',str(Path(temp)/'full_%04d.png')],check=True)
                full=[Image.open(f).convert('RGB') for f in sorted(Path(temp).glob('full_*.png'))]
        if args.crop:
            x,y,w,h=args.crop
            if min(x,y)<0 or min(w,h)<=0 or any(x+w>im.width or y+h>im.height for im in images):
                parser.error('Crop outside source frame')
            images=[image.crop((x,y,x+w,y+h)) for image in images]
        elif args.source and any(im.size!=(64,32) for im in images):
            parser.error('Full images/video require --crop x y w h; use a registered patch or RGBA sprite')
        print(json.dumps(pack(images,args.out,args.fps,args.lba,INTRO_RECT if args.profile=='intro' else RECT,full,args.full_fps,args.full_lba,args.profile),indent=2))
if __name__=='__main__':main()
