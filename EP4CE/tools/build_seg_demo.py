"""Assemble the board's 8051 display demo with Keil A51/BL51/OH51."""
import argparse
from pathlib import Path
import shutil
import subprocess

from download_8051 import load_image


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--keil", type=Path, default=Path("F:/Keil v5/C51/BIN"),
                        help="Directory containing A51.EXE, BL51.EXE, OH51.EXE")
    args = parser.parse_args()
    root = Path(__file__).resolve().parents[2]
    work = root / "build/seg_demo"
    work.mkdir(parents=True, exist_ok=True)
    source = root / "EP4CE/source/asm/uart_download_seg.asm"
    shutil.copy2(source, work / source.name)
    for tool, arguments in (
        ("A51.EXE", ["uart_download_seg.asm"]),
        ("BL51.EXE", ["uart_download_seg.obj", "TO", "uart_download_seg"]),
        ("OH51.EXE", ["uart_download_seg"]),
    ):
        executable = args.keil / tool
        if not executable.is_file():
            raise SystemExit(f"Missing {executable}; specify --keil with C51/BIN directory")
        subprocess.run([str(executable), *arguments], cwd=work, check=True, timeout=30)
    built_hex = work / "uart_download_seg.hex"
    image = load_image(built_hex)
    destination = root / "EP4CE/source/asm/hex/uart_download_seg.hex"
    shutil.copy2(built_hex, destination)
    print(f"Built {len(image)} bytes: {destination}")


if __name__ == "__main__":
    main()
