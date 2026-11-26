#!/usr/bin/env python3
"""Download Intel HEX/BIN to the EP4CE10 FPGA's 8051 program RAM."""
import argparse
from pathlib import Path
import struct
import sys
import time
import zlib

MAGIC = b"MY8051!\n"
MAX_SIZE = 16384
LED_DEMO = bytes.fromhex(
    "74 FE F5 90 7D 14 7E FA 7F FA DF FE DE FA DD F6 "
    "23 B4 EF EE 74 FE 80 EA"
)


def read_ihex(text):
    """Check all record checksums, addresses and EOF; pad holes with NOPs."""
    memory = {}
    base = 0
    eof = False
    for line_no, line in enumerate(text.splitlines(), 1):
        line = line.strip()
        if not line:
            continue
        if eof:
            raise ValueError(f"HEX line {line_no}: data after EOF")
        if not line.startswith(":"):
            raise ValueError(f"HEX line {line_no}: expected Intel HEX ':' record")
        try:
            record = bytes.fromhex(line[1:])
        except ValueError as exc:
            raise ValueError(f"HEX line {line_no}: invalid hex digits") from exc
        if len(record) < 5 or len(record) != record[0] + 5 or sum(record) & 255:
            raise ValueError(f"HEX line {line_no}: invalid length/checksum")
        size, high, low, kind = record[:4]
        addr = (high << 8) | low
        data = record[4:-1]
        if kind == 0:
            for offset, byte in enumerate(data):
                location = base + addr + offset
                if not 0 <= location < MAX_SIZE:
                    raise ValueError(f"HEX address 0x{location:X} exceeds 16 KiB code RAM")
                if location in memory and memory[location] != byte:
                    raise ValueError(f"HEX conflicting data at 0x{location:X}")
                memory[location] = byte
        elif kind == 1 and size == 0 and addr == 0:
            eof = True
        elif kind in (2, 4) and size == 2 and addr == 0:
            base = int.from_bytes(data, "big") << (4 if kind == 2 else 16)
        elif kind in (3, 5) and size == 4 and addr == 0:
            # This CPU always starts at zero; reject incompatible entry points.
            entry = ((int.from_bytes(data[:2], "big") << 4) +
                     int.from_bytes(data[2:], "big")) if kind == 3 else int.from_bytes(data, "big")
            if entry != 0:
                raise ValueError("8051 reset entry must be address 0")
        else:
            raise ValueError(f"HEX line {line_no}: unsupported/malformed record type {kind}")
    if not eof:
        raise ValueError("HEX file has no EOF record")
    if not memory or 0 not in memory:
        raise ValueError("HEX must contain code at reset address 0")
    return bytes(memory.get(addr, 0) for addr in range(max(memory) + 1))


def load_image(path):
    path = Path(path)
    if path.suffix.lower() in (".hex", ".ihx"):
        image = read_ihex(path.read_text(encoding="utf-8-sig"))
    else:
        image = path.read_bytes()
    validate_image(image)
    return image


def validate_image(image):
    if not 1 <= len(image) <= MAX_SIZE:
        raise ValueError(f"Image must be 1..{MAX_SIZE} bytes; got {len(image)}")


def wait_reply(port, expected, timeout=3.0):
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        value = port.read(1)
        if value == expected:
            return
        if value == b"E":
            raise RuntimeError("FPGA rejected the transfer (length, CRC or UART/timeout error); retry download")
    raise RuntimeError(
        f"No {expected!r} reply: check FPGA configuration, COM port, J2/J3 jumpers and Type-C data cable"
    )


def download(port, image):
    validate_image(image)
    port.reset_input_buffer()
    port.write(MAGIC + struct.pack("<H", len(image)))
    port.flush()
    wait_reply(port, b"R")
    # Keep writes bounded and the link active; the FPGA tolerates <=1 s gaps.
    for offset in range(0, len(image), 256):
        port.write(image[offset:offset + 256])
    port.write(struct.pack("<I", zlib.crc32(image)))
    port.flush()
    wait_reply(port, b"K")


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--port", help="COM port, e.g. COM6")
    parser.add_argument("--list", action="store_true", help="List available COM ports")
    source = parser.add_mutually_exclusive_group()
    source.add_argument("--file", type=Path, help="Keil/SDCC Intel HEX, IHX or raw BIN")
    source.add_argument("--demo", choices=["led", "seg"], help="Download LED or six-digit 012345 example")
    parser.add_argument("--check", action="store_true", help="Validate image without opening a COM port")
    args = parser.parse_args(argv)
    try:
        if args.file:
            image = load_image(args.file)
        elif args.demo == "led":
            image = LED_DEMO
        elif args.demo == "seg":
            # Use the C51 image verified on the physical board (whole P2 writes).
            image = load_image(Path(__file__).resolve().parents[2] /
                               "数码管/template.hex")
        elif not args.list:
            parser.error("Select --file, --demo led or --demo seg")
        else:
            image = None
        if image is not None:
            print(f"Image: {len(image)} bytes, CRC32={zlib.crc32(image):08X}")
        if args.check:
            if image is None:
                parser.error("--check requires an image")
            return 0
        try:
            import serial
            from serial.tools import list_ports
        except ImportError as exc:
            raise RuntimeError("Install dependency: python -m pip install pyserial") from exc
        if args.list:
            for device in list_ports.comports():
                print(f"{device.device}: {device.description}")
            return 0
        if not args.port:
            parser.error("Specify --port COMx (use --list to find it)")
        # Opening the port may toggle DTR/RTS. They are not wired to FPGA reset.
        with serial.Serial(args.port, 115200, timeout=0.1, write_timeout=5,
                           rtscts=False, dsrdtr=False, xonxoff=False) as port:
            download(port, image)
        print("Download verified by FPGA CRC32; 8051 starts at address 0.")
        return 0
    except (OSError, ValueError, RuntimeError) as exc:
        print(f"ERROR: {exc}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
