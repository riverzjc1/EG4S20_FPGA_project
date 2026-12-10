"""Prepare the three static HD photos and bounded TF payloads; never open a disk.

Only one 1280x960 RGB888 BMP per song is installed. Zoom preview images are
desktop review files, not separate backgrounds used by the FPGA.
"""
import argparse
import hashlib
import json
import zipfile
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont


SLOTS = ((3, 1632256, 'Canal of invention'),
         (4, 1640448, 'Rain-blue coast'),
         (5, 1648640, 'Homeward valley'))
SLOT_BYTES = 4 * 1024 * 1024


def sha(data):
    return hashlib.sha256(data).hexdigest()


def sampled(image, step):
    """Match the decoder's top/left sample of each block."""
    width, height = image.size
    pixels = list(image.getdata())
    result = Image.new('RGB', (width // step, height // step))
    result.putdata([pixels[y * width + x]
                    for y in range(0, height, step)
                    for x in range(0, width, step)])
    return result


def prepare(sources, out):
    out.mkdir(parents=True, exist_ok=False)
    previews = out / 'preview'
    previews.mkdir()
    records = []
    sheet = Image.new('RGB', (960, 3 * 274), '#101922')
    draw = ImageDraw.Draw(sheet)
    font = ImageFont.truetype('C:/Windows/Fonts/arial.ttf', 16)
    for row, (song, lba, title) in enumerate(SLOTS):
        source_path = sources / f'song{song:02d}-master.png'
        source = Image.open(source_path).convert('RGB')
        if source.width < 1280 or source.height < 960:
            raise ValueError('HD source must not be upscaled')
        if source.width * 3 != source.height * 4:
            raise ValueError('Expected a 4:3 source image')
        hd = source.resize((1280, 960), Image.Resampling.LANCZOS)
        bmp_path = out / f'song{song:02d}-hd.bmp'
        hd.save(bmp_path)
        data = bmp_path.read_bytes()
        assert (len(data) == 3686454 and data[:2] == b'BM'
                and int.from_bytes(data[10:14], 'little') == 54
                and int.from_bytes(data[28:30], 'little') == 24)
        payload = data + bytes(SLOT_BYTES - len(data))
        payload_name = f'song{song:02d}-hd-lba{lba}-4m.bin'
        (out / payload_name).write_bytes(payload)
        records.append({'song': song, 'title': title, 'file': payload_name,
                        'lba': lba, 'bytes': SLOT_BYTES,
                        'sha256': sha(payload), 'bmp': bmp_path.name,
                        'bmp_bytes': len(data), 'bmp_sha256': sha(data),
                        'input_size': [1280, 960],
                        'source': source_path.name,
                        'source_size': list(source.size),
                        'source_sha256': sha(source_path.read_bytes())})
        small = Image.new('RGB', (640, 480), 'black')
        small.paste(sampled(hd, 4), (160, 120))
        views = [small, sampled(hd, 2), hd.crop((320, 240, 960, 720))]
        for column, (scale, view) in enumerate(zip((50, 100, 200), views)):
            view.save(previews / f'song{song:02d}-{scale}-desktop-reference.png')
            sheet.paste(view.resize((320, 240), Image.Resampling.NEAREST),
                        (column * 320, row * 274 + 30))
            draw.text((column * 320 + 10, row * 274 + 5),
                      f'Song {song:02d}  /  {scale}%', font=font, fill='#edf1f4')
    sheet.save(out / 'three-songs-three-sizes.png')
    result = {'status': 'PREPARED_NOT_WRITTEN',
              'single_source_per_song': True, 'pixel_format': '24-bit RGB888 BMP',
              'output_size': [640, 480], 'payloads': records,
              'zoom': {'50': '320x240 centered; 4x source sampling',
                       '100': '640x480 fitted; 2x source sampling',
                       '200': 'central 640x480 crop; 1x source sampling'},
              'old_music_charts_banks': 'unchanged',
              'desktop_previews': 'review only; not written to TF'}
    (out / 'manifest.json').write_text(json.dumps(result, indent=2) + '\n', encoding='utf-8')
    with zipfile.ZipFile(out / 'static-gallery-tf-payloads.zip', 'x',
                         compression=zipfile.ZIP_DEFLATED, compresslevel=9) as z:
        for record in records:
            z.write(out / record['file'], record['file'])
        z.write(out / 'manifest.json', 'manifest.json')
        z.write(out / 'three-songs-three-sizes.png', 'three-songs-three-sizes.png')
    return result


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--sources', type=Path, required=True)
    parser.add_argument('--out', type=Path, required=True)
    args = parser.parse_args()
    print(json.dumps(prepare(args.sources, args.out), indent=2))
