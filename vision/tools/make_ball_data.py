"""Builds the ball training set: simulated throws plus real photos.

python -E tools/make_ball_data.py COCO_FOLDER PICTURES_FOLDER OUT --train 5000 --valid 400
"""

import argparse
import json
import multiprocessing as mp
import pathlib
import shutil
import sys

import cv2
import numpy as np

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parents[1]))
from wallvision.synth import BALLS, GLOWS, LIGHTS, SIZE, Ball, Person, Stage, random_room, throw_path, with_uv_lamp  # noqa: E402

coco = games = index = None


def setup(coco_dir, pictures):
    global coco, games, index
    cv2.setNumThreads(1)
    coco = pathlib.Path(coco_dir)
    index = json.loads((coco / "index.json").read_text())
    games = [cv2.cvtColor(cv2.imread(str(p)), cv2.COLOR_BGR2RGB) for p in sorted(pathlib.Path(pictures).glob("*.png"))]


def photo(row):
    return cv2.cvtColor(cv2.imread(str(coco / row["file"])), cv2.COLOR_BGR2RGB)


def cutout(rng, rows) -> np.ndarray:
    row = rows[rng.integers(len(rows))]
    who = row["people"][rng.integers(len(row["people"]))]
    img = photo(row)
    mask = np.zeros(img.shape[:2], np.uint8)
    cv2.fillPoly(mask, [np.array(who["poly"], np.float32).reshape(-1, 2).astype(np.int32)], 255)
    mask = cv2.GaussianBlur(mask, (0, 0), 0.8)
    x, y, w, h = (int(v) for v in who["bbox"])
    rgba = np.dstack([img, mask])[y : y + h, x : x + w]
    return rgba[:, ::-1] if rng.random() < 0.5 else rgba


def make(job):
    seed, out = job
    rng = np.random.default_rng(seed)
    rows = index["train2017"]
    peopled = [r for r in rows if r["people"]]
    # Mostly the real setup: the game fills the view, painted balls, a UV lamp.
    tight, lamp = rng.random() < 0.75, rng.random() < 0.6
    room = random_room(rng, list(LIGHTS)[rng.integers(4)], rng.uniform(0.75, 1.0) if tight else None)
    if lamp:
        room = with_uv_lamp(rng, room)
    # Half the time any photo is projected: the detector must not learn one game.
    if rng.random() < 0.5:
        pic = games[rng.integers(len(games))]
    else:
        pic = cv2.resize(photo(rows[rng.integers(len(rows))]), (1280, 720))
    balls = []
    for _ in range(rng.choice(4, p=[0.12, 0.48, 0.25, 0.15])):
        if rng.random() < 0.6:
            albedo = np.array(list(BALLS.values())[rng.integers(len(BALLS))]) * rng.uniform(0.7, 1.2)
        else:
            albedo = rng.uniform(0.02, 0.85, 3) ** 1.5
        glow = np.zeros(3)
        if lamp and rng.random() < 0.85:
            paint = np.array(list(GLOWS.values())[rng.integers(len(GLOWS))]) * rng.uniform(0.8, 1.2, 3)
            albedo, glow = 0.7 * paint, paint * rng.uniform(0.05, 0.9)
        balls.append(Ball(throw_path(rng, room), np.clip(albedo, 0.01, 0.95), rng.uniform(0.055, 0.11), glow))
    people = [Person(cutout(rng, peopled), rng.uniform(0, 3.2), rng.uniform(1.0, min(3.0, room.camera.centre[2] - 1.0)), rng.uniform(1.0, 1.5)) for _ in range(rng.choice(5, p=[0.2, 0.2, 0.25, 0.2, 0.15]))]
    img, truth = Stage(room, pic, rng).render(balls, people)
    side = SIZE[1]
    left = int(rng.integers(0, SIZE[0] - side + 1))
    boxes = []
    for t in truth:
        if t is None:
            continue
        u, v, r, seen = t
        x0, y0 = max(u - r - left, 0), max(v - r, 0)
        x1, y1 = min(u + r - left, side), min(v + r, side)
        if seen > 0.45 and x1 - x0 > r and y1 - y0 > r:
            boxes.append([x0, y0, x1 - x0, y1 - y0])
    name = f"sim_{seed}.jpg"
    cv2.imwrite(str(out / name), cv2.cvtColor(img[:, left : left + side], cv2.COLOR_RGB2BGR), [cv2.IMWRITE_JPEG_QUALITY, 92])
    return {"file": name, "w": side, "h": side, "balls": boxes}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("coco")
    ap.add_argument("pictures")
    ap.add_argument("out")
    ap.add_argument("--train", type=int, default=5000)
    ap.add_argument("--valid", type=int, default=400)
    ap.add_argument("--real", type=int, default=5000, help="most real photos to include")
    a = ap.parse_args()
    out = pathlib.Path(a.out)
    setup(a.coco, a.pictures)
    for split, n, first, real in (("train", a.train, 10_000, index["train2017"][:: max(1, len(index["train2017"]) // a.real)]), ("valid", a.valid, 900_000, index["val2017"])):
        folder = out / split
        folder.mkdir(parents=True, exist_ok=True)
        with mp.Pool(12, setup, (a.coco, a.pictures)) as pool:
            rows = list(pool.imap_unordered(make, [(first + i, folder) for i in range(n)], chunksize=8))
        for r in real:
            name = "real_" + pathlib.Path(r["file"]).name
            shutil.copy(coco / r["file"], folder / name)
            rows.append({**r, "file": name})
        images, notes = [], []
        for i, r in enumerate(rows):
            images.append({"id": i, "file_name": r["file"], "width": r["w"], "height": r["h"]})
            for b in r["balls"]:
                notes.append({"id": len(notes), "image_id": i, "category_id": 1, "bbox": [float(v) for v in b], "area": float(b[2] * b[3]), "iscrowd": 0})
        cats = [{"id": 0, "name": "objects", "supercategory": "none"}, {"id": 1, "name": "ball", "supercategory": "objects"}]
        (folder / "_annotations.coco.json").write_text(json.dumps({"images": images, "annotations": notes, "categories": cats}))
        print(split, len(images), "images,", len(notes), "balls")


if __name__ == "__main__":
    main()
