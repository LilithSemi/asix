"""Check a block tapeout against its DEF template.

Environment variables:
  TEMPLATE_DEF - DEF template of the block
  FINAL_DEF    - DEF written by the flow
  GDS_FILE     - final GDS
  TOP_CELL     - name of the top cell
  BLOCK_W_UM   - block width in um
  BLOCK_H_UM   - block height in um
  POWER_NET    - name of the power net
  GROUND_NET   - name of the ground net
  POWER_PIN_LAYER - layer of the power pins
  LAYER        - boundary layer number
  DATATYPE     - boundary layer datatype
"""

import os
import re
import sys
from fractions import Fraction

import pya


def fail(text):
    print(f"FAIL: {text}", flush=True)
    sys.exit(1)


def read_pins(path):
    """Return {pin name: set of (layer, x0, y0, x1, y1) in um} from the PINS section of a DEF."""
    text = open(path).read()
    units = int(re.search(r"UNITS DISTANCE MICRONS (\d+)", text).group(1))
    section = re.search(r"^PINS \d+ ;(.*?)^END PINS", text, re.S | re.M).group(1)
    pins = {}
    for item in re.split(r"^\s*- ", section, flags=re.M)[1:]:
        name = item.split()[0]
        rects = re.findall(
            r"\+ LAYER (\S+) \( (-?\d+) (-?\d+) \) \( (-?\d+) (-?\d+) \)", item
        )
        place = re.search(
            r"\+ (?:PLACED|FIXED|COVER) \( (-?\d+) (-?\d+) \) (\S+)", item
        )
        if place is None:
            continue
        px, py = int(place.group(1)), int(place.group(2))
        shapes = set()
        for layer, x0, y0, x1, y1 in rects:
            shapes.add(
                (
                    layer,
                    Fraction(px + int(x0), units),
                    Fraction(py + int(y0), units),
                    Fraction(px + int(x1), units),
                    Fraction(py + int(y1), units),
                )
            )
        pins[name] = (shapes, place.group(3))
    return pins


final = read_pins(os.environ["FINAL_DEF"])
for net in (os.environ["POWER_NET"], os.environ["GROUND_NET"]):
    pin = final.get(net)
    if (
        pin is None
        or not pin[0]
        or not all(s[0] == os.environ["POWER_PIN_LAYER"] for s in pin[0])
    ):
        fail(
            f"pin {net} is missing or not on {os.environ['POWER_PIN_LAYER']} in the final DEF"
        )
for net in ("VDD", "VSS"):
    if net in final:
        fail(f"final DEF has a pin {net}")
print("PASS: power pins have the net names and the layer of the block")

template = read_pins(os.environ["TEMPLATE_DEF"])
for name, (shapes, orient) in sorted(template.items()):
    if shapes and name not in final:
        fail(f"pin {name} of the template is missing in the final DEF")
    if shapes and (not shapes <= final[name][0] or orient != final[name][1]):
        fail(f"pin {name} differs from the template in position, layer or orientation")
print(f"PASS: {len(template)} template pins have the template position and layer")

layout = pya.Layout()
layout.read(os.environ["GDS_FILE"])
top = layout.cell(os.environ["TOP_CELL"])
if top is None:
    fail(f"top cell {os.environ['TOP_CELL']} not found")
dbu = layout.dbu
block = pya.Box(
    0,
    0,
    round(float(os.environ["BLOCK_W_UM"]) / dbu),
    round(float(os.environ["BLOCK_H_UM"]) / dbu),
)
if top.bbox() != block:
    fail(f"top cell bbox {top.bbox()} is not the block {block}")
print(f"PASS: top cell bbox is {top.bbox()}")

index = layout.find_layer(int(os.environ["LAYER"]), int(os.environ["DATATYPE"]))
shapes = [] if index is None else list(top.shapes(index).each())
if len(shapes) != 1:
    fail(f"boundary layer has {len(shapes)} shapes in the top cell, expected 1")
if shapes[0].bbox() != block:
    fail(f"boundary shape {shapes[0].bbox()} does not cover the block {block}")
print("PASS: one boundary shape covers the block")
