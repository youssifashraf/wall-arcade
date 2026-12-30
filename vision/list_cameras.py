"""Prints the names of this Windows computer's cameras, in the order OpenCV numbers them."""

import json

from pygrabber.dshow_graph import FilterGraph

print(json.dumps(FilterGraph().get_input_devices()))
