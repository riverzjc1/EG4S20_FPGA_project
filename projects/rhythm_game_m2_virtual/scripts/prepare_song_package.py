"""M5 compile-time Song Package builder. FPGA reads BMP frames, never video.

Manifest owns asset paths/visual settings. --frames accepts ordered images;
--video asks installed ffmpeg for extraction. Non-640x480 sources are center
cropped to 16:9, then use M2's inverse fullscreen stretch to 640x480.
"""
import argparse
import csv
import hashlib
import json
import shutil
import struct
import subprocess
import wave
from pathlib import Path

import numpy as np
from PIL import Image

PROJECT = Path(__file__).resolve().parents[1]


def sha(p):
    return hashlib.sha256(p.read_bytes()).hexdigest()


def adapt(image):
    image = image.convert('RGB')
    if image.size != (640, 480):
        width, height = image.size
        if width * 9 > height * 16:
            cropped = height * 16 // 9
            left = (width - cropped) // 2
            image = image.crop((left, 0, left + cropped, height))
        elif width * 9 < height * 16:
            cropped = width * 9 // 16
            top = (height - cropped) // 2
            image = image.crop((0, top, width, top + cropped))
    return image.resize((640, 480), Image.Resampling.LANCZOS)


def build(package, output, frames=None, video=None, header_prefix="M5_SONG", rom_module="m2v_chart_rom"):
    data = json.loads(package.read_text(encoding='utf-8'))
    bits = data.get('sample_index_bits', 21)
    assert bits in (21, 23)
    assert data['sample_rate'] == 48000 and 768 <= data['audio_samples'] < 2**bits
    assert 200 <= data['approach_ms'] <= 2000
    assert data['animation']['fps'] in (1, 2, 4, 6, 8, 30)
    assert 1 < data['animation']['frame_count'] < 256
    assert data['animation']['frame_sectors'] == 1801
    if video and not shutil.which('ffmpeg'):
        raise SystemExit('ffmpeg is unavailable; provide extracted images with --frames')
    output.mkdir(parents=True, exist_ok=False)
    resource = lambda key: (package.parent / data['assets'][key]).resolve()
    background = resource('play_background')
    assert Image.open(background).size == (640, 480)
    assert len(background.read_bytes()) == 921654
    assert struct.unpack_from('<iiHHI', background.read_bytes(), 18) == (640, 480, 1, 24, 0)
    with wave.open(str(resource('audio_master'))) as master:
        assert master.getframerate() == 48000 and master.getsampwidth() == 2
        assert master.getnchannels() in (1, 2) and master.getnframes() == data['audio_samples']
        channels = master.getnchannels()
        raw = np.frombuffer(master.readframes(master.getnframes()), dtype='<i2').reshape(-1, channels).astype(np.int32)
        mono = np.rint(raw.mean(axis=1)).astype('<i2').tobytes()
    if resource('audio').exists():
        assert resource('audio').read_bytes() == mono, 'PCM must match master conversion'
    inputs = {'package': sha(package), 'converter': sha(Path(__file__))}
    for key in data['assets']:
        inputs[key] = hashlib.sha256(mono).hexdigest() if key == 'audio' and not resource(key).exists() else sha(resource(key))
    count, fps = data['animation']['frame_count'], data['animation']['fps']
    sequence_enabled = data['animation'].get('runtime_enabled', True)
    if not sequence_enabled and (frames or video):
        raise ValueError('Full-screen sequence disabled by this Song Package')
    if video:
        extracted = output / 'extracted'; extracted.mkdir()
        subprocess.run(['ffmpeg', '-nostdin', '-i', str(video), '-vf', f'fps={fps}',
                        '-frames:v', str(count), str(extracted / '%04d.png')], check=True)
        frames = extracted
    source_frames = sorted(p for p in frames.glob('*') if p.suffix.lower() in
                           ('.png', '.jpg', '.jpeg', '.bmp', '.webp', '.tif')) if frames else []
    if frames and len(source_frames) < count:
        raise ValueError('Insufficient input frames')
    if frames:
        inputs['frame_sources'] = {p.name: sha(p) for p in source_frames[:count]}
    anim = output / 'frames'; anim.mkdir()
    base = np.asarray(Image.open(background).convert('RGB')).astype(np.int16)
    yy, xx = np.indices((480, 640))
    manifest = []
    for index in range(count if sequence_enabled else 0):
        if frames:
            image = adapt(Image.open(source_frames[index]))
        else:
            # Deterministic gentle electric sweep, baked offline, no new RTL effect.
            # Preserve HUD and bottom key safe areas; frame zero is exact static.
            brightness_wave = (np.cos((yy / 48 + index * np.pi / 2)) + 1) / 2
            safe = (yy >= 96) & (yy < 332) & (xx >= 64) & (xx < 576)
            gain = 1 if index == 0 else 0.90 + safe * brightness_wave * 0.20
            image = Image.fromarray(np.clip(base * np.asarray(gain)[..., None] if index else base, 0, 255).astype('uint8'))
        p = anim / f'frame_{index:04d}.bmp'; image.save(p)
        assert p.stat().st_size == 921654
        manifest.append({'frame': index, 'file': p.name, 'lba': data['animation']['first_lba'] + index * 1801,
                         'bytes': p.stat().st_size, 'sha256': sha(p)})
    # Only animation sectors are written; M4.1 static/PCM/legacy remain untouched.
    payload = bytearray((count if sequence_enabled else 0) * 1801 * 512)
    for index in range(count if sequence_enabled else 0):
        raw = (anim / f'frame_{index:04d}.bmp').read_bytes()
        payload[index * 1801 * 512:index * 1801 * 512 + len(raw)] = raw
    binary = output / f"animation_lba{data['animation']['first_lba']}.bin"
    if sequence_enabled:
        binary.write_bytes(payload)
    background_payload = output / f"background_lba{data['tf']['background_lba']}.bin"
    background_payload.write_bytes(background.read_bytes().ljust(1801 * 512, b'\0'))
    audio_payload = output / f"audio_lba{data['tf']['audio_lba']}.bin"
    audio_payload.write_bytes(mono.ljust((len(mono) + 511) // 512 * 512, b'\0'))
    image = Image.open(background); image.resize((160, 120), Image.Resampling.LANCZOS).save(output / 'thumbnail.png')
    v = data['visual']; a = data['animation']; t = data['tf']
    defs = {'ID': data['song_id'], 'SAMPLE_BITS': bits, 'PREVIEW_MS': data['approach_ms'], 'AUDIO_LBA': t['audio_lba'],
            'AUDIO_SAMPLES': data['audio_samples'], 'BG_LBA': t['background_lba'],
            'ANIMATION_LBA': a['first_lba'], 'ANIMATION_FPS': fps, 'ANIMATION_FRAMES': count,
            'ANIMATION_LOOP': int(a['loop']), 'ANIMATION_ENABLED': int(sequence_enabled), 'MUSIC_VISUAL': int(v['enabled']),
            'CORE_COLOR': v['core_color'], 'SPECTRUM_COLOR': v['spectrum_color'],
            'BAND0_SHIFT': v['band_shift'][0], 'BAND1_SHIFT': v['band_shift'][1],
            'BAND2_SHIFT': v['band_shift'][2], 'BAND3_SHIFT': v['band_shift'][3],
            'PEAK_SHIFT': v['peak_shift'], 'VISUAL_ATTACK': v['attack']}
    header = '// Generated from Song Package; regenerate, do not edit.\n'
    for key, value in defs.items():
        header += f'`define {header_prefix}_{key} ' + (f"24'h{value}" if isinstance(value, str) else str(value)) + '\n'
    (output / 'm2v_song_package.vh').write_bytes(header.encode())
    notes = list(csv.DictReader(resource('chart').read_text(encoding='utf-8-sig').splitlines()))
    lanes = [[int(n['sample_index']) for n in notes if int(n['lane']) == lane] for lane in range(4)]
    assert sum(map(len, lanes)) == data['chart_notes']
    cursor_bits = 8 if data.get('formal_chart', {}).get('enabled', False) else 5
    assert all(len(lane) < 2**cursor_bits and lane == sorted(lane) for lane in lanes)
    rom = '// Generated from Song Package chart.csv. Samples at 48kHz.\n'
    rom += f'module {rom_module}(input wire [1:0] lane,input wire [{cursor_bits-1}:0] index,output reg [{bits-1}:0] target,output reg [{cursor_bits}:0] count);\nalways @(*)begin\ncase(lane)\n'
    for lane, targets in enumerate(lanes):
        rom += f"2'd{lane}:count={cursor_bits+1}'d{len(targets)};\n"
    rom += f"endcase\ntarget={bits}'h{2**bits-1:x};\ncase({{lane,index}})\n"
    for lane, targets in enumerate(lanes):
        for index, target in enumerate(targets):
            assert 0 <= target < data['audio_samples']
            rom += f"{cursor_bits+2}'d{lane * 2**cursor_bits + index}:target={bits}'d{target};\n"
    rom += f"default:target={bits}'h{2**bits-1:x};\nendcase\nend\nendmodule\n"
    (output / 'm2v_chart_rom.v').write_bytes(rom.encode())
    report = {'song_id': data['song_id'], 'format': 'BMP24 bottom-up uncompressed, offset54, 640x480',
              'adaptation': 'center 16:9 crop then inverse monitor stretch to 640x480; 640x480 inputs already adapted',
              'animation_scope': a['scope'], 'fps': fps if sequence_enabled else 0, 'frames': manifest,
              'payload': {'file': binary.name, 'offset_bytes': a['first_lba'] * 512,
                          'bytes': len(payload), 'sha256': sha(binary)} if sequence_enabled else None, 'inputs': inputs,
              'static_payload': {'file': background_payload.name, 'offset_bytes': t['background_lba'] * 512,
                                 'bytes': background_payload.stat().st_size, 'sha256': sha(background_payload)},
              'audio_payload': {'file': audio_payload.name, 'offset_bytes': t['audio_lba'] * 512,
                                'bytes': audio_payload.stat().st_size, 'sha256': sha(audio_payload)},
              'source': ('static formal artwork; full-screen sequence disabled' if not sequence_enabled else
                         'offline deterministic brightness sweep of existing approved background' if not frames else str(frames)),
              'FPGA_video_decode': False, 'RGB565_experiment_bytes_per_frame': 614400}
    (output / 'manifest.json').write_bytes((json.dumps(report, indent=2) + '\n').encode())
    return report


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('--package', type=Path, required=True)
    parser.add_argument('--output', type=Path, required=True)
    sources = parser.add_mutually_exclusive_group()
    sources.add_argument('--frames', type=Path)
    sources.add_argument('--video', type=Path)
    parser.add_argument('--header-prefix', default='M5_SONG')
    parser.add_argument('--rom-module', default='m2v_chart_rom')
    args = parser.parse_args()
    print(json.dumps(build(args.package, args.output, args.frames, args.video, args.header_prefix, args.rom_module), indent=2))
