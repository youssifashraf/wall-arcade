"""Trains the ball finder on the set from make_ball_data.py.

python -E tools/train_balls.py DATASET OUTPUT --epochs 12
"""

import argparse

from rfdetr import RFDETRSmall

if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("dataset")
    ap.add_argument("output")
    ap.add_argument("--epochs", type=int, default=12)
    ap.add_argument("--batch", type=int, default=4)
    ap.add_argument("--resume", help="continue from this checkpoint")
    ap.add_argument("--start", help="begin from these trained weights")
    a = ap.parse_args()
    model = RFDETRSmall(pretrain_weights=a.start) if a.start else RFDETRSmall()
    model.train(
        dataset_dir=a.dataset,
        output_dir=a.output,
        epochs=a.epochs,
        batch_size=a.batch,
        grad_accum_steps=max(1, 16 // a.batch),
        num_workers=6,
        checkpoint_interval=1,
        resume=a.resume,
        tensorboard=False,
        progress_bar="tqdm",
    )
