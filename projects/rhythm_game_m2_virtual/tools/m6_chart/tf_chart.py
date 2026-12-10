"""One CUSTOM slot in two raw TF records; no filesystem or PCM rewriting."""
import hashlib
import json
import struct
from pathlib import Path

LBA = 131072
OFFSET = LBA * 512
RECORD_SIZE = 8192
REGION_SIZE = RECORD_SIZE * 2
META = struct.Struct('<4sBBHIH')


def parse_record(raw):
    from chart_cli import crc16, decode_chart
    if len(raw) != RECORD_SIZE:
        return None
    magic, version, flags, length, sequence, reserved = META.unpack_from(raw)
    if (magic != b'M6TF' or version != 1 or flags > 1 or reserved != 0 or
            raw[16] != 0xa5 or crc16(raw[:14]) != struct.unpack_from('<H', raw, 14)[0]):
        return None
    if flags == 1:
        if length != 0:
            return None
        return {'sequence': sequence, 'deleted': True, 'notes': 0, 'song': None}
    if not 26 <= length <= 6164:
        return None
    try:
        notes, song = decode_chart(raw[256:256+length])
    except ValueError:
        return None
    return {'sequence': sequence, 'deleted': False, 'notes': len(notes), 'song': song}


def newest(records):
    a, b = records
    if a is None:
        return 1 if b else None
    if b is None:
        return 0
    delta = (b['sequence'] - a['sequence']) & 0xffffffff
    return 1 if 0 < delta < 0x80000000 else 0


def inspect_region(region):
    if len(region) != REGION_SIZE:
        raise ValueError('TF reserved region short read')
    records = [parse_record(region[i*RECORD_SIZE:(i+1)*RECORD_SIZE]) for i in range(2)]
    selected = newest(records)
    return {'lba': LBA, 'records': records, 'selected': selected,
            'custom': records[selected] if selected is not None else None}


def make_record(packet, sequence, committed=True):
    from chart_cli import crc16, decode_chart
    if packet is not None:
        decode_chart(packet)
    header = META.pack(b'M6TF', 1, int(packet is None), len(packet or b''), sequence, 0)
    raw = bytearray(b'\xff' * RECORD_SIZE)
    raw[:16] = header + struct.pack('<H', crc16(header))
    raw[16] = 0xa5 if committed else 0xff
    if packet is not None:
        raw[256:256+len(packet)] = packet
    return bytes(raw)


def transaction(region, packet):
    status = inspect_region(region)
    active = status['selected']
    bank = 0 if active is None else 1-active
    sequence = 1 if active is None else (status['custom']['sequence']+1) & 0xffffffff
    return bank, make_record(packet, sequence, False)


def image_operation(image, packet=None, operation='status', backup=None):
    """Image backend also serves as the executable transaction specification."""
    import os
    image = Path(image)
    with image.open('rb' if operation == 'status' else 'r+b') as disk:
        disk.seek(0, 2)
        if disk.tell() < OFFSET + REGION_SIZE:
            raise ValueError('image too small; need at least 64 MiB + 16 KiB')
        disk.seek(OFFSET)
        before = disk.read(REGION_SIZE)
        if operation == 'status':
            return inspect_region(before)
        if not backup:
            raise ValueError('write requires --backup path')
        bank, stage = transaction(before, packet)
        backup = Path(backup)
        # Persist the recovery copy before modifying the image.
        with backup.open('xb') as output:
            output.write(before)
            output.flush()
            os.fsync(output.fileno())
        position = OFFSET + bank*RECORD_SIZE
        disk.seek(position)
        disk.write(stage)
        disk.flush(); os.fsync(disk.fileno())
        disk.seek(position)
        if disk.read(RECORD_SIZE) != stage:
            raise IOError('staging readback mismatch; old record remains active')
        committed = bytearray(stage[:512]); committed[16] = 0xa5
        disk.seek(position); disk.write(committed)
        disk.flush(); os.fsync(disk.fileno())
        disk.seek(OFFSET); after = disk.read(REGION_SIZE)
        expected = bytearray(before)
        expected[bank*RECORD_SIZE:(bank+1)*RECORD_SIZE] = bytes(committed)+stage[512:]
        if after != expected:
            raise IOError('final readback mismatch; result unconfirmed')
        result = inspect_region(after)
        result.update(result='DELETED' if packet is None else 'SAVED', backup=str(backup),
                      region_sha256=hashlib.sha256(after).hexdigest())
        return result


def drive_operation(drive, packet=None, operation='status', backup=None):
    """Use the bounded Windows volume-lock helper, never an unguarded device file."""
    import subprocess
    import tempfile
    drive = drive.upper().rstrip(':')
    if len(drive) != 1 or not drive.isalpha():
        raise ValueError('drive must be a letter such as G:')
    with tempfile.TemporaryDirectory(prefix='m6tf_') as temp:
        root = Path(temp)
        region_file = root/'region.bin'
        result = root/'result.json'
        args = ['powershell.exe', '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File',
                str(Path(__file__).with_name('tf_raw.ps1')), '-Drive', drive,
                '-RegionFile', str(region_file), '-ResultFile', str(result)]
        completed = subprocess.run(args, capture_output=True, text=True)
        if completed.returncode:
            raise IOError(completed.stderr.strip() or completed.stdout.strip())
        before = region_file.read_bytes()
        if operation == 'status':
            return inspect_region(before)
        if not backup:
            raise ValueError('write requires --backup path')
        bank, stage = transaction(before, packet)
        source = root/'stage.bin'; source.write_bytes(stage)
        args += ['-StageFile', str(source), '-Bank', str(bank), '-BeforeHash',
                 hashlib.sha256(before).hexdigest(), '-BackupFile', str(Path(backup).resolve())]
        completed = subprocess.run(args, capture_output=True, text=True)
        if completed.returncode:
            raise IOError(completed.stderr.strip() or completed.stdout.strip())
        after = region_file.read_bytes()
        expected = bytearray(before)
        committed = bytearray(stage); committed[16] = 0xa5
        expected[bank*RECORD_SIZE:(bank+1)*RECORD_SIZE] = committed
        if after != expected:
            raise IOError('TF final readback mismatch; result unconfirmed')
        output = inspect_region(after)
        output.update({key.lower(): value for key, value in
                       json.loads(result.read_text(encoding='utf-8-sig')).items()})
        output['result'] = 'DELETED' if packet is None else 'SAVED'
        return output
