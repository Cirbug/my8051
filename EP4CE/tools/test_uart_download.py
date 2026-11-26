"""Run self-checking Icarus simulations using the project's actual source list."""
from pathlib import Path
import re
import argparse
import shutil
import struct
import subprocess
import sys
import zlib

from download_8051 import LED_DEMO, load_image


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--seg-only", action="store_true", help="Only run the 8051/74HC595 integration test")
    parser.add_argument("--seg-file", type=Path, help="Test another 012345 display HEX/BIN, e.g. a compiled C51 program")
    parser.add_argument("--seg-static-one", action="store_true", help="Expect a static DIG1=1 diagnostic instead of scanning")
    args = parser.parse_args()
    root = Path(__file__).resolve().parents[2]
    project = root / "EP4CE/source/quartus_prj"
    work = root / "build/uart_download_sim"
    work.mkdir(parents=True, exist_ok=True)
    sources = [str((project / name).resolve()) for name in re.findall(
        r"^set_global_assignment -name VERILOG_FILE (.+)$",
        (project / "8051_EP4CE.qsf").read_text(), re.MULTILINE)]
    demo = bytearray(LED_DEMO)
    demo[5] = demo[7] = demo[9] = 2  # Speed up software delay only.
    full = bytes.fromhex("75 90 F5 80 FE") + bytes(i & 255 for i in range(16379))
    short = bytes.fromhex("75 90 FA 80 FE")
    seg = load_image(args.seg_file if args.seg_file else root / "EP4CE/source/asm/hex/uart_download_seg.hex")
    for name, image in (("demo", demo), ("max", full), ("short", short), ("seg", seg)):
        packet = bytes(image) + struct.pack("<I", zlib.crc32(image))
        (work / f"{name}_packet.hex").write_text("\n".join(f"{b:02x}" for b in packet) + "\n")
    tops = ("tb_seg_download",) if args.seg_only else (
        "tb_download_uart", "tb_download_program_ram", "tb_uart_download", "tb_seg_download")
    for top in tops:
        output = work / f"{top}.vvp"
        command = [shutil.which("iverilog") or "iverilog", "-g2005", "-s", top,
                   "-I", str(root / "EP4CE/source/rtl/verilog"), "-o", str(output),
                   *sources, str(root / f"EP4CE/source/bench/verilog/{top}.v")]
        subprocess.run(command, cwd=work, check=True, timeout=60)
        sim_args = ["+STATIC_ONE"] if args.seg_static_one else []
        subprocess.run([shutil.which("vvp") or "vvp", "-i", str(output), f"+LENGTH={len(seg)}", *sim_args],
                       cwd=work, check=True, timeout=300)
    return 0


if __name__ == "__main__":
    sys.exit(main())
