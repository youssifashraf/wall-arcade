"""Downloads the real photos used in training: balls, and people without balls.

python -I tools/fetch_coco.py FOLDER
Photos and labels are from COCO 2017 (cocodataset.org).
"""

import concurrent.futures as cf
import json
import pathlib
import random
import sys
import urllib.request
import zipfile

LABELS = "http://images.cocodataset.org/annotations/annotations_trainval2017.zip"
PERSON, BALL = 1, 37


def get(url: str, path: pathlib.Path) -> bool:
    if path.exists():
        return True
    part = path.with_suffix(".part")
    for _ in range(3):
        try:
            with urllib.request.urlopen(url, timeout=60) as r, open(part, "wb") as f:
                while chunk := r.read(1 << 20):
                    f.write(chunk)
            part.rename(path)
            return True
        except OSError:
            continue
    return False


def main(folder: pathlib.Path) -> None:
    folder.mkdir(parents=True, exist_ok=True)
    pack = folder / "labels.zip"
    assert get(LABELS, pack), "could not download the labels"
    random.seed(1)
    keep = {}
    for split, n_ball, n_people in (("train2017", 2600, 1500), ("val2017", 160, 0)):
        with zipfile.ZipFile(pack) as z:
            data = json.loads(z.read(f"annotations/instances_{split}.json"))
        balls, crowd, people = {}, set(), {}
        for a in data["annotations"]:
            if a["category_id"] == BALL:
                (crowd.add(a["image_id"]) if a["iscrowd"] else balls.setdefault(a["image_id"], []).append(a["bbox"]))
            elif a["category_id"] == PERSON and not a["iscrowd"] and a["bbox"][3] > 230 and len(a["segmentation"]) == 1:
                people.setdefault(a["image_id"], []).append({"bbox": a["bbox"], "poly": a["segmentation"][0]})
        with_ball = sorted(set(balls) - crowd)
        no_ball = sorted(set(people) - set(balls) - crowd)
        chosen = random.sample(with_ball, min(n_ball, len(with_ball))) + random.sample(no_ball, min(n_people, len(no_ball)))
        info = {i["id"]: i for i in data["images"]}
        keep[split] = [
            {"file": f"{split}/{info[i]['file_name']}", "w": info[i]["width"], "h": info[i]["height"], "balls": balls.get(i, []), "people": people.get(i, [])}
            for i in chosen
        ]
        (folder / split).mkdir(exist_ok=True)
    jobs = [(f"http://images.cocodataset.org/{r['file']}", folder / r["file"]) for rows in keep.values() for r in rows]
    with cf.ThreadPoolExecutor(24) as pool:
        done = list(pool.map(lambda j: get(*j), jobs))
    for rows in keep.values():
        rows[:] = [r for r in rows if (folder / r["file"]).exists()]
    (folder / "index.json").write_text(json.dumps(keep))
    print(f"{sum(done)} of {len(jobs)} photos ready")


if __name__ == "__main__":
    main(pathlib.Path(sys.argv[1]))
