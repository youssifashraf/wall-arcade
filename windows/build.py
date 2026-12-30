"""Makes the Windows setup file on this Linux computer.

python3 windows/build.py            everything: windows/dist/WallArcade-Setup.exe
python3 windows/build.py --no-setup only the folder windows/build/WallArcade, to copy by hand

Needs: ./setup.sh first, Godot's export templates (Godot: Editor, Manage Export Templates), and uv.
After training the ball network, run vision/tools/export_onnx.py first.
"""

import argparse
import hashlib
import json
import pathlib
import shutil
import struct
import subprocess
import urllib.request
import zipfile
import zlib

HERE = pathlib.Path(__file__).parent.resolve()
ROOT = HERE.parent
GODOT = ROOT / "tools/godot/godot"
OUT = HERE / "build" / "WallArcade"
KEEP = HERE / "downloads"
PYTHON = "https://www.python.org/ftp/python/3.12.10/python-3.12.10-embed-amd64.zip"
PYTHON_SHA256 = "4acbed6dd1c744b0376e3b1cf57ce906f9dc9e95e68824584c8099a63025a3c3"
# The maker's site keeps only the newest version. For another one, check on Windows that it is
# signed by Iriun Oy (Properties, Digital Signatures) before changing the fingerprint here.
IRIUN = "https://iriun.com/IriunWebcam-2.9.11.exe"
IRIUN_SHA256 = "dd08d23118650acf94782a7718b15315faa832ace38c76967ccf111930abbc46"


def fetch(address: str, sha256: str) -> pathlib.Path:
    """The file from windows/downloads, or else from the internet; never another file than expected."""
    KEEP.mkdir(exist_ok=True)
    file = KEEP / address.rsplit("/", 1)[1]
    if not file.exists():
        print("downloading", address)
        with urllib.request.urlopen(address, timeout=60) as r:
            file.write_bytes(r.read())
    if hashlib.sha256(file.read_bytes()).hexdigest() != sha256:
        raise SystemExit(f"{file} is not the file that it should be; delete it and try again")
    return file


def iriun() -> None:
    (OUT / "iriun").mkdir()
    shutil.copy(fetch(IRIUN, IRIUN_SHA256), OUT / "iriun/IriunWebcam-setup.exe")


def python() -> None:
    """A Python of its own, so nothing has to be installed on the laptop."""
    package = fetch(PYTHON, PYTHON_SHA256)
    home = OUT / "vision" / "python"
    with zipfile.ZipFile(package) as z:
        z.extractall(home)
    # Its own packages, and the folder above with the camera program.
    (home / "python312._pth").write_text("python312.zip\n.\nLib/site-packages\n..\n")
    subprocess.run([
        "uv", "pip", "install", "--quiet", "--python-platform", "x86_64-pc-windows-msvc", "--python-version", "3.12",
        "--only-binary", ":all:", "--target", str(home / "Lib/site-packages"), "-r", str(HERE / "requirements.txt")], check=True)
    # ONNX Runtime needs Microsoft's C++ library, which a fresh Windows does not have.
    for dll in (home / "Lib/site-packages").rglob("*140*.dll"):
        if dll.name.lower().startswith(("msvcp140", "vcruntime140", "concrt140")) and not (home / dll.name).exists() and "-" not in dll.name:
            shutil.copy(dll, home / dll.name)
    if not (home / "msvcp140.dll").exists():
        raise SystemExit("msvcp140.dll is missing: did msvc-runtime change?")


def camera_program() -> None:
    to = OUT / "vision"
    no_cache = shutil.ignore_patterns("__pycache__")
    shutil.copytree(ROOT / "vision/wallvision", to / "wallvision", ignore=no_cache)
    for name in ("serve.py", "list_cameras.py"):
        shutil.copy(ROOT / "vision" / name, to / name)
    (to / "models").mkdir()
    for name in ("balls.onnx", "balls_cut.onnx"):
        shutil.copy(ROOT / "vision/models" / name, to / "models" / name)


def icon() -> None:
    """An .ico is only a small header in front of a .png."""
    png = (HERE / "icon256.png").read_bytes()
    w, h = struct.unpack(">II", png[16:24])
    if max(w, h) > 256:
        raise SystemExit("icon256.png is larger than an .ico can hold (256)")
    head = struct.pack("<HHH", 0, 1, 1) + struct.pack("<BBBBHHII", w % 256, h % 256, 0, 0, 1, 32, len(png), 22)
    (OUT / "icon.ico").write_bytes(head + png)


def game() -> None:
    subprocess.run([GODOT, "--headless", "--path", ROOT / "game", "--export-release", "Windows Desktop", OUT / "WallArcade.exe"], check=True)
    for name in ("WallArcade.exe", "WallArcade.pck"):
        if not (OUT / name).exists():
            raise SystemExit(f"Godot did not make {name}")


def setup() -> None:
    """The setup program is a small Godot project of its own, with all the files packed inside."""
    work, to = HERE / "build" / "setup", HERE / "dist" / "WallArcade-Setup.exe"
    shutil.rmtree(work, ignore_errors=True)
    shutil.copytree(HERE / "setup", work, ignore=shutil.ignore_patterns("*.ps1", ".godot"))
    shutil.copy(ROOT / "game/assets/fonts/Baloo2.ttf", work / "font.ttf")
    shutil.copy(HERE / "icon256.png", work / "icon.png")
    for script in ("register.ps1", "uninstall.ps1", "iriun.ps1"):
        shutil.copy(HERE / "setup" / script, OUT / script)
    index, place = [], 0
    with (work / "payload.bin").open("wb") as pack:
        for path in sorted(p for p in OUT.rglob("*") if p.is_file()):
            data = path.read_bytes()
            packed = zlib.compress(data, 9)
            pack.write(packed)
            index.append([path.relative_to(OUT).as_posix(), place, len(packed), len(data)])
            place += len(packed)
    (work / "payload.json").write_text(json.dumps(index))
    to.parent.mkdir(exist_ok=True)
    to.unlink(missing_ok=True)
    subprocess.run([GODOT, "--headless", "--path", work, "--import"], check=True)
    subprocess.run([GODOT, "--headless", "--path", work, "--export-release", "Windows Desktop", to], check=True)
    if not to.exists() or to.stat().st_size < place:
        raise SystemExit("Godot did not make the setup file")
    shutil.rmtree(work)
    print(f"{to}: {to.stat().st_size / 1e6:.0f} MB")


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--no-setup", action="store_true")
    args = ap.parse_args()
    shutil.rmtree(OUT, ignore_errors=True)
    (OUT / "vision").mkdir(parents=True)
    game()
    camera_program()
    python()
    iriun()
    icon()
    size = sum(f.stat().st_size for f in OUT.rglob("*") if f.is_file())
    print(f"{OUT}: {size / 1e6:.0f} MB")
    if args.no_setup:
        return
    setup()


if __name__ == "__main__":
    main()
