"""Stamp text into a GDS file on a comment/documentation layer.

Places text (e.g. a Nix store path) as polygon outlines on a
non-routing layer so it's visible in the die but doesn't affect
DRC or signal integrity.

Environment variables:
  GDS_FILE   - path to input GDS file (modified in-place)
  TOP_CELL   - name of the cell that receives the text
  STAMP_TEXT - text string to stamp
  LAYER      - (optional) GDS layer number, default 236
  DATATYPE   - (optional) GDS datatype, default 0
  FONT_SIZE  - (optional) largest text height in microns, default 80
  X_OFFSET   - (optional) distance in microns from the left and right edges, default 50
  Y_OFFSET   - (optional) distance in microns from the top and bottom edges, default 50
"""

import os
import sys

import pya

gds_file = os.environ["GDS_FILE"]
stamp_text = os.environ["STAMP_TEXT"]
top_name = os.environ["TOP_CELL"]
layer_num = int(os.environ.get("LAYER", "236"))
datatype = int(os.environ.get("DATATYPE", "0"))
max_font_um = float(os.environ.get("FONT_SIZE", "80"))
MIN_FONT_UM = 8.0
x_offset = float(os.environ.get("X_OFFSET", "50"))
y_offset = float(os.environ.get("Y_OFFSET", "50"))

layout = pya.Layout()
layout.read(gds_file)

top_cell = layout.cell(top_name)
if top_cell is None:
    print(f"ERROR: top cell {top_name} not found in {gds_file}", flush=True)
    sys.exit(1)

li = layout.layer(layer_num, datatype)
dbu = layout.dbu
die_bbox = top_cell.bbox()
limit = pya.Box(
    die_bbox.left + int(x_offset / dbu),
    die_bbox.bottom + int(y_offset / dbu),
    die_bbox.right - int(x_offset / dbu),
    die_bbox.top - int(y_offset / dbu),
)
available_w_um = limit.width() * dbu
available_h_um = limit.height() * dbu

if available_w_um <= 0 or available_h_um <= 0:
    print("ERROR: the die is smaller than the stamp offsets", flush=True)
    sys.exit(1)

gen = pya.TextGenerator.default_generator()


def render(font_um):
    # Wrap the text to the available width and stack the lines from the top
    lines = []
    line = ""
    for ch in stamp_text:
        if (
            line
            and gen.text(line + ch, dbu, font_um).bbox().width() * dbu > available_w_um
        ):
            lines.append(line)
            line = ""
        line += ch
    lines.append(line)
    regions = []
    for i, line in enumerate(lines):
        region = gen.text(line, dbu, font_um)
        region.move(
            limit.left - region.bbox().left,
            limit.top - region.bbox().top - int(i * font_um * 1.4 / dbu),
        )
        regions.append(region)
    return lines, regions


# Reduce the font until the text is inside the die offsets on all sides
font_height_um = max_font_um
while True:
    lines, regions = render(font_height_um)
    if all(
        limit.contains(r.bbox().p1) and limit.contains(r.bbox().p2) for r in regions
    ):
        break
    font_height_um *= 0.9
    if font_height_um < MIN_FONT_UM:
        print(
            f"ERROR: the stamp does not fit in {available_w_um:.0f} x "
            f"{available_h_um:.0f} um",
            flush=True,
        )
        sys.exit(1)

for region in regions:
    top_cell.shapes(li).insert(region)

tmp_file = gds_file + ".tmp.gds"
layout.write(tmp_file)
os.replace(tmp_file, gds_file)

print(
    f"Stamped {len(lines)} line(s) on layer {layer_num}/{datatype}, "
    f"height {font_height_um:.0f} um/line"
)
