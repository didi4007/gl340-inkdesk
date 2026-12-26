import unittest
from unittest.mock import patch
from types import SimpleNamespace as NS
import send
def port(serial='02:11:22:aa:bb:cc', device='/dev/cu.usbmodemDemo'):
    return NS(vid=0x303a,pid=0x1001,serial_number=serial,device=device)
class Devices(unittest.TestCase):
    @patch('serial.tools.list_ports.comports',return_value=[port()])
    def test_non_owner(self,_):
        self.assertEqual(send.find_port(),port().device)
    def test_guard(self):
        for group in ([],[port(),port(device='/dev/cu.usbmodemB')],[port('')],[port(device='/dev/tty.other')]):
            with patch('serial.tools.list_ports.comports',return_value=group), self.assertRaises(RuntimeError):
                send.find_port()

import first_install as fi
from pathlib import Path
from unittest.mock import MagicMock
import esptool
class Install(unittest.TestCase):
    def test_image(self):
        binary=Path('receiver/receiver.bin').read_bytes()+b'\xff'
        self.assertEqual(len(binary),1340)
        self.assertEqual(Path('gl340_install.bin').read_bytes().count(binary),1)
    def test_results(self):
        self.assertEqual(fi.verdict([fi.FULL,fi.UNREADABLE,'GL340 END STOP']),'test-image')
        self.assertEqual(fi.verdict([fi.FULL,fi.VERIFIED,'GL340 END PASS']),'verified')
        for record in [['GL340 END PASS'],[fi.FULL,'GL340 END STOP'],[fi.UNREADABLE,'GL340 END STOP']]:
            with self.assertRaises(RuntimeError): fi.verdict(record)
    @patch('send.device',return_value=('p','abcd'))
    @patch('sys.stdin.isatty',return_value=True)
    @patch('send.connect')
    @patch('builtins.input',return_value='no')
    def test_cancel(self,_,connect,*args):
        self.assertEqual(fi.main(),0)
        connect.assert_not_called()
    @patch('esptool.detect_chip')
    @patch('send.device',return_value=('p','021122aabbcc'))
    @patch('subprocess.run',return_value=NS(returncode=1))
    def test_reject(self,_,detect,chip):
        obj=chip.return_value.__enter__.return_value
        obj.read_mac.return_value=bytes.fromhex('110000000000')
        for obj.CHIP_NAME in ['ESP32-S3','ESP32-C3']:
            with self.assertRaises(RuntimeError),send.connect(): self.fail()
        with self.assertRaises(RuntimeError),send.connect(('other','x')): self.fail()
    @patch('send.connect')
    @patch('send.encode',return_value=b'abc')
    @patch('esptool.load_ram')
    def test_send(self,load,encode,connect):
        usb=connect.return_value.__enter__.return_value._port
        usb.write.return_value=3
        usb.read.side_effect=[b'WIRE READY\n',b'WIRE BLOCK_FAIL\n',b'WIRE READY\n',b'WIRE DONE\n']
        with self.assertRaises(RuntimeError): send.send('test')
        send.send('test')
        self.assertEqual(load.call_count,2)
        self.assertEqual(load.call_args.args[1],Path('gl340_bridge.bin').read_bytes())
    @patch('send.connect')
    @patch('send.device',return_value=('p','021122aabbcc'))
    def test_swapped_during_countdown(self,_,connect):
        with self.assertRaises(RuntimeError):
            send.send('does-not-exist','stale')
        connect.assert_not_called()
