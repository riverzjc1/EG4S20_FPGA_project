"""Offline media and raw-helper preflight checks; every device lookup is mocked."""
import json
from pathlib import Path
import shutil
import struct
import subprocess
import tempfile
import unittest

from menu_media import BMP_BYTES, SLOT_BYTES, validate_bmp, validate_payload


def bmp():
    data = bytearray(BMP_BYTES)
    data[:2] = b'BM'
    struct.pack_into('<IIIIiiHHII', data, 2, BMP_BYTES, 0, 54, 40, 640, 480, 1, 24, 0, 921600)
    return bytes(data)


class MenuMediaTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.bitmap = bmp()
        cls.payload = (cls.bitmap + bytes(SLOT_BYTES-BMP_BYTES))*5

    def test_exact_layout(self):
        self.assertEqual(validate_bmp(self.bitmap), self.bitmap)
        validate_payload(self.payload)

    def test_reject_length(self):
        for size in (0, BMP_BYTES-1, BMP_BYTES+1):
            with self.subTest(size=size), self.assertRaises(ValueError):
                validate_bmp((self.bitmap+bytes(1))[:size])
        for data in (self.payload[:-1], self.payload+bytes(1), self.payload[:4*SLOT_BYTES]):
            with self.assertRaises(ValueError):
                validate_payload(data)

    def test_reject_bmp_headers(self):
        for offset, fmt, value in ((0, '<H', 0), (2, '<I', BMP_BYTES-1), (6, '<I', 1),
                                  (10, '<I', 55), (14, '<I', 108), (18, '<i', 641),
                                  (22, '<i', -480), (26, '<H', 2), (28, '<H', 32),
                                  (30, '<I', 1), (34, '<I', 0)):
            damaged = bytearray(self.bitmap)
            struct.pack_into(fmt, damaged, offset, value)
            with self.subTest(offset=offset), self.assertRaises(ValueError):
                validate_bmp(damaged)

    def test_reject_padding_and_each_page(self):
        for page in range(5):
            damaged = bytearray(self.payload)
            damaged[page*SLOT_BYTES+BMP_BYTES] = 1
            with self.subTest(page=page), self.assertRaises(ValueError):
                validate_payload(damaged)
            damaged[page*SLOT_BYTES+BMP_BYTES] = 0
            damaged[page*SLOT_BYTES+28] = 32
            with self.assertRaises(ValueError):
                validate_payload(damaged)


@unittest.skipUnless(shutil.which('powershell.exe'), 'Windows raw-helper preflight')
class PowerShellPreflightTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.bitmap = bmp()
        cls.payload = (cls.bitmap + bytes(SLOT_BYTES-BMP_BYTES))*5
        cls.temp = tempfile.TemporaryDirectory(prefix='m6menu_test_')
        cls.root = Path(cls.temp.name)
        cls.stage = cls.root/'menu.bin'
        cls.stage.write_bytes(cls.payload)
        cls.script = Path(__file__).with_name('tf_raw.ps1').resolve()

    @classmethod
    def tearDownClass(cls):
        cls.temp.cleanup()

    def invoke(self, *args):
        def quote(s):
            return "'"+str(s).replace("'", "''")+"'"
        tokens = [str(a) if str(a).startswith('-') else quote(a) for a in args]
        command = ("& { $ErrorActionPreference='Stop'; function global:Get-Partition { throw 'DEVICE_DISCOVERY_FORBIDDEN_IN_TEST' }; "
                   "function global:Get-Disk { throw 'DEVICE_DISCOVERY_FORBIDDEN_IN_TEST' }; & "+
                   quote(self.script)+' '+ ' '.join(tokens)+' }')
        return subprocess.run(['powershell.exe', '-NoProfile', '-NonInteractive', '-ExecutionPolicy',
                               'Bypass', '-Command', command], capture_output=True, text=True, timeout=25)

    def reject_before_device(self, *args):
        result = self.invoke(*args)
        self.assertNotEqual(result.returncode, 0)
        self.assertNotIn('DEVICE_DISCOVERY_FORBIDDEN_IN_TEST', result.stdout+result.stderr)

    def test_offline_valid(self):
        output = self.root/'valid.json'
        result = self.invoke('-MenuMedia', '-ValidateOnly', '-StageFile', self.stage, '-ResultFile', output)
        self.assertEqual(result.returncode, 0, result.stdout+result.stderr)
        data = json.loads(output.read_text(encoding='utf-8-sig'))
        self.assertEqual(data['Result'], 'MENU_MEDIA_VALIDATED_OFFLINE')
        self.assertEqual((data['LBA'], data['Bytes'], data['StrideSectors']), (1572864, 5242880, 2048))
        self.assertEqual([p['LBA'] for p in data['Pages']], [1572864+2048*n for n in range(5)])

    def test_parameter_sets_reject_mixed_modes(self):
        common = ('-MenuMedia', '-StageFile', self.stage, '-ResultFile', self.root/'unused.json')
        for conflict in (('-SongSlot', 20), ('-Bank', 0), ('-ValidateOnly', '-Drive', 'G'),
                         ('-ValidateOnly', '-BeforeHash', 'a'*64), ('-ValidateOnly', '-BackupFile', self.root/'x.bin')):
            with self.subTest(conflict=conflict):
                self.reject_before_device(*common, *conflict)

    def test_menu_write_preconditions(self):
        common = ('-MenuMedia', '-Drive', 'G', '-RegionFile', self.root/'region.bin',
                  '-StageFile', self.stage, '-ResultFile', self.root/'unused.json')
        self.reject_before_device(*common)
        self.reject_before_device(*common, '-BeforeHash', 'not-sha', '-BackupFile', self.root/'new.bin')
        self.reject_before_device(*common, '-BeforeHash', 'a'*64, '-BackupFile', self.stage)
        self.reject_before_device('-MenuMedia', '-Drive', 'G', '-RegionFile', self.root/'new.bin',
                                  '-StageFile', self.stage, '-ResultFile', self.root/'unused.json',
                                  '-BeforeHash', 'a'*64, '-BackupFile', self.root/'new.bin')
        self.reject_before_device('-MenuMedia', '-ValidateOnly', '-StageFile', self.stage,
                                  '-ResultFile', self.stage)
        self.assertEqual(self.stage.stat().st_size, len(self.payload))

    def test_raw_rejects_bad_media_before_discovery(self):
        for name, value in (('short.bin', self.payload[:-1]), ('padding.bin', self.payload[:-1]+b'\x01')):
            path = self.root/name;path.write_bytes(value)
            self.reject_before_device('-MenuMedia', '-Drive', 'G', '-RegionFile', self.root/'region.bin',
                                      '-StageFile', path, '-ResultFile', self.root/'unused.json',
                                      '-BeforeHash', 'a'*64, '-BackupFile', self.root/'new.bin')
        for page in range(5):
            damaged = bytearray(self.payload);damaged[page*SLOT_BYTES+28] = 32
            path = self.root/f'bad-page-{page}.bin';path.write_bytes(damaged)
            self.reject_before_device('-MenuMedia', '-ValidateOnly', '-StageFile', path,
                                      '-ResultFile', self.root/'unused.json')

    def test_legacy_binding_still_reaches_mock(self):
        for slot in (0, 20):
            result = self.invoke('-Drive', 'G', '-RegionFile', self.root/'region.bin',
                                 '-ResultFile', self.root/'unused.json', '-SongSlot', slot,
                                 '-StageFile', self.stage, '-Bank', 1, '-BeforeHash', 'a'*64,
                                 '-BackupFile', self.root/'backup.bin')
            self.assertNotEqual(result.returncode, 0)
            self.assertIn('DEVICE_DISCOVERY_FORBIDDEN_IN_TEST', result.stdout+result.stderr)


if __name__ == '__main__':
    unittest.main()
