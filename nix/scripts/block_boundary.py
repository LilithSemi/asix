"""Draw the boundary layer rectangle over a block in the top cell of GDS_FILE, in place.

Environment variables:
  GDS_FILE   - path to the GDS file
  TOP_CELL   - name of the top cell
  BLOCK_W_UM - block width in um
  BLOCK_H_UM - block height in um
  LAYER      - boundary layer number
  DATATYPE   - boundary layer datatype
"""

import os
import sys

import pya

gds_file = os.environ["GDS_FILE"]
top_name = os.environ["TOP_CELL"]
block_w = float(os.environ["BLOCK_W_UM"])
block_h = float(os.environ["BLOCK_H_UM"])
layer = int(os.environ["LAYER"])
datatype = int(os.environ["DATATYPE"])

layout = pya.Layout()
layout.read(gds_file)
top = layout.cell(top_name)
if top is None:
    print(f"ERROR: top cell {top_name} not found", flush=True)
    sys.exit(1)

dbu = layout.dbu
block = pya.Box(0, 0, round(block_w / dbu), round(block_h / dbu))
shapes = top.shapes(layout.layer(layer, datatype))
# The DEF to GDS step can draw the die area on this layer already.
if not any(s.bbox() == block for s in shapes.each()):
    shapes.insert(block)
if top.bbox() != block:
    print(f"ERROR: top cell bbox {top.bbox()} is not the block {block}", flush=True)
    sys.exit(1)
print(f"Boundary {layer}/{datatype} drawn over {block_w}x{block_h}um")
layout.write(gds_file)
