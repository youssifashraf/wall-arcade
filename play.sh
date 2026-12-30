#!/usr/bin/env bash
# Starts Wall Arcade: the menu, all games, and the camera program behind them.
# The camera and the sizes of the room are set in the menu's Settings.
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")"
unset PYTHONPATH PYTHONHOME  # ROS adds packages here that clash with ours
if [ ! -x tools/godot/godot ]; then
  echo "Please run ./setup.sh first."
  exit 1
fi
exec tools/godot/godot --path game --fullscreen
