import argparse
import json
from pathlib import Path
import struct
import tempfile
import unittest
from types import SimpleNamespace
import zipfile

from chart_cli import compile_chart, crc16
import song_library as library
import visual_events as visual


def item(capabilities=3, count=8):
    events = [(0, 1, capabilities, 0), (24000, 2, capabilities, 1),
              (48000, 2, capabilities, 0), (72000, 3, capabilities, 1),
              (96000, 3, capabilities, 2), (120000, 4, capabilities, 300),
              (144000, 1, capabilities, 1), (192000, 1, capabilities, 2)]
    samples = 240128
    return {'packet': compile_chart([(48000, 0, 0)], 1, samples) if capabilities & 1 else b'',
            'audio': bytes(samples*2), 'images': [bytes(visual.IMAGE_SECTORS*512)]*3,
            'events': visual.compile_events(events[:count], samples, 3, capabilities),
            'capabilities': capabilities}


def record(track=None, sequence=1):
    raw = bytearray(library.make_stage(track or item(), sequence)[:8192])
    raw[16] = 0xa5
    return raw


class VisualTests(unittest.TestCase):
    def test_roundtrip_all_ops_same_timestamp_and_optional_empty(self):
        for count in (0, 1, 8):
            track = item(count=count)
            result = library.parse(record(track))
            self.assertEqual(result['events'], count)
            self.assertEqual(result['capabilities'], 3)
        payload = visual.compile_events([(0, 2, 3, 1), (0, 3, 3, 2)], 100, 0)
        self.assertEqual(len(visual.decode_events(payload, 100, 0)), 2)

    def test_limits_and_bad_grammar(self):
        valid = [(i, 4, 3, 2000) for i in range(128)]
        self.assertEqual(len(visual.compile_events(valid, 1000, 0)), 1024)
        bad = [valid+[(128, 4, 3, 1)], [(2, 2, 3, 1), (1, 2, 3, 1)],
               [(1000, 2, 3, 1)], [(-1, 2, 3, 0)], [(0, 5, 3, 0)],
               [(0, 2, 0, 0)], [(0, 2, 4, 0)], [(0, 2, 3, 2)],
               [(0, 3, 3, 3)], [(0, 4, 3, 0)], [(0, 4, 3, 2001)], [(0, 1, 3, 0)]]
        for events in bad:
            with self.subTest(events=events[:2]), self.assertRaises(ValueError):
                visual.compile_events(events, 1000, 0)
        with self.assertRaises(ValueError):
            visual.decode_events(b'123', 100, 0)

    def test_crc_header_payload_and_reserved_rejected(self):
        for offset in (4, 14, 32, 37, 38, 40, 42, 62, 6656, 6660, 6719):
            bad = record(); bad[offset] ^= 1
            self.assertIsNone(library.parse(bad), offset)
        bad = record(); bad[42] = 1
        struct.pack_into('<H', bad, 62, crc16(bad[32:62]))
        self.assertIsNone(library.parse(bad))
        bad = record(); bad[16] = 0xff
        self.assertIsNone(library.parse(bad))

    def test_listen_only_no_chart_and_unavailable_mode(self):
        data = record(item(2)); result = library.parse(data)
        self.assertEqual((result['notes'], result['capabilities']), (0, 2))
        with self.assertRaises(ValueError):
            visual.compile_events([(0, 2, 1, 0)], 100, 0, 2)
        data[37] = 3; struct.pack_into('<H', data, 62, crc16(data[32:62]))
        self.assertIsNone(library.parse(data))

    def test_csv_exact_samples_and_reserved_args(self):
        with tempfile.TemporaryDirectory() as tmp:
            p = Path(tmp)/'events.csv'
            p.write_text('time_ms,type,arg0,mode\n12.5,WAVE,250,LISTEN\n')
            self.assertEqual(visual.read_csv(p, 1000, 0), [(600, 4, 2, 250)])
            for row in ('0.001,WAVE,250', 'NaN,WAVE,250', '0,UNKNOWN,0'):
                p.write_text('time_ms,type,arg0\n'+row+'\n')
                with self.assertRaises(ValueError): visual.read_csv(p, 1000, 0)
            p.write_text('time_ms,type,arg0,arg1\n0,WAVE,200,1\n')
            with self.assertRaises(ValueError): visual.read_csv(p, 1000, 0)

    def test_newer_bad_event_bank_falls_back_without_deleting_legacy(self):
        old = {'packet': compile_chart([(48000, 0, 0)], 1, 240128), 'audio': bytes(480256)}
        a = record(old, 1); b = record(item(), 2); b[6656] ^= 1
        result = library.inspect(a+b, 3)
        self.assertEqual(result['selected'], 0)
        self.assertEqual(result['audio_lba'], library.slot_lba(3)+16)
        self.assertEqual(library.inspect(a+record(item(), 2), 3)['selected'], 1)

    def test_song_build_prepare_and_complete_asset_hash(self):
        from PIL import Image
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            (root/'audio.pcm').write_bytes(bytes(48000*2*5))
            (root/'chart.csv').write_text('time_ms,lane\n1000,0\n2000,3\n')
            (root/'events.csv').write_text('time_ms,type,arg0\n0,BG_SET,0\n500,WAVE,300\n1000,BLACKOUT,1\n1500,BLACKOUT,0\n')
            Image.new('RGB', (960, 540), (10, 40, 80)).save(root/'source.png')
            args = SimpleNamespace(audio=root/'audio.pcm', chart=root/'chart.csv', modes=['play', 'listen'],
                                   events=root/'events.csv', image=[root/'source.png'], song=5,
                                   title='Event fixture', output=root/'song05.zip')
            result = library.build(args)
            self.assertEqual(result['event_count'], 4)
            prepared = library.prepare(args.output, [5])[0]
            stage = bytearray(library.make_stage(prepared, 1)); stage[16] = 0xa5
            result = library.parse(stage[:8192])
            self.assertEqual((result['notes'], result['events'], result['images']), (2, 4, 1))
            self.assertEqual(stage[8192:8192+len(prepared['audio'])], prepared['audio'])
            self.assertEqual(len(stage), 8192+len(prepared['audio'])+1801*512)
            with zipfile.ZipFile(args.output) as src, zipfile.ZipFile(root/'corrupt.zip', 'w') as dst:
                for name in src.namelist():
                    data = bytearray(src.read(name))
                    if name.endswith('BG00.bmp'): data[-1] ^= 1
                    dst.writestr(name, data)
            with self.assertRaisesRegex(ValueError, 'checksum'):
                library.prepare(root/'corrupt.zip', [5])

    def test_max_chart_and_max_event_payload_do_not_overlap(self):
        track = item()
        track['audio'] = bytes(5760000*2)
        track['packet'] = compile_chart([(1000+i*5000, i%4, 0) for i in range(1024)], 1, 5760000)
        track['events'] = visual.compile_events([(i*1000, 4, 3, 100) for i in range(128)], 5760000, 3)
        data = record(track)
        result = library.parse(data)
        self.assertEqual((result['notes'], result['events']), (1024, 128))
        self.assertEqual(data[256:256+len(track['packet'])], track['packet'])
        track['images'] *= 2
        with self.assertRaises(ValueError): library.make_stage(track, 1)


def vectors(destination):
    destination.mkdir(parents=True, exist_ok=True)
    for name, data in [('visual', record()), ('listen', record(item(2))),
                       ('play', record(item(1))), ('empty_event', record(item(count=0)))]:
        (destination/f'{name}.hex').write_text(''.join(f'{b:02x}\n' for b in data))
    payload = item()['events']
    (destination/'event_words.hex').write_text(''.join(f'{int.from_bytes(payload[i:i+8], "little"):016x}\n' for i in range(0,len(payload),8)))
    (destination/'events.json').write_text(json.dumps(visual.inspect(payload, 240128, 3), indent=2))


if __name__ == '__main__':
    ap = argparse.ArgumentParser(); ap.add_argument('--vectors', type=Path)
    args = ap.parse_args()
    if args.vectors: vectors(args.vectors)
    else: unittest.main(argv=['test_visual_events'])
