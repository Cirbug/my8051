"""Build main.c -> template.hex with Keil C51; no FPGA programming."""
import argparse
from pathlib import Path
import subprocess
import sys


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--keil", type=Path, default=Path("F:/Keil v5/C51"),
                        help="Keil C51 directory containing BIN, INC and LIB")
    args = parser.parse_args()
    project = Path(__file__).resolve().parent
    keil = args.keil.resolve()
    library = keil / "LIB/C51S.LIB"
    for path in (keil/"BIN/C51.EXE", keil/"BIN/BL51.EXE", keil/"BIN/OH51.EXE", library):
        if not path.is_file():
            raise SystemExit(f"Missing {path}; set --keil to your C51 installation")
    # BL51 parses its own command line; a response file preserves spaces.
    response = ('"main.obj",\n' + f'"{library}"\n' + 'TO "template"\n'
                'RAMSIZE(256)\nCODE(0x0000-0x3FFF)\n')
    (project/"template.lnp").write_text(response, encoding="ascii")
    commands = (
        ("C51.EXE", ["main.c", f"INCDIR({keil/'INC'})", "OPTIMIZE(8,SPEED)", "SMALL"]),
        ("BL51.EXE", ["@template.lnp"]),
        ("OH51.EXE", ["template"]),
    )
    for tool, arguments in commands:
        subprocess.run([str(keil/"BIN"/tool), *arguments], cwd=project, check=True, timeout=30)
    sys.path.insert(0, str(project.parent/"EP4CE/tools"))
    from download_8051 import load_image
    image = load_image(project/"template.hex")
    print(f"Built {len(image)} bytes: {project/'template.hex'}")


if __name__ == "__main__":
    main()
