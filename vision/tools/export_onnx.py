"""Writes the trained ball network for ONNX Runtime, which runs without PyTorch:
models/balls.onnx sees the whole picture, models/balls_cut.onnx a part of it, for slower computers.

.venv/bin/python -E tools/export_onnx.py

Needs onnx and onnxruntime beside the training packages. Run it again after
each training, before building the Windows setup file.
"""

import pathlib
import shutil
import tempfile

from rfdetr import RFDETRSmall

MODELS = pathlib.Path(__file__).parents[1] / "models"

if __name__ == "__main__":
    model = RFDETRSmall(pretrain_weights=str(MODELS / "balls.pth"))
    with tempfile.TemporaryDirectory() as folder:
        for name, how in (("balls.onnx", {"batch_size": 2}), ("balls_cut.onnx", {"batch_size": 1, "shape": (256, 256)})):
            made = pathlib.Path(model.export(output_dir=f"{folder}/{name}", verbose=False, **how))
            made = made if made.is_file() else next(made.rglob("*.onnx"))
            shutil.copy(made, MODELS / name)
            print(MODELS / name, f"{(MODELS / name).stat().st_size / 1e6:.0f} MB")
