#!/usr/bin/env bash
# Gets Wall Arcade ready to play on Linux. Everything stays inside this folder.
# It can be run again at any time: what is there already is kept.
#
#   ./setup.sh            for every computer
#   ./setup.sh --nvidia   with PyTorch, for the fastest ball finding on an NVIDIA graphics card
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")"
unset PYTHONPATH PYTHONHOME  # ROS adds packages here that clash with ours

needs=vision/requirements.txt
case "${1:-}" in
  "") ;;
  --nvidia) needs=vision/requirements-nvidia.txt ;;
  *) echo "usage: ./setup.sh [--nvidia]"; exit 1 ;;
esac
if [ "$(uname -s)-$(uname -m)" != "Linux-x86_64" ]; then
  echo "This script is for 64-bit Linux on an Intel or AMD processor. For Windows, see the README."
  exit 1
fi

echo "1/4  Python packages"
python=vision/.venv/bin/python
if command -v uv > /dev/null; then
  [ -x "$python" ] || uv venv --quiet --python 3.12 vision/.venv
  uv pip install --quiet --python "$python" -r "$needs"
else
  if [ ! -x "$python" ]; then
    python3 -c 'import sys; sys.exit(sys.version_info < (3, 12))' || { echo "Python 3.12 or newer is needed."; exit 1; }
    python3 -m venv vision/.venv || { echo "On Ubuntu, first run: sudo apt install python3-venv"; exit 1; }
  fi
  "$python" -m pip install --quiet -r "$needs"
fi

echo "2/4  Godot and the trained ball network"
"$python" -E tools/fetch.py godot balls.onnx balls_cut.onnx
if [ "$needs" = vision/requirements-nvidia.txt ]; then
  "$python" -E tools/fetch.py balls.pth
fi

echo "3/4  Funny voices"
if [ ! -f game/assets/sounds/drums.wav ]; then  # the last one of them
  "$python" -E tools/audio/get_voices.py game/assets/sounds > setup.log 2>&1 \
    || echo "     They could not be fetched. The games work without them; run this script again to retry."
fi

echo "4/4  Preparing the games"
if ! tools/godot/godot --headless --path game --import >> setup.log 2>&1; then
  echo "Godot could not prepare the games. Its messages are in setup.log."
  exit 1
fi

echo
echo "Ready. Start with ./play.sh"
