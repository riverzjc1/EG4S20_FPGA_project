"""Build the M1 raw-sector payload without writing a physical card.

LBA4096: one strict bottom-up RGB24 BMP. LBA8192: full 40s mono s16le.
The payload begins at LBA4096, leaving legacy test media at LBA0 intact.
"""
import argparse
import hashlib
import json
import struct
import wave
from pathlib import Path

import numpy as np
from PIL import Image


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--version', choices=['m1','m2'], default='m1')
    parser.add_argument('--output', type=Path, required=True)
    args = parser.parse_args()
    if args.output.exists():
        raise SystemExit('Choose a fresh output directory')
    assets = Path(__file__).resolve().parents[1] / 'assets'
    master = assets / 'ui/master/ui_play_master_v02_1280x720.png'
    bmp = assets / ('ui/fullscreen_640x480_m2/ui_play_bg.bmp' if args.version=='m2' else 'ui/current_640x480/ui_play_bg.bmp')
    with Image.open(master) as image:
        assert image.size == (1280, 720)
        expected = (image if args.version=='m2' else image.crop((160, 0, 1120, 720))).resize((640, 480), Image.Resampling.LANCZOS).convert('RGB')
    with Image.open(bmp) as image:
        assert np.array_equal(np.asarray(image), np.asarray(expected)), 'Adapted BMP differs from master crop'
    data = bmp.read_bytes()
    assert len(data) == 921654 and data[:2] == b'BM'
    assert struct.unpack_from('<I', data, 10)[0] == 54
    assert struct.unpack_from('<iiHHI', data, 18) == (640, 480, 1, 24, 0)
    song = assets / 'audio/demo_song_01'
    with wave.open(str(song / 'fpga-demo-song-01-v01-master.wav')) as wav:
        assert (wav.getnchannels(), wav.getsampwidth(), wav.getframerate(), wav.getnframes()) == (2, 2, 48000, 1920000)
        stereo = np.frombuffer(wav.readframes(wav.getnframes()), dtype='<i2').reshape(-1, 2).astype(np.int32)
    pcm = np.rint((stereo[:, 0] + stereo[:, 1]) / 2).astype('<i2').tobytes()
    assert pcm == (song / 'demo_song_01_48k_mono_s16le.pcm').read_bytes()
    start, audio = 4096 * 512, 8192 * 512
    payload = bytearray(audio - start + len(pcm))
    payload[:len(data)] = data
    payload[audio-start:] = pcm
    assert len(payload) % 512 == 0
    args.output.mkdir(parents=True)
    output = args.output / f'{args.version}_640_demo_v01_lba4096_payload.bin'
    output.write_bytes(payload)
    manifest = {'version': args.version.upper()+'-640-DEMO-v01', 'adaptation': 'full 1280x720 compressed to 640x480, inverse monitor fullscreen stretch' if args.version=='m2' else 'central 960x720 crop to 640x480', 'writeOffsetBytes': start,
                'bytes': len(payload), 'bmpLba': 4096, 'pcmLba': 8192,
                'pcmSamples': 1920000, 'pcmRateHz': 48000,
                'sha256': hashlib.sha256(payload).hexdigest(),
                'bmpSha256': hashlib.sha256(data).hexdigest(),
                'pcmSha256': hashlib.sha256(pcm).hexdigest(),
                'legacyPolicy': 'LBA0..4095 retained; do not write payload at LBA0'}
    (args.output / 'manifest.json').write_text(json.dumps(manifest, indent=2), encoding='utf-8')
    print(json.dumps(manifest, indent=2))


if __name__ == '__main__':
    main()
