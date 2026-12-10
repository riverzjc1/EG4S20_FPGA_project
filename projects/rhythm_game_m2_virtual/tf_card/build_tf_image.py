"""Build a raw TF image from the packaged fixed-LBA regions."""
import argparse
import hashlib
import json
from pathlib import Path

root = Path(__file__).resolve().parent
parser = argparse.ArgumentParser()
parser.add_argument('--output', type=Path, default=root / 'TF_playback.img')
parser.add_argument('--verify-only', action='store_true')
args = parser.parse_args()
manifest = json.loads((root / 'regions.json').read_text('utf8'))
regions = manifest['regions']
end = 0
for region in regions:
    source = (root / region['file']).resolve()
    if not source.is_relative_to(root) or region['offset'] < end:
        raise ValueError('Invalid region path or overlapping regions')
    if source.stat().st_size != region['bytes'] or region['offset'] % 512 or region['bytes'] % 512:
        raise ValueError('Region length or sector alignment mismatch')
    with source.open('rb') as stream:
        actual = hashlib.file_digest(stream, 'sha256').hexdigest()
    if actual != region['sha256']:
        raise ValueError('Payload checksum mismatch: ' + region['file'])
    end = region['offset'] + region['bytes']
if end != manifest['image_bytes']:
    raise ValueError('Image extent mismatch')
print(f'Verified {len(regions)} regions, image length {end} bytes', flush=True)
if not args.verify_only:
    output = args.output.resolve()
    with output.open('xb') as image:
        image.truncate(end)
        for region in regions:
            image.seek(region['offset'])
            with (root / region['file']).open('rb') as source:
                while block := source.read(1024 * 1024):
                    image.write(block)
        image.flush()
        import os
        os.fsync(image.fileno())
    with output.open('rb') as stream:
        digest = hashlib.file_digest(stream, 'sha256').hexdigest()
    output.with_suffix(output.suffix + '.sha256').write_text(digest + '\n', encoding='ascii')
    print(str(output))
    print(digest)
