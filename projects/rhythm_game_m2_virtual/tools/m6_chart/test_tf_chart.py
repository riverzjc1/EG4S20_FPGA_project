import hashlib
import struct
import tempfile
import unittest
from pathlib import Path
import chart_cli as c
import tf_chart as t


class TFTests(unittest.TestCase):
    def setUp(self):
        self.packet = c.compile_chart([(96000, 0, 0)], 0)

    def test_record_validation_and_wrap(self):
        a=t.make_record(self.packet, 0xffffffff)
        b=t.make_record(self.packet, 0)
        self.assertEqual(t.inspect_region(a+b)['selected'], 1)
        self.assertIsNone(t.parse_record(t.make_record(self.packet, 1, False)))
        for offset in (0, 4, 5, 6, 7, 12, 13, 14, 16, 256, 281):
            bad=bytearray(a);bad[offset]^=1
            self.assertIsNone(t.parse_record(bad), offset)
        self.assertTrue(t.parse_record(t.make_record(None, 2))['deleted'])

    def test_atomic_interruption_every_sector(self):
        old=t.make_record(self.packet, 10)
        packet=c.compile_chart([(48000+i*4080,i%4,0) for i in range(1024)],1)
        stage=t.make_record(packet,11,False)
        for sectors in range(17):
            torn=stage[:sectors*512]+b'\xff'*(8192-sectors*512)
            self.assertEqual(t.inspect_region(old+torn)['custom']['notes'],1)
        self.assertEqual(t.inspect_region(old+t.make_record(packet,11))['custom']['notes'],1024)
        # A corrupt committed newer record also falls back to the old chart.
        bad=bytearray(t.make_record(packet,11));bad[600]^=1
        self.assertEqual(t.inspect_region(old+bad)['custom']['notes'],1)

    def test_image_import_delete_protected_media_and_backup(self):
        with tempfile.TemporaryDirectory() as temp:
            root=Path(temp);image=root/'tf.img'
            with image.open('wb') as f:
                f.write(b'PCM_SENTINEL');f.seek(t.OFFSET);f.write(b'\xff'*t.REGION_SIZE)
            protected=hashlib.sha256(image.read_bytes()[:t.OFFSET]).digest()
            result=t.image_operation(image,self.packet,'import',root/'before1.bin')
            self.assertEqual(result['custom']['notes'],1)
            self.assertEqual((root/'before1.bin').read_bytes(),b'\xff'*t.REGION_SIZE)
            second=c.compile_chart([(48000+i*18000,i%4,0) for i in range(226)],1)
            self.assertEqual(t.image_operation(image,second,'import',root/'before2.bin')['custom']['notes'],226)
            with self.assertRaises(FileExistsError):
                t.image_operation(image,None,'delete',root/'before2.bin')
            self.assertEqual(t.image_operation(image,operation='status')['custom']['notes'],226)
            result=t.image_operation(image,None,'delete',root/'before3.bin')
            self.assertTrue(result['custom']['deleted'])
            self.assertEqual(t.image_operation(image,operation='status')['custom']['notes'],0)
            self.assertEqual(hashlib.sha256(image.read_bytes()[:t.OFFSET]).digest(),protected)


def vectors(root):
    root=Path(root)
    for name in ('min','a','b','n226','max','single','s4','lane','crc','reverse','over','empty'):
        packet=(root/(name+'.m6')).read_bytes()
        # Malformed FPGA vectors intentionally bypass PC grammar validation.
        if name in ('lane','crc','reverse','over','empty'):
            header=t.META.pack(b'M6TF',1,0,len(packet),2,0)
            record=bytearray(b'\xff'*8192);record[:16]=header+struct.pack('<H',c.crc16(header));record[16]=0xa5
            record[256:256+len(packet)]=packet
        else:
            record=t.make_record(packet,2)
        (root/('tf_'+name+'.hex')).write_text(''.join(f'{b:02x}\n' for b in record),encoding='ascii')
    for name,record in [('delete',t.make_record(None,3)),('staging',t.make_record((root/'b.m6').read_bytes(),3,False))]:
        (root/('tf_'+name+'.hex')).write_text(''.join(f'{b:02x}\n' for b in record),encoding='ascii')


if __name__=='__main__':
    import sys
    if len(sys.argv)==3 and sys.argv[1]=='--vectors':vectors(sys.argv[2])
    else:unittest.main()
