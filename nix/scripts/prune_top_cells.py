"""Remove the empty top cells other than TOP_CELL from GDS_FILE, in place.

The fill scripts leave empty pattern cells that no cell instantiates.
A top cell that holds shapes stays, so the GDS check can report it.
"""

import os
import sys

import pya

gds_file = os.environ["GDS_FILE"]
top_cell = os.environ["TOP_CELL"]

layout = pya.Layout()
layout.read(gds_file)
if layout.cell(top_cell) is None:
    print(f"ERROR: top cell {top_cell} not found", flush=True)
    sys.exit(1)
empty = [
    c.cell_index()
    for c in layout.each_cell()
    if c.is_top() and c.name != top_cell and c.bbox().empty()
]
for index in empty:
    layout.prune_cell(index, -1)
print(f"Removed {len(empty)} empty top cells")
layout.write(gds_file)
