"""Prepare the five fixed TF menu BMP slots and an existing Song20 score update.

No device access. Physical writes belong exclusively to tf_raw.ps1 and the
existing song-import transaction. The region is unallocated, not assumed blank.
"""
import argparse
import copy
import hashlib
import io
import json
import struct
import zipfile
from pathlib import Path

from PIL import Image

from song_library import BANK_SECTORS, FIRST_LBA, make_stage, prepare

FIRST_MENU_LBA = 1572864
STRIDE_SECTORS = 2048
SLOT_BYTES = STRIDE_SECTORS * 512
BMP_BYTES = 921654
PAGES = ('00_main.bmp', '01_rhythm_select.bmp', '02_watch_select.bmp',
         '03_piano_select.bmp', '04_help.bmp')


def sha(data):
    return hashlib.sha256(data).hexdigest()


def validate_bmp(data):
    if (len(data) != BMP_BYTES or data[:2] != b'BM' or
        struct.unpack_from('<IIIIiiHHII', data, 2) !=
        (BMP_BYTES, 0, 54, 40, 640, 480, 1, 24, 0, 921600)):
        raise ValueError('menu image must be exact bottom-up 640x480 RGB888 BMP')
    return data


def validate_payload(payload):
    if len(payload) != len(PAGES) * SLOT_BYTES:
        raise ValueError('menu payload must contain exactly five 1 MiB slots')
    for page in range(len(PAGES)):
        slot = payload[page*SLOT_BYTES:(page+1)*SLOT_BYTES]
        validate_bmp(slot[:BMP_BYTES])
        if any(slot[BMP_BYTES:]):
            raise ValueError('menu slot padding must be zero')


def update_score(pack, score, output):
    validate_bmp(score)
    old_item = prepare(pack, [20])[0]
    with zipfile.ZipFile(pack) as source:
        index = json.loads(source.read('package-index.json'))
        entry = next(t for t in index['tracks'] if t['song'].startswith('song20-'))
        prefix = entry['song'] + '/'
        spec = json.loads(source.read(prefix+'song.json'))
        score_path = prefix+spec['assets']['score']
        manifest_path = prefix+entry.get('generated_directory', 'generated')+'/manifest.json'
        original_score = validate_bmp(source.read(score_path))
        old_pixels = Image.open(io.BytesIO(original_score)).convert('RGB')
        new_pixels = Image.open(io.BytesIO(score)).convert('RGB')
        if old_pixels.crop((0, 76, 640, 300)).tobytes() != new_pixels.crop((0, 76, 640, 300)).tobytes():
            raise ValueError('score staff region y76..299 must remain byte-identical')
        manifest = json.loads(source.read(manifest_path))
        manifest['piano_sha256'][spec['assets']['score']] = sha(score)
        with zipfile.ZipFile(output, 'x') as dest:
            for entry_info in source.infolist():
                data = (score if entry_info.filename == score_path else
                        json.dumps(manifest, indent=2).encode() if entry_info.filename == manifest_path else
                        source.read(entry_info.filename))
                # ZipFile rewrites header_offset on the object it receives.
                # Keep the source directory intact for the byte verification.
                dest.writestr(copy.copy(entry_info), data)
        with zipfile.ZipFile(output) as changed:
            assert source.namelist() == changed.namelist()
            for name in source.namelist():
                if name not in (score_path, manifest_path):
                    assert source.read(name) == changed.read(name), name
    new_item = prepare(output, [20])[0]
    for name in ('audio', 'practice', 'piano', 'samples', 'piano_groups', 'piano_notes'):
        assert old_item[name] == new_item[name], name
    stage = make_stage(new_item, 2)
    return {'file': output.name, 'sha256': sha(output.read_bytes()), 'source_pack': str(pack),
            'source_pack_sha256': sha(Path(pack).read_bytes()), 'changed_entries': [score_path, manifest_path],
            'score_sha256': sha(score), 'score_staff_y76_299': 'BYTE_IDENTICAL',
            'guide_sha256': sha(new_item['audio']), 'practice_sha256': sha(new_item['practice']),
            'piano_sha256': sha(new_item['piano']), 'groups': new_item['piano_groups'],
            'notes': new_item['piano_notes'], 'samples': new_item['samples'],
            'validated_stage_bytes': len(stage)}


def build(source_dir, piano_pack, output):
    source_dir, piano_pack, output = map(Path, (source_dir, piano_pack, output))
    # Existing fixed map is authoritative: 18 slots, two 16 MiB banks each.
    song_end = FIRST_LBA + 18*2*BANK_SECTORS
    assert song_end == 1441792 and song_end < FIRST_MENU_LBA
    images = [validate_bmp((source_dir/name).read_bytes()) for name in PAGES]
    payload = b''.join(data + bytes(SLOT_BYTES-len(data)) for data in images)
    validate_payload(payload)
    output.mkdir(parents=True, exist_ok=False)
    payload_path = output/'menu-media-5m.bin'
    payload_path.write_bytes(payload)
    hd_result = None
    if (source_dir/'00_main_hd.bmp').exists():
        hd = (source_dir/'00_main_hd.bmp').read_bytes()
        if (len(hd) != 3686454 or hd[:2] != b'BM' or
            struct.unpack_from('<IIIIiiHHII', hd, 2) !=
            (3686454, 0, 54, 40, 1280, 960, 1, 24, 0, 3686400)):
            raise ValueError('HD main must be native bottom-up 1280x960 RGB888 BMP')
        hd_payload = hd + bytes(4*1024*1024-len(hd))
        hd_path = output/'menu-main-hd-4m.bin'
        hd_path.write_bytes(hd_payload)
        hd_result = {'file': hd_path.name, 'lba': 1597440, 'bytes': len(hd_payload),
                     'source_size': [1280, 960], 'display_size': [640, 480],
                     'sha256': sha(hd_payload), 'bmp_sha256': sha(hd),
                     'scaling': 'FPGA streaming 2:1 nearest-neighbour; no PC resize'}
    pages = [{'page': n, 'file': name, 'lba': FIRST_MENU_LBA+n*STRIDE_SECTORS,
              'bmp_bytes': len(data), 'sha256': sha(data)}
             for n, (name, data) in enumerate(zip(PAGES, images))]
    updated = update_score(piano_pack, (source_dir/'SCORE_MENU_CANDIDATE.bmp').read_bytes(),
                           output/'song20-piano-menu-20261027.zip')
    result = {'format': 'M6_MENU_BMP5_V1', 'status': 'PREPARED_NOT_WRITTEN',
              'first_lba': FIRST_MENU_LBA, 'stride_sectors': STRIDE_SECTORS,
              'end_lba_exclusive': FIRST_MENU_LBA+len(PAGES)*STRIDE_SECTORS,
              'song_library_end_lba_exclusive': song_end, 'bytes': len(payload),
              'file': payload_path.name, 'sha256': sha(payload), 'pages': pages,
              'song20_update': updated, 'main_hd': hd_result}
    (output/'manifest.json').write_text(json.dumps(result, ensure_ascii=False, indent=2), encoding='utf-8')
    return result


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--source-dir', type=Path, required=True)
    parser.add_argument('--piano-pack', type=Path, required=True)
    parser.add_argument('--out', type=Path, required=True)
    args = parser.parse_args()
    print(json.dumps(build(args.source_dir, args.piano_pack, args.out), ensure_ascii=False, indent=2))
