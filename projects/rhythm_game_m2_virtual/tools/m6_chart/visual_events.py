"""Optional sample-timed visual events for the existing atomic TF song bank."""
import csv
import io
import struct
from decimal import Decimal, InvalidOperation
from pathlib import Path

from chart_cli import crc16

EVENT = struct.Struct('<IBBH')
MAX_EVENTS = 128
EVENT_OFFSET = 6656
IMAGE_SECTORS = 1801
MAX_IMAGES = 5
TYPES = {'BG_SET': 1, 'BLACKOUT': 2, 'SPECTRUM_MODE': 3, 'WAVE': 4}
MODES = {'PLAY': 1, 'LISTEN': 2, 'BOTH': 3}


def validate(events, samples, images, capabilities=3):
    if not 0 <= images <= MAX_IMAGES or capabilities not in (1, 2, 3):
        raise ValueError('unsupported image count or mode capability')
    if len(events) > MAX_EVENTS:
        raise ValueError('at most 128 visual events')
    previous = -1
    for sample, opcode, mode, arg in events:
        if not previous <= sample < samples or sample < 0:
            raise ValueError('event timestamps must be sorted and inside the song')
        if mode not in (1, 2, 3) or mode & ~capabilities:
            raise ValueError('event mode is unavailable for this song')
        if opcode not in TYPES.values():
            raise ValueError('unknown visual event type')
        valid = (0 <= arg < images if opcode == 1 else
                 arg in (0, 1) if opcode == 2 else
                 arg in (0, 1, 2) if opcode == 3 else 1 <= arg <= 2000)
        if not valid:
            raise ValueError('event argument out of range or image ID does not exist')
        previous = sample
    return events


def read_csv(path, samples, images, capabilities=3):
    with Path(path).open(encoding='utf-8-sig', newline='') as source:
        rows = csv.DictReader(source)
        fields = set(rows.fieldnames or [])
        if not {'type', 'arg0'} <= fields or not ({'time_ms', 'sample_position'} & fields):
            raise ValueError('events need time_ms (or sample_position),type,arg0; mode is optional')
        events = []
        for line, row in enumerate(rows, 2):
            try:
                raw = Decimal(row['sample_position']) if 'sample_position' in fields else Decimal(row['time_ms'])*48
                if not raw.is_finite() or raw != raw.to_integral_value():
                    raise ValueError('timestamp must resolve to an integer sample')
                opcode = TYPES[row['type'].strip().upper()]
                mode = MODES[row.get('mode', 'BOTH').strip().upper()]
                if any(int(row.get(key) or 0) != 0 for key in ('arg1', 'arg2')):
                    raise ValueError('arg1/arg2 are reserved and must be zero')
                events.append((int(raw), opcode, mode, int(row['arg0'])))
            except (KeyError, ValueError, InvalidOperation) as exc:
                raise ValueError(f'event CSV line {line}: {exc}') from exc
    return validate(events, samples, images, capabilities)


def compile_events(events, samples, images, capabilities=3):
    return b''.join(EVENT.pack(*event) for event in validate(events, samples, images, capabilities))


def decode_events(payload, samples, images, capabilities=3):
    if len(payload) % EVENT.size:
        raise ValueError('truncated EVENT.DAT')
    return validate(list(EVENT.iter_unpack(payload)), samples, images, capabilities)


def descriptor(payload, images, capabilities):
    if len(payload) % EVENT.size or len(payload) > MAX_EVENTS*EVENT.size:
        raise ValueError('invalid event payload length')
    body = struct.pack('<4sBBBBH20x', b'M6EV', 1, capabilities, len(payload)//8, images, crc16(payload))
    return body + struct.pack('<H', crc16(body))


def parse_descriptor(raw, samples):
    if len(raw) != 8192:
        raise ValueError('invalid metadata region')
    body = raw[32:62]
    if crc16(body) != struct.unpack_from('<H', raw, 62)[0]:
        raise ValueError('visual descriptor CRC mismatch')
    magic, version, capabilities, count, images, checksum = struct.unpack('<4sBBBBH20x', body)
    if magic != b'M6EV' or version != 1 or any(body[10:]):
        raise ValueError('invalid visual descriptor')
    payload = raw[EVENT_OFFSET:EVENT_OFFSET+count*8]
    if count > MAX_EVENTS or crc16(payload) != checksum:
        raise ValueError('visual payload CRC mismatch')
    events = decode_events(payload, samples, images, capabilities)
    if 8192 + samples*2 + images*IMAGE_SECTORS*512 > 16*1024*1024:
        raise ValueError('song assets exceed one bank')
    return {'capabilities': capabilities, 'events': len(events), 'images': images}


def compile_image(path):
    # Image layout, resizing and BMP encoding are entirely PC-side.
    from PIL import Image, ImageOps
    with Image.open(path) as source:
        rgb = ImageOps.fit(source.convert('RGB'), (640, 480), method=Image.Resampling.LANCZOS)
        output = io.BytesIO()
        rgb.save(output, format='BMP')
    return validate_image(output.getvalue())


def validate_image(data, width=640, height=480):
    expected_size = 54 + width*height*3
    if (len(data) != expected_size or data[:2] != b'BM' or
            struct.unpack_from('<I', data, 10)[0] != 54 or
            struct.unpack_from('<iiHHI', data, 18) != (width, height, 1, 24, 0)):
        raise ValueError(f'image must be uncompressed {width}x{height} 24-bit BMP with 54-byte header')
    return data + bytes((-len(data)) % 512)


def inspect(payload, samples, images, capabilities=3):
    events = decode_events(payload, samples, images, capabilities)
    names = {value: key for key, value in TYPES.items()}
    return {'events': len(events), 'images': images, 'capabilities': capabilities,
            'timeline': [{'sample_position': s, 'time_ms': s/48, 'type': names[t],
                          'mode_mask': m, 'arg0': a} for s, t, m, a in events]}
