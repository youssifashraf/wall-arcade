"""Fetches the files that are too large for this repository, and checks that each is the right one.

python3 tools/fetch.py godot balls.onnx balls_cut.onnx [balls.pth]
"""

import hashlib
import pathlib
import sys
import urllib.request
import zipfile

ROOT = pathlib.Path(__file__).resolve().parents[1]
MODELS = "https://github.com/youssifashraf/wall-arcade/releases/download/v1.0/"
GODOT = "https://github.com/godotengine/godot/releases/download/4.7.2-stable/Godot_v4.7.2-stable_linux.x86_64.zip"

# name: address, SHA-256, where it goes
FILES = {
    "godot": (GODOT, "cadd3204e728a35d3f13adb7fd0d7902636b79f6b95c40c265eb73b6c35329e4", "tools/godot/godot"),
    "balls.onnx": (MODELS + "balls.onnx", "3d9c686bd903f03419b59a0e83613e354d513c02a51e61f867005b8e5f36d3a0", "vision/models/balls.onnx"),
    "balls_cut.onnx": (MODELS + "balls_cut.onnx", "cd14fb1da5b1fb5081942dc54341e68be9793ee03e1b6089c4807df13f5b9aa9", "vision/models/balls_cut.onnx"),
    "balls.pth": (MODELS + "balls.pth", "480c4fe755226885dc6ba11df3f4015c65c17b66781dbefc71b63a11ebdb769f", "vision/models/balls.pth"),
}


def download(address: str, sha256: str, to: pathlib.Path) -> None:
    """Under another name until it is complete and checked, so a broken file is never used."""
    part = to.with_name(to.name + ".part")
    seen = hashlib.sha256()
    try:
        with urllib.request.urlopen(address, timeout=60) as r, part.open("wb") as f:
            while chunk := r.read(1 << 20):
                f.write(chunk)
                seen.update(chunk)
        if seen.hexdigest() != sha256:
            raise SystemExit(f"{address} is not the file that it should be. Nothing was installed.")
        part.replace(to)
    except OSError as problem:
        raise SystemExit(f"could not download {address}: {problem}")
    finally:
        part.unlink(missing_ok=True)


def main(names: list[str]) -> None:
    for name in names:
        address, sha256, place = FILES[name]
        target = ROOT / place
        if target.exists():
            continue
        target.parent.mkdir(parents=True, exist_ok=True)
        print("     downloading", address.rsplit("/", 1)[1], flush=True)
        if not address.endswith(".zip"):
            download(address, sha256, target)
            continue
        pack = target.with_name("download.zip")
        download(address, sha256, pack)
        with zipfile.ZipFile(pack) as z:
            program = next(n for n in z.namelist() if n.endswith("x86_64"))
            target.write_bytes(z.read(program))
        target.chmod(0o755)
        pack.unlink()


if __name__ == "__main__":
    if len(sys.argv) < 2 or not set(sys.argv[1:]) <= set(FILES):
        raise SystemExit(__doc__ + "\nnames: " + " ".join(FILES))
    main(sys.argv[1:])
