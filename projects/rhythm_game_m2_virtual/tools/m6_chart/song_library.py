"""Eighteen bounded TF song slots. Each slot has two 16 MiB banks.

The first 128 MiB (including formal media and the M6 CUSTOM record) is never
written. Slot records are the directory; there is no second index to reconcile.
"""
import hashlib
import json
import struct
import subprocess
import tempfile
import zipfile
import csv
import io
from pathlib import Path

from chart_cli import compile_chart, decode_chart, crc16, read_csv, statistics
from tf_chart import META, RECORD_SIZE, newest
import visual_events as visual

FIRST_LBA = 262144
BANK_SECTORS = 32768
AUDIO_SECTOR = 16
MAX_SAMPLES = 5760000


def slot_lba(song):
    if song not in range(3, 21):
        raise ValueError('library Song ID must be 3..20')
    return FIRST_LBA + (song-3)*2*BANK_SECTORS


def parse(raw):
    if len(raw) != RECORD_SIZE:
        return None
    magic, version, flags, length, sequence, sectors = META.unpack_from(raw)
    if (magic != b'M6TF' or version not in (2, 3, 4) or flags > 1 or raw[16] != 0xa5 or
            crc16(raw[:14]) != struct.unpack_from('<H', raw, 14)[0]):
        return None
    if flags == 1:
        return {'sequence': sequence, 'deleted': True, 'notes': 0} if length == sectors == 0 else None
    samples = sectors*256
    if not 14401 < samples <= MAX_SAMPLES:
        return None
    try:
        if version == 4:
            from piano_data import parse_descriptor
            extension = parse_descriptor(raw, samples, length)
            return {'sequence': sequence, 'deleted': False, 'notes': 0, 'samples': samples, **extension}
        extension = visual.parse_descriptor(raw, samples) if version == 3 else {}
        play = extension.get('capabilities', 3) & 1
        if play:
            if not 26 <= length <= 6164:
                return None
            notes, song = decode_chart(raw[256:256+length], samples)
            if song != 1:
                return None
        else:
            if length != 0:
                return None
            notes = []
    except ValueError:
        return None
    return {'sequence': sequence, 'deleted': False, 'notes': len(notes), 'samples': samples, **extension}


def inspect(raw, song):
    records = [parse(raw[:8192]), parse(raw[8192:])]
    active = newest(records)
    return {'song': song, 'records': records, 'selected': active,
            'track': records[active] if active is not None else None,
            'audio_lba': slot_lba(song)+active*BANK_SECTORS+AUDIO_SECTOR if active is not None else None}


def prepare(pack, songs):
    if len(set(songs)) != len(songs):
        raise ValueError('duplicate Song ID in one submission')
    prepared = []
    with zipfile.ZipFile(pack) as z:
        index = json.loads(z.read('package-index.json'))
        for song in songs:
            entry = next((e for e in index['tracks'] if e['song'].startswith(f'song{song:02d}-')), None)
            if entry is None:
                raise ValueError(f'pack has no Song{song:02d}')
            prefix = entry['song']+'/'
            spec = json.loads(z.read(prefix+'song.json'))
            if spec['song_id'] != song or spec['sample_rate'] != 48000 or spec['audio_format'] != 's16le mono':
                raise ValueError('song identity or audio format mismatch')
            audio = z.read(prefix+spec['assets']['audio'])
            if len(audio) != spec['audio_samples']*2 or not 14401 < spec['audio_samples'] <= MAX_SAMPLES:
                raise ValueError('PCM size/duration mismatch')
            # The generated manifest binds the PCM delivered by the composer.
            manifest = json.loads(z.read(prefix+entry.get('generated_directory', 'generated')+'/manifest.json'))
            if hashlib.sha256(audio).hexdigest() != manifest['audio_payload']['sha256']:
                raise ValueError('PCM checksum mismatch')
            capabilities = spec.get('capabilities', 3)
            notes = []
            if capabilities & 1:
                rows = csv.DictReader(io.StringIO(z.read(prefix+spec['assets']['chart']).decode('utf-8-sig')))
                if not {'sample_index', 'lane'} <= set(rows.fieldnames or []):
                    raise ValueError('package chart needs sample_index and lane columns')
                notes = [(int(r['sample_index']), int(r['lane']), int(r.get('flags', 0))) for r in rows]
            if len(notes) != spec['chart_notes']:
                raise ValueError('chart count does not match song metadata')
            packet = compile_chart(notes, 1, spec['audio_samples']) if capabilities & 1 else b''
            extra = {}
            if spec.get('piano_version') in (1, 2):
                from piano_data import decode
                if capabilities != 4 or spec['chart_notes'] != 0:
                    raise ValueError('first Piano format is Piano-only')
                data = z.read(prefix+spec['assets']['piano'])
                piano_groups=decode(data, spec['audio_samples'])
                practice = z.read(prefix+spec['assets']['practice'])
                if len(practice) != len(audio):
                    raise ValueError('GUIDE/PRACTICE sample lengths differ')
                paged = spec['piano_version'] == 2
                image = visual.validate_image(z.read(prefix+spec['assets']['score']),
                                              1280 if paged else 640, 960 if paged else 480)
                for key in ('piano', 'practice', 'score'):
                    name = spec['assets'][key]
                    if hashlib.sha256(z.read(prefix+name)).hexdigest() != manifest['piano_sha256'][name]:
                        raise ValueError('Piano asset checksum mismatch')
                extra = {'piano': data, 'practice': practice+bytes((-len(practice))%512), 'images': [image], 'capabilities': 4,
                         'piano_groups': len(piano_groups), 'piano_notes': sum(mask.bit_count() for _,_,mask,*_ in piano_groups),
                         'piano_paged': paged}
            elif spec.get('visual_version') == 1:
                events = z.read(prefix+spec['assets']['events'])
                images = [visual.validate_image(z.read(prefix+name)) for name in spec['assets']['images']]
                visual.decode_events(events, spec['audio_samples'], len(images), capabilities)
                for name in [spec['assets']['events'], *spec['assets']['images']]:
                    if hashlib.sha256(z.read(prefix+name)).hexdigest() != manifest['visual_sha256'][name]:
                        raise ValueError('visual asset checksum mismatch')
                extra = {'events': events, 'images': images, 'capabilities': capabilities}
            elif capabilities != 3 or 'visual_version' in spec:
                raise ValueError('mode capability requires supported visual metadata')
            # Up to 255 trailing zero samples make the on-card length exact in sectors.
            audio += bytes((-len(audio)) % 512)
            prepared.append({'song': song, 'samples': len(audio)//2, 'source_samples': spec['audio_samples'],
                             'title': spec['title'], 'packet': packet, 'audio': audio,
                             'stats': statistics(notes) if notes else {'notes': 0},
                             'sha256': hashlib.sha256(audio).hexdigest(), **extra})
    return prepared


def make_stage(item, sequence):
    packet = item['packet'] if item else b''
    sectors = len(item['audio'])//512 if item else 0
    extended = item is not None and 'events' in item
    piano = item is not None and 'piano' in item
    if piano:
        from piano_data import decode, descriptor
        packet = item['piano']
        decode(packet, sectors*256)
        if len(item['practice']) != len(item['audio']):
            raise ValueError('Piano audio lengths differ')
    header = META.pack(b'M6TF', 4 if piano else 3 if extended else 2, int(item is None), len(packet), sequence, sectors)
    stage = bytearray(b'\xff'*8192)
    stage[:16] = header+struct.pack('<H', crc16(header))
    stage[16] = 0xff
    stage[256:256+len(packet)] = packet
    if extended:
        visual.decode_events(item['events'], sectors*256, len(item['images']), item['capabilities'])
        stage[32:64] = visual.descriptor(item['events'], len(item['images']), item['capabilities'])
        stage[visual.EVENT_OFFSET:visual.EVENT_OFFSET+len(item['events'])] = item['events']
    if piano:
        stage[32:64] = descriptor(packet, item.get('piano_paged', False))
    result = bytes(stage)+(item['audio'] if item else b'')+(item['practice'] if piano and not item.get('piano_paged') else b'')+b''.join(item.get('images', []) if item else [])
    if len(result) > BANK_SECTORS*512:
        raise ValueError('song assets exceed one bank')
    return result


def image_operation(image, song, item=None, backup=None, status=False):
    import os
    with Path(image).open('rb' if status else 'r+b') as disk:
        base = slot_lba(song)*512
        def read(position, size):
            disk.seek(position)
            data = disk.read(size)
            if len(data) != size:
                raise ValueError('image too short for bounded song library')
            return data
        before = read(base, 8192)+read(base+BANK_SECTORS*512, 8192)
        result = inspect(before, song)
        if status:
            return result
        active = result['selected']
        bank = 0 if active is None else 1-active
        sequence = 1 if active is None else (result['track']['sequence']+1)&0xffffffff
        stage = make_stage(item, sequence)
        position = base+bank*BANK_SECTORS*512
        old = read(position, BANK_SECTORS*512)
        with Path(backup).open('xb') as saved:
            saved.write(old)
            saved.flush()
            os.fsync(saved.fileno())
        disk.seek(position); disk.write(stage); disk.flush()
        os.fsync(disk.fileno())
        if read(position, len(stage)) != stage:
            raise IOError('staging readback mismatch')
        committed = bytearray(stage); committed[16] = 0xa5
        disk.seek(position); disk.write(committed[:512]); disk.flush(); os.fsync(disk.fileno())
        if read(position, len(stage)) != committed:
            raise IOError('committed readback mismatch')
        after = read(base, 8192)+read(base+BANK_SECTORS*512, 8192)
        return {'result': 'SAVED' if item else 'DELETED', **inspect(after, song)}


def drive_operation(drive, song, item=None, backup=None, status=False):
    drive = drive.upper().rstrip(':')
    if len(drive) != 1 or not drive.isalpha():
        raise ValueError('invalid drive letter')
    with tempfile.TemporaryDirectory(prefix='m6song_') as temporary:
        root = Path(temporary)
        args = ['powershell.exe', '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File',
                str(Path(__file__).with_name('tf_raw.ps1')), '-Drive', drive, '-SongSlot', str(song),
                '-RegionFile', str(root/'region.bin'), '-ResultFile', str(root/'native.json')]
        def invoke():
            p = subprocess.run(args, capture_output=True, text=True)
            if p.returncode:
                raise IOError(p.stderr.strip() or p.stdout.strip())
            return (root/'region.bin').read_bytes()
        before = invoke()
        result = inspect(before, song)
        if status:
            return result
        active = result['selected']; bank = 0 if active is None else 1-active
        sequence = 1 if active is None else (result['track']['sequence']+1)&0xffffffff
        stage = make_stage(item, sequence); (root/'stage.bin').write_bytes(stage)
        args += ['-StageFile', str(root/'stage.bin'), '-Bank', str(bank), '-BeforeHash', hashlib.sha256(before).hexdigest(),
                 '-BackupFile', str(Path(backup).resolve())]
        after = invoke()
        expected = bytearray(before); committed = bytearray(stage[:8192]); committed[16] = 0xa5
        expected[bank*8192:(bank+1)*8192] = committed
        if after != expected:
            raise IOError('directory readback mismatch')
        result = {'result': 'SAVED' if item else 'DELETED', **inspect(after, song)}
        result['native'] = json.loads((root/'native.json').read_text(encoding='utf-8-sig'))
        return result


def execute(args):
    songs = getattr(args, 'songs', list(range(3, 21)))
    items = prepare(args.pack, songs) if args.command in ('song-import', 'song-plan') else []
    plan = [{'song': e['song'], 'notes': e['stats']['notes'], 'samples': e['samples'],
             'piano_groups': e.get('piano_groups',0), 'piano_notes': e.get('piano_notes',0),
             'audio_sha256': e['sha256'], 'bank_a_lba': slot_lba(e['song']),
             'bank_b_lba': slot_lba(e['song'])+BANK_SECTORS} for e in items]
    if args.command == 'song-plan':
        return {'result': 'VALIDATED_PLAN', 'requires_firmware': 'M6.5 Piano candidate' if any('piano' in e for e in items) else 'Visual Event v3 build (not formal 22)' if any('events' in e for e in items) else '22 or later song-library build',
                'legacy_package_lbas': 'ignored; relocated beyond protected media and CUSTOM', 'tracks': plan}
    handler = image_operation if args.image else drive_operation
    if args.command != 'song-status':
        args.backup.mkdir(parents=True, exist_ok=False)
        (args.backup/'plan.json').write_text(json.dumps(plan, indent=2), encoding='utf-8')
    results = []
    for song in songs:
        item = next((e for e in items if e['song'] == song), None)
        backup = args.backup/f'song{song:02d}-inactive-before.bin' if args.command != 'song-status' else None
        results.append(handler(args.image or args.drive, song, item, backup, args.command == 'song-status'))
        if args.command != 'song-status':
            (args.backup/'results.json').write_text(json.dumps(results, indent=2), encoding='utf-8')
    return {'result': 'READ' if args.command == 'song-status' else 'SUBMITTED', 'tracks': results,
            'firmware': 'requires song-library build; card write alone does not add songs to 21'}


def build(args):
    """An editable chart plus 48 kHz mono music creates the same import format."""
    import wave
    if args.audio.suffix.lower() == '.wav':
        try:
            with wave.open(str(args.audio), 'rb') as wav:
                if wav.getnchannels() != 1 or wav.getsampwidth() != 2 or wav.getframerate() != 48000 or wav.getcomptype() != 'NONE':
                    raise ValueError('WAV must be uncompressed 48kHz 16-bit mono; convert before packaging')
                audio = wav.readframes(wav.getnframes())
                if len(audio) != wav.getnframes()*2:
                    raise ValueError('truncated WAV payload')
        except (wave.Error, EOFError) as exc:
            raise ValueError('invalid WAV file') from exc
    else:
        if args.audio.suffix.lower() not in ('.pcm', '.raw', '.s16le', '.bin'):
            raise ValueError('audio must be WAV or raw PCM; convert compressed audio before packaging')
        audio = args.audio.read_bytes()
    if len(audio)%2 or not 14401 < len(audio)//2 <= MAX_SAMPLES:
        raise ValueError('PCM must be s16le mono, 48kHz, 0.3..120 seconds')
    modes = getattr(args, 'modes', ['play', 'listen'])
    capabilities = sum({'play': 1, 'listen': 2}[mode] for mode in set(modes))
    if capabilities & 1 and not args.chart:
        raise ValueError('PLAY requires --chart')
    if not capabilities & 1 and args.chart:
        raise ValueError('LISTEN-only must omit --chart')
    notes = read_csv(args.chart) if args.chart else []
    if notes:
        compile_chart(notes, 1, len(audio)//2)
    event_path = getattr(args, 'events', None)
    image_paths = getattr(args, 'image', [])
    extended = bool(event_path or image_paths or capabilities != 3)
    assets = {}
    if extended:
        images = [visual.compile_image(path) for path in image_paths]
        events = visual.read_csv(event_path, len(audio)//2, len(images), capabilities) if event_path else []
        assets['EVENT.DAT'] = visual.compile_events(events, len(audio)//2, len(images), capabilities)
        for index, data in enumerate(images):
            assets[f'BG{index:02d}.bmp'] = data[:921654]
        if 8192+(len(audio)+511)//512*512+len(images)*visual.IMAGE_SECTORS*512 > BANK_SECTORS*512:
            raise ValueError('song assets exceed one bank')
    prefix = f'song{args.song:02d}-user/'
    spec = {'schema_version': 1, 'song_id': args.song, 'title': args.title or f'Song{args.song:02d}',
            'sample_rate': 48000, 'audio_format': 's16le mono', 'audio_samples': len(audio)//2,
            'chart_notes': len(notes), 'assets': {'audio': 'audio.pcm', 'chart': 'chart.csv'}}
    if extended:
        spec.update(visual_version=1, capabilities=capabilities)
        spec['assets'].update(events='EVENT.DAT', images=[name for name in assets if name.endswith('.bmp')])
    chart = 'sample_index,lane\n'+''.join(f'{s},{lane}\n' for s, lane, _ in notes)
    with zipfile.ZipFile(args.output, 'x', compression=zipfile.ZIP_DEFLATED) as z:
        z.writestr('package-index.json', json.dumps({'tracks': [{'song': prefix.rstrip('/')}]}))
        z.writestr(prefix+'song.json', json.dumps(spec, ensure_ascii=False))
        z.writestr(prefix+'audio.pcm', audio)
        z.writestr(prefix+'chart.csv', chart)
        for name, data in assets.items():
            z.writestr(prefix+name, data)
        z.writestr(prefix+'generated/manifest.json', json.dumps({
            'audio_payload': {'sha256': hashlib.sha256(audio).hexdigest()},
            'visual_sha256': {name: hashlib.sha256(data).hexdigest() for name, data in assets.items()}}))
    return {'result': 'BUILT', 'output': str(args.output), 'song': args.song,
            'capabilities': capabilities, 'event_count': len(assets.get('EVENT.DAT', b''))//8,
            **(statistics(notes) if notes else {'notes': 0})}
