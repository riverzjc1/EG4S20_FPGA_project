"""M6TF v4 minimum Piano extension; reuse the existing song bank/CRC authority.

One pre-rendered 640x480 score page, 1..128 separated shared-duration chord
groups, MIDI48..72, four measures, GUIDE and PRACTICE of equal sample length.
PIANO.DAT: <IIIHBB onset, duration, 25-bit MIDI48 mask, x, y, measure.
This first format deliberately does not support overlapping groups or PLAY
on the same v4 record. Legacy v2/v3 records and their capabilities are intact.
"""
import struct
from chart_cli import crc16

GROUP = struct.Struct('<IIIHBB')


def decode(data, samples):
    if len(data) % 16 or not 1 <= len(data)//16 <= 128:
        raise ValueError('Piano needs 1..128 complete groups')
    previous = 0
    groups = list(GROUP.iter_unpack(data))
    if sum(mask.bit_count() for _,_,mask,*_ in groups)>2047:
        raise ValueError('first Piano statistics support at most 2047 target notes')
    for start, duration, mask, x, y, measure in groups:
        if not previous <= start or duration <= 0 or start+duration+7200 >= samples:
            raise ValueError('overlap or invalid Piano sample interval')
        if not 0 < mask < (1 << 25) or x >= 640 or measure >= 4:
            raise ValueError('Piano pitch/coordinate/measure out of range')
        previous = start+duration+14400
    return groups


def descriptor(data, paged=False):
    body = bytearray(30)
    struct.pack_into('<4sBBBBH', body, 0, b'M6EV', 2, 4, 0, 1, 0xffff)
    struct.pack_into('<BBHB', body, 10, len(data)//16, 0, crc16(data), 2 if paged else 3)
    body[15] = int(paged)  # Four score quadrants; one PRACTICE stream on card.
    return bytes(body)+struct.pack('<H', crc16(body))


def parse_descriptor(raw, samples, length):
    body = raw[32:62]
    if crc16(body) != struct.unpack_from('<H', raw, 62)[0]:
        raise ValueError('Piano descriptor CRC mismatch')
    if body[:10] != struct.pack('<4sBBBBH', b'M6EV', 2, 4, 0, 1, 0xffff):
        raise ValueError('unsupported Piano descriptor')
    count, reserved, checksum, tracks = struct.unpack_from('<BBHB', body, 10)
    paged = tracks == 2 and body[15] == 1
    if (reserved or (tracks, body[15]) not in ((3, 0), (2, 1)) or
            any(body[16:]) or length != count*16):
        raise ValueError('invalid Piano descriptor length/reserved fields')
    data = raw[256:256+length]
    groups = decode(data, samples)
    audio_bytes = samples * (2 if paged else 4)
    score_sectors = 7201 if paged else 1801
    if crc16(data) != checksum or 8192+audio_bytes+score_sectors*512 > 16*1024*1024:
        raise ValueError('Piano CRC or song bank capacity')
    return {'capabilities': 4, 'events': 0, 'images': 1, 'piano_groups': count,
            'piano_notes': sum(mask.bit_count() for _, _, mask, *_ in groups),
            'has_guide': not paged, 'has_practice': True, 'piano_paged': paged}
