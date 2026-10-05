import struct
import tempfile
import unittest
import wave
from types import SimpleNamespace
from pathlib import Path
import song_library as library
from chart_cli import compile_chart


class LibraryTest(unittest.TestCase):
    def test_build_editable_wav_and_twenty_slot_bounds(self):
        with tempfile.TemporaryDirectory() as root:
            root = Path(root)
            audio = root/'music.wav'; chart = root/'chart.csv'; output = root/'song20.zip'
            with wave.open(str(audio), 'wb') as wav:
                wav.setparams((1, 2, 48000, 0, 'NONE', 'not compressed'))
                wav.writeframes(bytes(96001*2))
            chart.write_text('time_ms,lane\n500,0\n1000,3\n', encoding='utf-8')
            args = SimpleNamespace(audio=audio, chart=chart, output=output, song=20, title='Editable test')
            self.assertEqual(library.build(args)['notes'], 2)
            item = library.prepare(output, [20])[0]
            self.assertEqual(item['source_samples'], 96001)
            self.assertEqual(item['samples'], 96256)
            self.assertEqual(item['stats']['lane_distribution'], [1, 0, 0, 1])
            self.assertRaises(ValueError, library.prepare, output, [20, 20])
            self.assertRaises(ValueError, library.prepare, output, [3])
            bounds = [library.slot_lba(s) for s in range(3, 21)]
            self.assertEqual(bounds[0], 262144)
            self.assertEqual(bounds[-1]+2*library.BANK_SECTORS, 1441792)
            self.assertEqual(len(set(bounds)), 18)
            broken = root/'music.mp3'; broken.write_bytes(bytes(48000))
            args.audio=broken
            self.assertRaises(ValueError, library.build, args)
            args.audio=audio
            audio.write_bytes(b'invalid')
            self.assertRaises(ValueError, library.build, args)

    def test_partial_music_transaction_keeps_committed_old_bank(self):
        item = {'packet': compile_chart([(24000, 0, 0)], 1), 'audio': bytes(96000)}
        old = bytearray(library.make_stage(item, 1)); old[16] = 0xa5
        newer = library.make_stage(item, 2)
        inactive = bytearray(b'\xff'*len(newer))
        # Header, chart and every PCM sector remain invisible until marker commit.
        for position in range(0, len(newer), 512):
            inactive[position:position+512] = newer[position:position+512]
            result = library.inspect(old[:8192]+inactive[:8192], 3)
            self.assertEqual(result['selected'], 0)
            self.assertEqual(result['track']['sequence'], 1)
        inactive[16] = 0xa5
        self.assertEqual(library.inspect(old[:8192]+inactive[:8192], 3)['selected'], 1)

    def test_independent_slots_commit_delete_and_protected_prefix(self):
        with tempfile.TemporaryDirectory() as root:
            root = Path(root); image = root/'card.img'
            with image.open('wb') as f:
                f.truncate((library.slot_lba(4)+2*library.BANK_SECTORS)*512)
                f.seek(67108864); f.write(b'ORIGINAL CUSTOM')
            for song, samples in [(3, 4320000), (4, 4800000)]:
                item = {'packet': compile_chart([(24000, 0, 0), (samples-20000, 3, 0)], 1, samples),
                        'audio': bytes(1024)}
                # Metadata must agree with packet length before any disk write.
                item['audio'] = bytes(samples*2)
                result = library.image_operation(image, song, item, root/f'{song}-backup.bin')
                self.assertEqual(result['track']['notes'], 2)
                self.assertEqual(result['track']['samples'], samples)
            library.image_operation(image, 3, None, root/'delete.bin')
            self.assertTrue(library.image_operation(image, 3, status=True)['track']['deleted'])
            self.assertFalse(library.image_operation(image, 4, status=True)['track']['deleted'])
            with image.open('rb') as f:
                f.seek(67108864); self.assertEqual(f.read(15), b'ORIGINAL CUSTOM')

    def test_bad_crc_staging_count_and_duration_rejected(self):
        samples = 4800000
        item = {'packet': compile_chart([(samples-20000, 0, 0)], 1, samples), 'audio': bytes(samples*2)}
        stage = bytearray(library.make_stage(item, 1)[:8192])
        self.assertIsNone(library.parse(stage))
        stage[16] = 0xa5
        self.assertEqual(library.parse(stage)['samples'], samples)
        stage[256+20] ^= 1
        self.assertIsNone(library.parse(stage))
        self.assertRaises(ValueError, library.slot_lba, 2)
        self.assertRaises(ValueError, library.slot_lba, 21)


def vectors(root, pack):
    from tf_chart import make_record
    root = Path(root)
    items = library.prepare(pack, [3, 4])
    for item in items:
        root.joinpath(f"library{item['song']}_audio.pcm").write_bytes(item['audio'][:32768])
        packet = item['packet']
        root.joinpath(f"lib{item['song']}.hex").write_text('\n'.join(f'{b:02x}' for b in packet)+'\n')
        record = bytearray(library.make_stage(item, 1)[:8192]); record[16] = 0xa5
        root.joinpath(f"record{item['song']}.hex").write_text('\n'.join(f'{b:02x}' for b in record)+'\n')
    record = make_record(compile_chart([(96000, 0, 0), (192000, 1, 0), (288000, 2, 0), (384000, 3, 0)], 0), 6)
    root.joinpath('record_custom.hex').write_text('\n'.join(f'{b:02x}' for b in record)+'\n')
    deleted = bytearray(library.make_stage(None, 2)); deleted[16] = 0xa5
    root.joinpath('record_deleted.hex').write_text('\n'.join(f'{b:02x}' for b in deleted)+'\n')
    # Exercise the package-specific 120 s duration and full 11-bit counters.
    stress = {'packet': compile_chart([(96000+i*5520, i % 4, 0) for i in range(1024)], 1, 5760000),
              'audio': bytes(5760000*2)}
    record = bytearray(library.make_stage(stress, 3)[:8192]); record[16] = 0xa5
    root.joinpath('record_library_stress.hex').write_text('\n'.join(f'{b:02x}' for b in record)+'\n')


if __name__ == '__main__':
    import sys
    if len(sys.argv) == 4 and sys.argv[1] == '--vectors':
        vectors(sys.argv[2], sys.argv[3])
    else:
        unittest.main()
