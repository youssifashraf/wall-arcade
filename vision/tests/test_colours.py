import numpy as np
import pytest

from wallvision.colours import BallTeams, ball_colour, paint


def disc(paint, back=(90, 90, 90), glare=False):
    img = np.full((80, 80, 3), back, np.uint8)
    yy, xx = np.mgrid[:80, :80]
    r = np.hypot(xx - 40, yy - 40)
    img[r < 16] = paint
    if glare:
        img[r < 7] = 255
    return img


@pytest.mark.parametrize("glare", [False, True])
@pytest.mark.parametrize("paint,team", [((255, 140, 40), 0), ((90, 255, 100), 1), ((120, 60, 15), 0), ((25, 90, 30), 1)])
def test_orange_and_green(paint, team, glare):
    # A strongly coloured picture behind the ball must not matter.
    img = disc(paint, back=(20, 40, 255), glare=glare)
    assert BallTeams("orange", "green").of(ball_colour(img, 40, 40, 16)) == team


def test_grey_ball_has_no_team():
    assert BallTeams("orange", "green").of(ball_colour(disc((200, 200, 200)), 40, 40, 16)) is None


def test_ball_at_the_edge_of_the_picture():
    ball_colour(disc((255, 140, 40)), -5, 200, 16)


def test_colours_too_close():
    with pytest.raises(ValueError):
        BallTeams("red", "pink")


def test_a_shadow_has_no_colour():
    # In a dark game a shadow is nearly black, with a trace of purple: it once counted as a red ball.
    back = disc((60, 40, 110), back=(60, 40, 110))
    shadow = disc((20, 4, 15), back=(60, 40, 110))
    assert np.hypot(*paint(shadow, back, 40, 40, 16)) < 0.02
    assert np.hypot(*ball_colour(shadow, 40, 40, 16)) > 0.5  # by its hue alone it would be a red one


@pytest.mark.parametrize("ball,team", [((230, 25, 70), 0), ((105, 95, 10), 1)])
def test_paint_in_front_of_a_dark_picture_counts_most(ball, team):
    dark, red = disc((25, 10, 40), back=(25, 10, 40)), disc((235, 30, 40), back=(235, 30, 40))
    clean = np.array(paint(disc(ball, back=(25, 10, 40)), dark, 40, 40, 16))
    # In front of a red light half of the ball's colour is that of the light.
    tinted = np.array(paint(disc(tuple((np.array(ball) + (235, 30, 40)) // 2), back=(235, 30, 40)), red, 40, 40, 16))
    teams = BallTeams("red", "yellow")
    assert teams.of(clean) == team and teams.of(clean + tinted) == team
    assert np.hypot(*clean) > 2 * np.hypot(*tinted)
