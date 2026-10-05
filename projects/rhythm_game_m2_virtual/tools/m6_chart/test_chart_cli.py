import io
import struct
import tempfile
import unittest
from collections import Counter
from pathlib import Path

import mido
import chart_cli as c


def ack(code, count=4, song=0, generation=1, reason=0):
    data = b'M6' + struct.pack('<BBHBB', code, reason, count, song, generation)
    return data + struct.pack('<H', c.crc16(data))


class FakeBoardPort:
    """PC transport phases checked here; FPGA behavior is checked by RTL TBs."""
    def __init__(self, packet, abort=False):
        self.packet, self.abort, self.phase = packet, abort, 0
        self.pending = bytearray()

    def write(self, data):
        expected = [self.packet[:18], self.packet[18:], b'ABRT' if self.abort else b'CMIT', b'M6QS']
        if data != expected[self.phase]:
            raise AssertionError('transport phase mismatch')
        code = [0x10, 0x11, 0x13 if self.abort else 0x12, 0x20][self.phase]
        count = 0 if self.phase < 2 or self.abort else 4
        gen = 0 if self.phase < 2 or self.abort else 1
        self.pending.extend(ack(code, count=count, generation=gen))
        self.phase += 1
        return len(data)

    def flush(self):
        pass

    def read(self, n):
        data = bytes(self.pending[:n])
        del self.pending[:n]
        return data


class ChartTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.root = Path(self.tmp.name)
        self.notes = [(96000 + i * 96000, i, 0) for i in range(4)]

    def tearDown(self):
        self.tmp.cleanup()

    def test_round_trip_min_normal_226_max_single_lane(self):
        for notes in [[(0, 0, 0)], self.notes,
                      [(48000 + i * 18000, i % 4, 0) for i in range(226)],
                      [(48000 + i * 4080, 0, 0) for i in range(1024)]]:
            with self.subTest(count=len(notes)):
                packet = c.compile_chart(notes, 1)
                self.assertEqual(c.decode_chart(packet), (notes, 1))
        self.assertEqual(c.crc16(b'123456789'), 0x29b1)

    def test_csv_text_decimal_lossless_and_comments(self):
        for content in ['# hello\ntime_ms,lane\n0,0\n1000.125,3\n', 'time_ms lane\n0 0\n1000.125 3\n', 'sample_index,lane\n0,0\n48006,3\n', '0 0\n1000.125 3\n']:
            p = self.root / 'edit.txt'
            p.write_text(content, encoding='utf-8')
            self.assertEqual(c.read_csv(p), [(0, 0, 0), (48006, 3, 0)])
        p = self.root / 'edit.csv'
        c.write_csv(p, [(1, 0, 0), (48001, 3, 0)])
        self.assertEqual(c.read_csv(p), [(1, 0, 0), (48001, 3, 0)])
        for value in ('NaN', 'Infinity', '-1'):
            with self.assertRaises(ValueError):
                c.ms_to_sample(value)

    def test_rejections_and_chords(self):
        invalid = [[], [(i, 0, 0) for i in range(1025)], [(1, 0, 0), (0, 1, 0)],
                   [(1, 4, 0)], [(1, 0, 1)], [(-1, 0, 0)], [(4320000, 0, 0)],
                   [(1, 0, 0), (1, 0, 0)]]
        for notes in invalid:
            with self.assertRaises(ValueError):
                c.compile_chart(notes, 1)
        c.validate([(0, 0, 0), (0, 1, 0), (0, 2, 0), (0, 3, 0)], 1)
        packet = c.compile_chart(self.notes, 0)
        for broken in (packet[:-1], packet + b'X', packet[:-2] + b'\0\0'):
            with self.assertRaises(ValueError):
                c.decode_chart(broken)

    def test_midi_tempo_chords_dense_lane_and_song_limit(self):
        mid = mido.MidiFile(ticks_per_beat=480)
        track = mido.MidiTrack()
        mid.tracks.append(track)
        track.append(mido.MetaMessage('set_tempo', tempo=500000))
        for note in (60, 64, 68, 72, 76):
            track.append(mido.Message('note_on', note=note, velocity=80, time=0))
        track.append(mido.Message('note_on', note=61, velocity=0, time=10))
        track.append(mido.Message('note_on', note=62, velocity=80, time=10))
        track.append(mido.Message('note_on', note=63, velocity=80, channel=9, time=0))
        track.append(mido.MetaMessage('set_tempo', tempo=1000000, time=460))
        track.append(mido.Message('note_on', note=60, velocity=80, time=480))
        track.append(mido.Message('note_on', note=60, velocity=80, time=480*100))
        path = self.root / 'tempo.mid'
        mid.save(path)
        notes, stats = c.midi_draft(path, 0)
        self.assertEqual(len(notes), 5)
        self.assertEqual(set(l for s, l, _ in notes if s == 0), set(range(4)))
        self.assertEqual(notes[-1][0], 72000)  # 0.5 sec + tempo change to 1 sec/beat.
        self.assertEqual(stats['dropped'], {'percussion': 1, 'after_song_limit': 1, 'chord_limit': 1, 'dense_onset': 1})
        _, stats = c.midi_draft(path, 0, min_onset_ms=0)
        self.assertEqual(stats['dropped']['same_lane_gap'], 1)
        extended, stats = c.midi_draft(path, 1, sample_limit=5760000)
        self.assertEqual(extended[-1][0], 4872000)
        self.assertNotIn('after_song_limit', stats['dropped'])

    def test_midi_capacity_and_negative_offset(self):
        mid = mido.MidiFile(ticks_per_beat=480)
        track = mido.MidiTrack()
        mid.tracks.append(track)
        for i in range(1100):
            track.append(mido.Message('note_on', note=60 + i % 4, velocity=90, time=60 if i else 0))
        path = self.root / 'dense.mid'
        mid.save(path)
        notes, stats = c.midi_draft(path, 1)
        self.assertEqual(len(notes), 1024)
        self.assertEqual(stats['dropped']['capacity'], 76)
        _, stats = c.midi_draft(path, 1, offset_ms=-1000)
        self.assertGreater(stats['dropped']['before_zero'], 0)

    def test_pc_upload_waits_for_each_ack_and_queries_commit(self):
        packet = c.compile_chart(self.notes, 0)
        port = FakeBoardPort(packet)
        self.assertEqual(c.upload(port, packet)['result'], 'COMMITTED')
        self.assertEqual(port.phase, 4)
        port = FakeBoardPort(packet, True)
        self.assertEqual(c.upload(port, packet, True)['result'], 'ABORTED')
        port.pending = bytearray(ack(0xe0, reason=4))
        with self.assertRaisesRegex(ValueError, 'CRC'):
            c.read_ack(port, 0x11)
        broken = bytearray(ack(0x12))
        broken[-1] ^= 1
        port.pending = broken
        with self.assertRaisesRegex(ValueError, 'ACK CRC'):
            c.read_ack(port, 0x12)


def vectors(root: Path):
    """Shared binary fixtures: PC compiler -> actual FPGA receive path."""
    root.mkdir(parents=True, exist_ok=True)
    cases = {
        'min': ([(0, 0, 0)], 0),
        'a': ([(96000 + i * 96000, i, 0) for i in range(4)], 0),
        'b': ([(48000 + (i // 2) * 48000, (0, 3, 1, 2)[i % 4], 0) for i in range(16)], 0),
        'n226': ([(48000 + i * 18000, i % 4, 0) for i in range(226)], 1),
        'max': ([(48000 + i * 4080, i % 4, 0) for i in range(1024)], 1),
        'single': ([(48000 + i * 4080, 0, 0) for i in range(1024)], 1),
        's4': ([(640 + i * 1600, i, 0) for i in range(4)], 1),
    }
    packets = {name: c.compile_chart(notes, song) for name, (notes, song) in cases.items()}
    packets['empty'] = c.HEADER.pack(b'M6CT', 1, 0, 0, 0, 0, 0, 0, 0)
    packets['over'] = c.HEADER.pack(b'M6CT', 1, 1, 1025, 6150, 1025, 0, 0, 0)
    for name, offset, value in [('version', 4, 2), ('song', 5, 2), ('length', 8, 25),
                                ('lane', 22, 4), ('flags', 23, 1), ('crc', -1, 0)]:
        p = bytearray(packets['a'])
        p[offset] = value if name != 'crc' else p[offset] ^ 1
        if name != 'crc':
            p[-2:] = struct.pack('<H', c.crc16(p[:-2]))
        packets[name] = bytes(p)
    for name, notes in {'reverse': [(96000, 0, 0), (48000, 1, 0)],
                        'repeat': [(96000, 0, 0), (96000, 0, 0)],
                        'end': [(1920000, 0, 0)], 'high': [(0x1000000, 0, 0)]}.items():
        counts = Counter(l for s, l, f in notes)
        data = c.HEADER.pack(b'M6CT', 1, 0, len(notes), 6 * len(notes), *(counts[i] for i in range(4))) + b''.join(c.EVENT.pack(*n) for n in notes)
        packets[name] = data + struct.pack('<H', c.crc16(data))
    manifest = {}
    for name, data in packets.items():
        (root / f'{name}.hex').write_text(''.join(f'{b:02x}\n' for b in data), encoding='ascii')
        (root / f'{name}.m6').write_bytes(data)
        manifest[name] = len(data)
    (root / 'vectors.json').write_text(__import__('json').dumps(manifest, indent=2), encoding='utf-8')


if __name__ == '__main__':
    import sys
    if len(sys.argv) == 3 and sys.argv[1] == '--vectors':
        vectors(Path(sys.argv[2]))
    else:
        unittest.main()
