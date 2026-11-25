"""Finalize GDS for fab submission.

Performs fab-specific post-processing on the merged GDS:
  - Draws a seal ring frame on the specified layer (fabs that set sealRing) and moves the design
    inside it
  - Places the fab ID cells from their GDS files (the fab fills them with the die ID)
  - Removes orphan top-level cells (unused standard cells)
  - Validates origin and dimensions

Environment variables:
  GDS_FILE       - input/output GDS path (modified in place)
  TOP_CELL       - name of the top-level cell
  DIE_W_UM       - full die width in um (including seal ring)
  DIE_H_UM       - full die height in um (including seal ring)
  SEAL_LAYER     - seal ring GDS layer (optional)
  SEAL_DATATYPE  - seal ring GDS datatype (optional)
  SEAL_WIDTH_UM  - seal ring width in um (optional)
  ID_CELLS       - JSON list of ID cells (optional). Each entry has name, gds, w, h
                   (cell size in um), anchor (bl or tr), x, y (distance in um from the
                   die corner to the nearest corner of the placed cell) and rotation
                   (counterclockwise degrees, a multiple of 90).
"""

import json
import os
import sys

import pya

gds_file = os.environ["GDS_FILE"]
top_cell_name = os.environ["TOP_CELL"]
die_w = float(os.environ.get("DIE_W_UM", "0"))
die_h = float(os.environ.get("DIE_H_UM", "0"))
seal_layer = int(os.environ.get("SEAL_LAYER", "0"))
seal_datatype = int(os.environ.get("SEAL_DATATYPE", "0"))
seal_width = float(os.environ.get("SEAL_WIDTH_UM", "0"))
id_cells = json.loads(os.environ.get("ID_CELLS", "[]"))

layout = pya.Layout()
layout.read(gds_file)

top = layout.cell(top_cell_name)
if top is None:
    print(f"ERROR: Top cell '{top_cell_name}' not found", flush=True)
    sys.exit(1)

dbu = layout.dbu

# Remove orphan top-level cells (standard cells loaded but not instantiated)
orphans = []
for cell in layout.each_cell():
    if cell.is_top() and cell.name != top_cell_name:
        orphans.append(cell.cell_index())
if orphans:
    print(f"Removing {len(orphans)} orphan top-level cells")
    for ci in orphans:
        layout.delete_cell(ci)

# Add seal ring if configured
if seal_width > 0 and die_w > 0 and die_h > 0:
    li = layout.layer(seal_layer, seal_datatype)
    sw = int(seal_width / dbu)
    dw = int(die_w / dbu)
    dh = int(die_h / dbu)

    # Move all existing geometry by the seal ring offset
    top.transform(pya.Trans(sw, sw))

    # Draw seal ring as a frame around the full die
    outer = pya.Box(0, 0, dw, dh)
    inner = pya.Box(sw, sw, dw - sw, dh - sw)
    ring = pya.Region(outer) - pya.Region(inner)
    for poly in ring.each():
        top.shapes(li).insert(poly)

    print(f"Added seal ring: {seal_width}um wide on layer {seal_layer}/{seal_datatype}")
    print(f"Die: {die_w}x{die_h}um, User area offset: ({seal_width},{seal_width})um")

# Place the ID cells
if id_cells and (die_w <= 0 or die_h <= 0):
    print("ERROR: ID cells need the die size", flush=True)
    sys.exit(1)
for spec in id_cells:
    name = spec["name"]
    if layout.cell(name) is not None:
        print(f"ERROR: cell {name} exists already", flush=True)
        sys.exit(1)
    src_layout = pya.Layout()
    src_layout.read(spec["gds"])
    src = src_layout.cell(name)
    if src is None or abs(src_layout.dbu - dbu) > 1e-12:
        print(f"ERROR: {spec['gds']} has no cell {name} with dbu {dbu}", flush=True)
        sys.exit(1)
    cell = layout.create_cell(name)
    cell.copy_tree(src)
    size = (round(spec["w"] / dbu), round(spec["h"] / dbu))
    if (cell.bbox().width(), cell.bbox().height()) != size:
        print(f"ERROR: cell {name} is {cell.bbox()}, expected size {size}", flush=True)
        sys.exit(1)
    rot = (spec["rotation"] // 90) % 4
    placed = pya.Trans(rot, False, 0, 0) * cell.bbox()
    gap_x = round(spec["x"] / dbu)
    gap_y = round(spec["y"] / dbu)
    if spec["anchor"] == "bl":
        left, bottom = gap_x, gap_y
    else:
        left = round(die_w / dbu) - gap_x - placed.width()
        bottom = round(die_h / dbu) - gap_y - placed.height()
    top.insert(
        pya.CellInstArray(
            cell.cell_index(),
            pya.Trans(rot, False, left - placed.left, bottom - placed.bottom),
        )
    )
    print(f"Placed ID cell {name} at ({left * dbu}, {bottom * dbu}) um")

# Validate
final_bbox = top.bbox()
print(f"Final layout: {final_bbox.width()*dbu:.1f}x{final_bbox.height()*dbu:.1f}um")
print(f"Origin: ({final_bbox.left*dbu:.1f}, {final_bbox.bottom*dbu:.1f})")

top_count = sum(1 for c in layout.each_cell() if c.is_top())
if top_count != 1:
    print(f"ERROR: {top_count} top-level cells, expected 1", flush=True)
    sys.exit(1)
else:
    print("OK: exactly 1 top-level cell")

layout.write(gds_file)
print(f"Wrote {gds_file}")
