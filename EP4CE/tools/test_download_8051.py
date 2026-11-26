import struct
import tempfile
from pathlib import Path
import unittest
import zlib

from download_8051 import LED_DEMO, MAGIC, download, load_image, read_ihex


def record(address, kind, data=b""):
    body = bytes([len(data), address >> 8, address & 255, kind]) + data
    return ":" + (body + bytes([-sum(body) & 255])).hex().upper()


class DownloadTests(unittest.TestCase):
    def test_hex_holes_and_bom_file(self):
        source = "\n".join([record(0, 0, b"\x02\x00\x10"), record(16, 0, b"\x80\xfe"), record(0, 1)])
        self.assertEqual(read_ihex(source), b"\x02\x00\x10" + bytes(13) + b"\x80\xfe")
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / "test.hex"
            path.write_text(source, encoding="utf-8-sig")
            self.assertEqual(load_image(path), read_ihex(source))

    def test_hex_rejections(self):
        good = record(0, 0, b"\x80\xfe")
        for source in (good, good[:-2]+"00\n"+record(0, 1),
                       record(0x4000, 0, b"x")+"\n"+record(0, 1),
                       record(0, 4, b"\x00\x01")+"\n"+good+"\n"+record(0, 1),
                       good+"\n"+record(0, 0, b"\x00")+"\n"+record(0, 1),
                       good+"\n"+record(0, 1)+"\n"+good,
                       record(8, 0, b"x")+"\n"+record(0, 1),
                       good+"\n"+record(0, 5, b"\x00\x00\x01\x00")+"\n"+record(0, 1)):
            with self.subTest(source=source), self.assertRaises(ValueError):
                read_ihex(source)

    def test_pc_handshake_and_crc(self):
        class Port:
            def __init__(self):
                self.writes = []
                self.replies = iter([b"R", b"K"])
            def reset_input_buffer(self):
                pass
            def write(self, data):
                self.writes.append(bytes(data))
                return len(data)
            def flush(self):
                pass
            def read(self, count):
                return next(self.replies)
        port = Port()
        download(port, LED_DEMO)
        self.assertEqual(port.writes[0], MAGIC+struct.pack("<H", len(LED_DEMO)))
        self.assertEqual(b"".join(port.writes[1:-1]), LED_DEMO)
        self.assertEqual(port.writes[-1], struct.pack("<I", zlib.crc32(LED_DEMO)))
        port = Port()
        port.replies = iter([b"E"])
        with self.assertRaises(RuntimeError):
            download(port, LED_DEMO)
        self.assertEqual(len(port.writes), 1)


if __name__ == "__main__":
    unittest.main()
