import numpy as np
import pytest

from wallvision.clock import FrameClock


def run(filmed, late):
    clock = FrameClock()
    arrived = np.maximum.accumulate(filmed + late)
    return np.array([clock.tick(t) for t in arrived]), clock


@pytest.mark.parametrize("fps", [30, 59.94])
@pytest.mark.parametrize("ms", [5, 15, 30])
def test_uneven_arrival(fps, ms):
    rng = np.random.default_rng(1)
    filmed = np.arange(900) / fps + 100
    steady, clock = run(filmed, rng.exponential(ms / 1000, 900) + 0.1)
    off = (steady - filmed)[120:]
    # A constant delay is fine; what bends a path is the change from frame to frame.
    wobble = [np.ptp(off[i : i + 12]) for i in range(len(off) - 12)]
    assert np.median(wobble) < 0.001
    assert np.percentile(wobble, 95) < 0.004
    assert clock.fps == pytest.approx(fps, rel=0.01)


def test_lost_frames():
    rng = np.random.default_rng(2)
    filmed = np.arange(900) / 30
    keep = np.ones(900, bool)
    keep[400:403] = keep[600] = False
    filmed = filmed[keep]
    steady, _ = run(filmed, rng.exponential(0.004, len(filmed)))
    assert np.abs(steady - filmed)[480:590].max() < 0.006
    assert np.abs(steady - filmed)[680:].max() < 0.006


def test_stream_that_restarts():
    clock = FrameClock()
    for k in range(100):
        clock.tick(k / 30)
    assert clock.tick(20.0) == pytest.approx(20.0)


@pytest.mark.parametrize("seed", range(4))
def test_busy_computer(seed):
    """While a game runs, whole stretches arrive late and now and then a frame is lost."""
    rng = np.random.default_rng(seed)
    filmed = np.arange(3600) / 30
    late = rng.exponential(0.006, 3600)
    for a in rng.integers(300, 3500, 25):
        late[a : a + rng.integers(20, 90)] += rng.uniform(0.01, 0.04)
    keep = rng.random(3600) > 0.004
    filmed, late = filmed[keep], late[keep]
    steady, clock = run(filmed, late)
    off = (steady - filmed)[120:]
    wobble = np.array([np.ptp(off[i : i + 12]) for i in range(len(off) - 12)])
    assert np.mean(wobble > 0.006) < 0.20  # a throw or two may suffer, never all
    assert np.mean(wobble[-900:] > 0.006) < 0.20
    assert clock.fps == pytest.approx(30, rel=0.02)
