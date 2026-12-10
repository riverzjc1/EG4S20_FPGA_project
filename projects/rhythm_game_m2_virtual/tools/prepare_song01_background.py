"""Prepare Song01's two BMP input sizes and staged TF payload; never opens a disk."""
import argparse
import hashlib
import json
from pathlib import Path
from PIL import Image


def prepare(master: Path, out: Path):
    out.mkdir(parents=True, exist_ok=False)
    source = Image.open(master).convert('RGB')
    hd = source.resize((1280, 960), Image.Resampling.LANCZOS)
    standard = hd.resize((640, 480), Image.Resampling.LANCZOS)
    records = []
    chunks = []
    for name, image, lba, slot in [('standard', standard, 1622016, 1024*1024),
                                    ('hd', hd, 1624064, 4*1024*1024)]:
        path = out / f'song01-{name}.bmp'
        image.save(path)
        data = path.read_bytes()
        assert data[:2] == b'BM' and int.from_bytes(data[10:14], 'little') == 54
        assert int.from_bytes(data[28:30], 'little') == 24 and len(data) <= slot
        chunks.append(data + bytes(slot-len(data)))
        records.append({'file': path.name, 'input_size': list(image.size), 'lba': lba,
                        'slot_bytes': slot, 'bmp_bytes': len(data),
                        'sha256': hashlib.sha256(data).hexdigest()})
    standard.save(out/'song01-preview.png')
    # The decoder retains top/left samples of each 2x2 source block.
    hd.crop((0, 0, 1280, 960)).save(out/'song01-hd-source.png')
    payload = b''.join(chunks)
    (out/'song01-background-5m.bin').write_bytes(payload)
    result = {'status': 'PREPARED_NOT_WRITTEN', 'first_lba': 1622016,
              'bytes': len(payload), 'output_size': [640, 480], 'pages': records,
              'sha256': hashlib.sha256(payload).hexdigest(),
              'hardware_scale': '1280x960 RGB888 -> 640x480, streaming 2:1 nearest neighbour',
              'source': str(master), 'source_sha256': hashlib.sha256(master.read_bytes()).hexdigest()}
    (out/'manifest.json').write_text(json.dumps(result, ensure_ascii=False, indent=2)+'\n', encoding='utf-8')
    return result


if __name__ == '__main__':
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--master', type=Path, required=True)
    p.add_argument('--out', type=Path, required=True)
    a = p.parse_args()
    print(json.dumps(prepare(a.master, a.out), ensure_ascii=False, indent=2))
