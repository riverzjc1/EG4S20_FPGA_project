"""M6 editable Tap charts: inspect / MIDI draft / compile / UART atomic upload."""
from __future__ import annotations

import argparse
import binascii
import csv
import io
import json
import struct
import sys
import time
import zipfile
from collections import Counter, defaultdict
from decimal import Decimal, InvalidOperation, ROUND_HALF_UP
from pathlib import Path

CAPACITY = 1024
RATE = 48000
SONG_SAMPLES = (1920000, 4320000)
HEADER = struct.Struct('<4sBBHH4H')
EVENT = struct.Struct('<IBB')
REASONS = {1: '请停留在 SELECT', 2: '非法 header/容量/长度', 3: '非法事件/顺序/时长',
           4: 'CRC 错误', 5: '接收超时', 6: '非法 commit 命令', 7: 'UART 帧错误'}


def crc16(data: bytes) -> int:
    return binascii.crc_hqx(data, 0xffff)


def ms_to_sample(value: str) -> int:
    try:
        ms = Decimal(value)
        if not ms.is_finite() or ms < 0:
            raise ValueError('time_ms 必须是非负有限数')
        return int((ms * 48).to_integral_value(rounding=ROUND_HALF_UP))
    except InvalidOperation as exc:
        raise ValueError(f'非法 time_ms: {value}') from exc


def read_csv(path: Path) -> list[tuple[int, int, int]]:
    lines = [s for s in path.read_text(encoding='utf-8-sig').splitlines()
             if s.strip() and not s.lstrip().startswith('#')]
    if not lines:
        return []
    # CSV and a simple whitespace-separated .txt use the same column meanings.
    rows = list(csv.reader(lines)) if ',' in lines[0] else [s.split() for s in lines]
    names = [s.strip().lower() for s in rows[0]]
    if names[0] in ('time_ms', 'sample_position', 'sample_index'):
        if len(names) not in (2, 3) or names[1] != 'lane' or (len(names) == 3 and names[2] != 'flags'):
            raise ValueError('列必须为 time_ms,lane[,flags] 或 sample_position,lane[,flags]')
        sample_column = names[0] in ('sample_position', 'sample_index')
        rows = rows[1:]
    else:
        sample_column = False
    notes = []
    for index, row in enumerate(rows, 1):
        if len(row) not in (2, 3):
            raise ValueError(f'事件行 {index}: 需要2或3列')
        try:
            position = int(row[0]) if sample_column else ms_to_sample(row[0])
            notes.append((position, int(row[1]), int(row[2]) if len(row) == 3 else 0))
        except ValueError as exc:
            raise ValueError(f'事件行 {index}: {exc}') from exc
    return notes


def validate(notes: list[tuple[int, int, int]], song: int, sample_limit=None) -> None:
    if song not in (0, 1):
        raise ValueError('song 必须为0(Song01)或1(Song02)')
    if not 1 <= len(notes) <= CAPACITY:
        raise ValueError(f'notes 必须为1..{CAPACITY}，实际 {len(notes)}')
    previous, lane_last = -1, [-1] * 4
    for i, (sample, lane, flags) in enumerate(notes, 1):
        if lane not in range(4) or flags != 0:
            raise ValueError(f'事件 {i}: lane必须0..3，flags必须0(Tap)')
        if not 0 <= sample <= (SONG_SAMPLES[song] if sample_limit is None else sample_limit) - 14401:
            raise ValueError(f'事件 {i}: 时间超出歌曲可判定区间（末尾留300ms）')
        if sample < previous or sample <= lane_last[lane]:
            raise ValueError(f'事件 {i}: 时间倒退或同lane重复时间；和弦使用不同lane')
        previous, lane_last[lane] = sample, sample


def compile_chart(notes: list[tuple[int, int, int]], song: int, sample_limit=None) -> bytes:
    validate(notes, song, sample_limit)
    counts = Counter(lane for _, lane, _ in notes)
    header = HEADER.pack(b'M6CT', 1, song, len(notes), len(notes) * EVENT.size,
                         *(counts[lane] for lane in range(4)))
    packet = header + b''.join(EVENT.pack(*note) for note in notes)
    return packet + struct.pack('<H', crc16(packet))


def decode_chart(data: bytes, sample_limit=None) -> tuple[list[tuple[int, int, int]], int]:
    if len(data) < HEADER.size + 2:
        raise ValueError('文件不足一个header')
    magic, version, song, count, length, *lanes = HEADER.unpack_from(data)
    if magic != b'M6CT' or version != 1 or count > CAPACITY or count < 1 or length != count * 6 or sum(lanes) != count:
        raise ValueError('非法header')
    if len(data) != HEADER.size + length + 2 or crc16(data[:-2]) != struct.unpack('<H', data[-2:])[0]:
        raise ValueError('文件长度或CRC错误')
    notes = list(EVENT.iter_unpack(data[HEADER.size:-2]))
    validate(notes, song, sample_limit)
    counts = Counter(lane for _, lane, _ in notes)
    if lanes != [counts[i] for i in range(4)]:
        raise ValueError('lane count不匹配')
    return notes, song


def statistics(notes: list[tuple[int, int, int]]) -> dict:
    onsets = sorted(set(sample for sample, _, _ in notes))
    lane_notes = [[s for s, lane, _ in notes if lane == i] for i in range(4)]
    intervals = [b - a for a, b in zip(onsets, onsets[1:])]
    lane_intervals = [b - a for events in lane_notes for a, b in zip(events, events[1:])]
    density = Counter(sample // RATE for sample, _, _ in notes)
    return {'notes': len(notes), 'lane_distribution': [len(s) for s in lane_notes],
            'first_ms': notes[0][0] / 48 if notes else None,
            'last_ms': notes[-1][0] / 48 if notes else None,
            'shortest_onset_gap_ms': min(intervals) / 48 if intervals else None,
            'shortest_same_lane_gap_ms': min(lane_intervals) / 48 if lane_intervals else None,
            'chords': sum(c > 1 for c in Counter(s for s, _, _ in notes).values()),
            'densest_one_second_bins': [{'second': s, 'notes': n} for s, n in density.most_common(5)],
            'high_density_bins_over_12_notes': [{'second': s, 'notes': n} for s, n in sorted(density.items()) if n > 12]}


def midi_draft(path: Path, song: int, offset_ms: float = 0,
               min_onset_ms: float = 60, min_lane_ms: float = 150,
               max_chord: int = 4, include_drums: bool = False, sample_limit=None) -> tuple[list, dict]:
    import mido
    if min_onset_ms < 0 or min_lane_ms <= 0 or not 1 <= max_chord <= 4:
        raise ValueError('间距须非负（同lane须>0），max-chord须1..4')
    mid = mido.MidiFile(path)
    if mid.type == 2 or mid.ticks_per_beat <= 0:
        raise ValueError('支持普通type0/1 PPQN MIDI；type2/SMPTE请先转换')
    groups = defaultdict(list)
    dropped = Counter()
    seconds = 0.0
    for msg in mid:  # Mido merges type0/1 tracks and applies the tempo map.
        seconds += msg.time
        if msg.type != 'note_on' or msg.velocity == 0:
            continue
        if msg.channel == 9 and not include_drums:
            dropped['percussion'] += 1
            continue
        ms = seconds * 1000 + offset_ms
        if ms < 0:
            dropped['before_zero'] += 1
            continue
        sample = ms_to_sample(str(ms))
        if sample > (SONG_SAMPLES[song] if sample_limit is None else sample_limit) - 14401:
            dropped['after_song_limit'] += 1
            continue
        groups[sample].append((msg.note, msg.velocity))
    notes, lane_last = [], [-10**20] * 4
    last_onset = -10**20
    onset_gap, lane_gap = ms_to_sample(str(min_onset_ms)), ms_to_sample(str(min_lane_ms))
    for sample, pitches in sorted(groups.items()):
        if sample - last_onset < onset_gap:
            dropped['dense_onset'] += len(pitches)
            continue
        # Highest velocity first; collisions can use another free lane. Every
        # retained chord has at most one Tap per lane and at most four Taps.
        used = set()
        accepted = 0
        for pitch, velocity in sorted(pitches, key=lambda p: (-p[1], p[0])):
            if len(notes) == CAPACITY:
                dropped['capacity'] += 1
                continue
            if accepted == max_chord:
                dropped['chord_limit'] += 1
                continue
            preferred = (pitch - 60) % 4
            choices = [(preferred + n) % 4 for n in range(4)]
            lane = next((l for l in choices if l not in used and sample - lane_last[l] >= lane_gap), None)
            if lane is None:
                dropped['same_lane_gap'] += 1
                continue
            notes.append((sample, lane, 0))
            lane_last[lane] = sample
            used.add(lane)
            accepted += 1
        if accepted:
            last_onset = sample
    notes.sort()
    validate(notes, song, sample_limit)
    return notes, {'draft_only': True, 'mapping': '(pitch-60)%4; chord collision uses next free lane',
                   'offset_ms': offset_ms, 'dropped': dict(dropped), **statistics(notes)}


def write_csv(path: Path, notes: list) -> None:
    with path.open('w', encoding='utf-8', newline='') as output:
        writer = csv.writer(output)
        # Lossless sample CSV; a user may replace the header with time_ms.
        writer.writerow(['sample_position', 'lane'])
        writer.writerows((s, lane) for s, lane, _ in notes)


def read_ack(port, expected: int, timeout: float = 4) -> dict:
    deadline = time.monotonic() + timeout
    data = bytearray()
    while time.monotonic() < deadline:
        data.extend(port.read(1))
        while len(data) >= 2 and data[:2] != b'M6':
            del data[0]
        if len(data) < 10:
            continue
        frame = bytes(data[:10])
        if crc16(frame[:8]) != struct.unpack_from('<H', frame, 8)[0]:
            raise ValueError('FPGA ACK CRC错误；请status核对')
        code, reason, count, song, generation = struct.unpack('<BBHBB', frame[2:8])
        if code == 0xe0:
            raise ValueError('FPGA拒绝：' + REASONS.get(reason, str(reason)))
        if code != expected or reason != 0:
            raise ValueError(f'意外ACK code={code:02x} reason={reason}')
        return {'code': f'{code:02x}', 'notes': count, 'song': song, 'generation': generation}
    raise TimeoutError('等待FPGA ACK超时。上传结果未确认，请重新运行status；只写入串口不等于commit成功')


def write_all(port, data: bytes) -> None:
    if port.write(data) != len(data):
        raise IOError('串口短写；停止发送，板端2秒超时丢弃staging')
    port.flush()


def upload(port, data: bytes, abort: bool = False) -> dict:
    notes, song = decode_chart(data)
    write_all(port, data[:HEADER.size])
    read_ack(port, 0x10)
    write_all(port, data[HEADER.size:])
    read_ack(port, 0x11)
    write_all(port, b'ABRT' if abort else b'CMIT')
    result = read_ack(port, 0x13 if abort else 0x12, timeout=15)
    if not abort and (result['notes'] != len(notes) or result['song'] != song):
        raise ValueError('提交metadata不匹配，结果未确认')
    # A second FPGA query verifies the committed metadata, not the PC packet.
    write_all(port, b'M6QS')
    queried = read_ack(port, 0x20)
    if any(result[k] != queried[k] for k in ('notes', 'song', 'generation')):
        raise ValueError('提交后query不匹配，结果未确认')
    return {'result': 'ABORTED' if abort else 'COMMITTED', **queried}


def main(argv=None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    sub = parser.add_subparsers(dest='command', required=True)
    for command in ('inspect', 'compile'):
        p = sub.add_parser(command)
        p.add_argument('input', type=Path)
        p.add_argument('--song', type=int, choices=(0, 1), required=True)
        if command == 'compile':
            p.add_argument('-o', '--output', type=Path, required=True)
    p = sub.add_parser('midi', help='生成可手工修改的初稿，不能保证与现有PCM对齐')
    p.add_argument('input', type=Path)
    p.add_argument('--song', type=int, choices=(0, 1), required=True)
    p.add_argument('-o', '--output', type=Path, required=True)
    p.add_argument('--offset-ms', type=float, default=0)
    p.add_argument('--min-onset-ms', type=float, default=60)
    p.add_argument('--min-lane-ms', type=float, default=150)
    p.add_argument('--max-chord', type=int, default=4)
    p.add_argument('--include-drums', action='store_true')
    p.add_argument('--duration-seconds', type=float, help='新曲包的实际音乐时长，最大120秒')
    for command in ('upload',):
        p = sub.add_parser(command, help='UART即时上传，断电恢复TF记录')
        p.add_argument('input', type=Path)
        p.add_argument('--port', required=True)
        p.add_argument('--abort', action='store_true', help='验证整包后发送ABRT，保留原CUSTOM')
    p = sub.add_parser('status')
    p.add_argument('--port', required=True)
    for command in ('tf-import', 'tf-delete', 'tf-status'):
        p = sub.add_parser(command, help='TF保留区保存/删除/查询CUSTOM')
        if command == 'tf-import':
            p.add_argument('input', type=Path)
        target = p.add_mutually_exclusive_group(required=True)
        target.add_argument('--image', type=Path)
        target.add_argument('--drive', help='当前项目TF卡盘符，例如G:；管理员终端')
        if command != 'tf-status':
            p.add_argument('--backup', type=Path, required=True)
    sub.add_parser('ports')
    p = sub.add_parser('song-build', help='48kHz单声道WAV/PCM + 可编辑CSV生成新曲目包')
    p.add_argument('--audio', type=Path, required=True)
    p.add_argument('--chart', type=Path)
    p.add_argument('--modes', nargs='+', choices=('play', 'listen'), default=['play', 'listen'])
    p.add_argument('--events', type=Path, help='optional visual event CSV')
    p.add_argument('--image', type=Path, action='append', default=[], help='background image in ID order, at most 5')
    p.add_argument('--song', type=int, choices=range(3, 21), required=True)
    p.add_argument('--title', default='')
    p.add_argument('-o', '--output', type=Path, required=True)
    for command in ('event-compile', 'event-inspect'):
        p = sub.add_parser(command, help='sample-timed optional visual events')
        p.add_argument('input', type=Path)
        p.add_argument('--samples', type=int, required=True)
        p.add_argument('--images', type=int, default=0)
        p.add_argument('--capabilities', type=int, choices=(1, 2, 3), default=3)
        if command == 'event-compile':
            p.add_argument('-o', '--output', type=Path, required=True)
    for command in ('song-import', 'song-delete', 'song-status', 'song-plan'):
        p = sub.add_parser(command, help='独立TF曲目库；原双曲和CUSTOM保留')
        if command in ('song-import', 'song-plan'):
            p.add_argument('--pack', type=Path, required=True)
            p.add_argument('--songs', type=int, nargs='+', choices=range(3, 21), required=True)
        if command == 'song-delete':
            p.add_argument('--songs', type=int, nargs='+', choices=range(3, 21), required=True)
        if command != 'song-plan':
            target = p.add_mutually_exclusive_group(required=True)
            target.add_argument('--image', type=Path)
            target.add_argument('--drive')
        if command in ('song-import', 'song-delete'):
            p.add_argument('--backup', type=Path, required=True, help='新建备份目录')
    args = parser.parse_args(argv)
    try:
        if args.command.startswith('event-'):
            import visual_events as visual
            if args.command == 'event-compile':
                payload = visual.compile_events(visual.read_csv(args.input, args.samples, args.images, args.capabilities), args.samples, args.images, args.capabilities)
                with args.output.open('xb') as output:
                    output.write(payload)
            else:
                payload = args.input.read_bytes()
            result = visual.inspect(payload, args.samples, args.images, args.capabilities)
        elif args.command.startswith('song-'):
            from song_library import execute, build
            result = build(args) if args.command == 'song-build' else execute(args)
        elif args.command in ('inspect', 'compile'):
            notes = read_csv(args.input)
            validate(notes, args.song)
            result = statistics(notes)
            if args.command == 'compile':
                packet = compile_chart(notes, args.song)
                args.output.write_bytes(packet)
                result.update(output=str(args.output), bytes=len(packet), crc16=f'{crc16(packet[:-2]):04x}')
        elif args.command == 'midi':
            limit = None
            if args.duration_seconds is not None:
                if not 0.3 < args.duration_seconds <= 120:
                    raise ValueError('duration-seconds 须大于0.3且不超过120')
                limit = ms_to_sample(str(args.duration_seconds * 1000))
            notes, result = midi_draft(args.input, args.song, args.offset_ms, args.min_onset_ms,
                                        args.min_lane_ms, args.max_chord, args.include_drums, limit)
            write_csv(args.output, notes)
            args.output.with_suffix('.stats.json').write_text(json.dumps(result, ensure_ascii=False, indent=2), encoding='utf-8')
        elif args.command.startswith('tf-'):
            from tf_chart import image_operation, drive_operation
            operation = {'tf-import': 'import', 'tf-delete': 'delete', 'tf-status': 'status'}[args.command]
            packet = args.input.read_bytes() if args.command == 'tf-import' else None
            if packet is not None:
                decode_chart(packet)
            handler = image_operation if args.image else drive_operation
            result = handler(args.image or args.drive, packet, operation, getattr(args, 'backup', None))
        else:
            import serial
            if args.command == 'ports':
                from serial.tools import list_ports
                result = [{'port': p.device, 'description': p.description, 'hwid': p.hwid} for p in list_ports.comports()]
            else:
                packet = args.input.read_bytes() if args.command == 'upload' else None
                if packet is not None:
                    decode_chart(packet)  # Validate before opening a hardware port.
                with serial.Serial(args.port, 115200, timeout=0.1, write_timeout=3, rtscts=False, dsrdtr=False) as port:
                    port.reset_input_buffer()
                    if packet is not None:
                        result = upload(port, packet, args.abort)
                    else:
                        write_all(port, b'M6QS')
                        result = read_ack(port, 0x20)
        print(json.dumps(result, ensure_ascii=False, indent=2))
        return 0
    except (ValueError, OSError, TimeoutError, ImportError, zipfile.BadZipFile, KeyError) as exc:
        print(f'ERROR: {exc}', file=sys.stderr)
        return 1


if __name__ == '__main__':
    raise SystemExit(main())
