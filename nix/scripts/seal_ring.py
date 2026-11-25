"""Insert the PDK seal ring around the die of GDS_FILE, in place.

The ring is a PCell from the PDK. The design must stay inside the die
inset by SEAL_MARGIN_UM, so the ring and its spacing rules stay clear.

Environment variables:
  GDS_FILE        - GDS path (modified in place)
  TOP_CELL        - name of the top cell
  DIE_W_UM        - die width in um
  DIE_H_UM        - die height in um
  SEAL_MARGIN_UM  - ring width plus spacing in um
  SEAL_PYMACROS   - directory that holds the PCell package
  SEAL_MODULE     - PCell package name
  SEAL_LIBRARY    - PCell library name
  SEAL_CELL       - PCell name
  SEAL_PARAMS     - PCell options as JSON (optional)
"""

import json
import os
import sys

import pya


def fail(message):
    # KLayout exits with status 0 on sys.exit(message), so print and exit with 1.
    print(message, flush=True)
    sys.exit(1)


gds_file = os.environ["GDS_FILE"]
top_cell = os.environ["TOP_CELL"]
die_w = float(os.environ["DIE_W_UM"])
die_h = float(os.environ["DIE_H_UM"])
margin = float(os.environ["SEAL_MARGIN_UM"])

sys.path.insert(1, os.environ["SEAL_PYMACROS"])
module = __import__(os.environ["SEAL_MODULE"], fromlist=[os.environ["SEAL_LIBRARY"]])
getattr(module, os.environ["SEAL_LIBRARY"])()

layout = pya.Layout()
layout.read(gds_file)
top = layout.cell(top_cell)
if top is None:
    fail(f"ERROR: top cell {top_cell} not found")

design = top.dbbox()
if (
    design.left < margin - 1e-6
    or design.bottom < margin - 1e-6
    or design.right > die_w - margin + 1e-6
    or design.top > die_h - margin + 1e-6
):
    fail(f"ERROR: design {design} is inside the {margin} um seal ring margin")

params = json.loads(os.environ.get("SEAL_PARAMS", "{}"))
params.update({"w": die_w, "h": die_h})
pcell = layout.create_cell(os.environ["SEAL_CELL"], os.environ["SEAL_LIBRARY"], params)
if pcell is None:
    fail("ERROR: cannot create the seal ring PCell")
static = layout.convert_cell_to_static(pcell.cell_index())
layout.delete_cell(pcell.cell_index())
layout.rename_cell(static, "sealring")
top.insert(pya.CellInstArray(static, pya.Trans()))

options = pya.SaveLayoutOptions()
options.write_context_info = False
layout.write(gds_file, options)
print(f"Added seal ring {die_w} x {die_h} um")
