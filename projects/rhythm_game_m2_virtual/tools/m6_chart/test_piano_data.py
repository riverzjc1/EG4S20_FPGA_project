import struct
import unittest
from chart_cli import crc16
from piano_data import GROUP, decode, parse_descriptor
from song_library import make_stage, parse
from tf_chart import newest


class PianoDataTests(unittest.TestCase):
    def item(self):
        return {'packet': b'', 'audio': bytes(192000), 'practice': bytes(192000),
                'piano': GROUP.pack(48000,24000,(1<<12)|(1<<16),84,144,0),
                'images': [bytes(1801*512)], 'capabilities': 4}

    def record(self, sequence=1):
        stage=bytearray(make_stage(self.item(),sequence));stage[16]=0xa5
        return stage[:8192]

    def test_roundtrip_and_newer_bad_fallback(self):
        old=self.record();new=self.record(2);new[256]^=1
        self.assertEqual(parse(old)['piano_notes'],2)
        self.assertIsNone(parse(new))
        self.assertEqual(newest([parse(old),parse(new)]),0)
        new=self.record(2);new[16]=0xff
        self.assertIsNone(parse(new))

    def test_reject_pitch_overlap_and_audio_length(self):
        with self.assertRaises(ValueError):decode(GROUP.pack(1,24000,1<<25,84,144,0),96000)
        group=GROUP.pack(48000,24000,1,84,144,0)
        with self.assertRaises(ValueError):decode(group+group,192000)
        item=self.item();item['practice']=b'bad'
        with self.assertRaises(ValueError):make_stage(item,1)

    def test_descriptor_crc_reserved_and_bank_bound(self):
        for offset in (32,42,44,46,47):
            record=self.record();record[offset]^=1
            self.assertIsNone(parse(record))
        record=self.record();record[47]=1;struct.pack_into('<H',record,62,crc16(record[32:62]))
        self.assertIsNone(parse(record))

    def test_ninety_second_paged_bank_and_single_audio_offset(self):
        samples=4336128
        audio=bytes(samples*2)
        data=b''.join(GROUP.pack(96000+n*32000,15360,1<<12,84+(n%8)*68,120,(n%32)//8)
                      for n in range(128))
        item={'packet':b'', 'audio':audio, 'practice':audio, 'piano':data,
              'images':[b'\x5a'*(7201*512)], 'capabilities':4, 'piano_paged':True}
        stage=bytearray(make_stage(item,4));stage[16]=0xa5
        record=parse(stage[:8192])
        self.assertEqual(record['piano_groups'],128)
        self.assertTrue(record['piano_paged'])
        self.assertFalse(record['has_guide'])
        self.assertEqual(len(stage),8192+len(audio)+7201*512)
        self.assertEqual(stage[8192+len(audio)],0x5a)
        self.assertLess(len(stage),16*1024*1024)
        item['piano_paged']=False;item['images']=[bytes(1801*512)]
        with self.assertRaises(ValueError):make_stage(item,4)

    def test_paged_layout_flags_must_match(self):
        for tracks,flags in ((2,0),(3,1),(2,2)):
            record=self.record();record[46]=tracks;record[47]=flags
            struct.pack_into('<H',record,62,crc16(record[32:62]))
            self.assertIsNone(parse(record))

if __name__=='__main__':unittest.main()
