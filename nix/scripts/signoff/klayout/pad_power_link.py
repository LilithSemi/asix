"""Check that each power pad has its own metal link to the core power ring of its net.

The net of a pad is the net on its supply pin in the powered netlist. The placement in the DEF
ties each pad instance of the layout to its name in the netlist.

Only the shapes of the top cell and of the via cells count as metal. The shapes inside the pad
cells are left out, so a connection through the abutted pad rails or through another pad is not
a link. A link starts at the top level shapes that touch the Metal2 of the pad under the label of
its supply pin. The check follows the metal and the vias from there. The ring of a net is the
largest result of its pads. A pad passes when its result equals the ring and the ring spans a
quarter of the die. A top level bus that touches several pads of a net links each of them.

Pad cells in a cell below the top cell are not supported and fail the check.

Environment variables:
  GDS_PATH    - GDS to check
  DEF_FILE    - final DEF with the placement of the pads
  NETLIST     - powered netlist with the supply nets of the pads
  TOP_CELL    - name of the top cell
  PAD_CELLS   - JSON object, pad cell name to the name of its supply pin
  STACK       - JSON list of [layer, datatype]: the link layer, then the vias and metals above it
  VIA_PREFIX  - name prefix of the via cells
  STATUS      - path of the status file to write
  REPORT      - path of the report file to write
"""

import json
import math
import os
import re
import sys

import pya

pad_cells = json.loads(os.environ["PAD_CELLS"])
stack = json.loads(os.environ["STACK"])
via_prefix = os.environ["VIA_PREFIX"]


def die(msg):
    print(f"FAIL: {msg}", flush=True)
    sys.exit(1)


def bare(name):
    return name.replace("\\", "").strip()


def read_def(path):
    """Pad placements as a list of (name, master, x, y) in micrometers."""
    text = open(path).read()
    unit = re.search(r"UNITS\s+DISTANCE\s+MICRONS\s+(\d+)", text)
    if unit is None:
        die(f"no UNITS in {path}")
    scale = int(unit.group(1))
    body = re.search(r"\nCOMPONENTS\s+\d+\s*;(.*?)\nEND COMPONENTS", text, re.S)
    found = []
    for stmt in (body.group(1) if body else "").split(";"):
        m = re.match(
            r"\s*-\s+(\S+)\s+(\S+)\b.*?\(\s*(-?\d+)\s+(-?\d+)\s*\)", stmt, re.S
        )
        if m and m.group(2) in pad_cells:
            found.append(
                (
                    bare(m.group(1)),
                    m.group(2),
                    int(m.group(3)) / scale,
                    int(m.group(4)) / scale,
                )
            )
    return found


def read_nets(path):
    """Net on the supply pin of each pad instance, by instance name."""
    text = open(path).read()
    nets = {}
    for master, pin in pad_cells.items():
        for m in re.finditer(
            rf"^\s*{re.escape(master)}\s+(\S+)\s*\((.*?)\);", text, re.S | re.M
        ):
            for p in re.finditer(r"\.(\w+)\s*\(([^)]*)\)", m.group(2)):
                if p.group(1) == pin:
                    nets[bare(m.group(1))] = bare(p.group(2))
    return nets


layout = pya.Layout()
layout.read(os.environ["GDS_PATH"])
dbu = layout.dbu
top = layout.cell(os.environ["TOP_CELL"])
if top is None:
    die(f"no cell {os.environ['TOP_CELL']}")

direct = [i for i in top.each_inst() if i.cell.name in pad_cells]
everywhere = 0
it = pya.RecursiveInstanceIterator(layout, top)
while not it.at_end():
    if it.inst_cell().name in pad_cells:
        everywhere += 1
    it.next()
report = []
failures = []

if everywhere > len(direct):
    msg = f"{everywhere - len(direct)} power pads are below the top cell, a pad ring in a wrapper cell is not supported"
    report.append(f"FAIL {msg}")
    failures.append(msg)

placed = read_def(os.environ["DEF_FILE"])
supply = read_nets(os.environ["NETLIST"])
if not placed and not everywhere:
    report.append("PASS no power pads in the layout")

via_cells = {
    c.cell_index() for c in layout.each_cell() if c.name.startswith(via_prefix)
}
layers = []
for layer, datatype in stack:
    li = layout.find_layer(layer, datatype)
    region = pya.Region()
    if li is not None:
        it = pya.RecursiveShapeIterator(layout, top, li)
        it.max_depth = 0
        region = pya.Region(it)
        # A via cell holds an array of cuts. The box around the array is enough for the connectivity.
        for inst in top.each_inst():
            if inst.cell_index in via_cells:
                box = inst.cell.bbox_per_layer(li)
                if not box.empty():
                    for trans in inst.cell_inst.each_trans():
                        region.insert(trans * box)
    layers.append(region.merged())


def flood(seed):
    """Metal and vias connected to the seed on the link layer, or None when nothing touches it."""
    sel = [pya.Region() for _ in layers]
    sel[0] = layers[0].interacting(seed)
    if sel[0].is_empty():
        return None
    while True:
        before = [r.area() for r in sel]
        for i, region in enumerate(layers):
            near = pya.Region()
            for j in (i - 1, i + 1):
                if 0 <= j < len(layers):
                    near += sel[j]
            sel[i] = region.interacting(sel[i] + near)
        if [r.area() for r in sel] == before:
            return sel


def same(a, b):
    return all((x ^ y).is_empty() for x, y in zip(a, b))


def where(inst):
    box = inst.bbox()
    return f"({box.left * dbu:g},{box.bottom * dbu:g})"


def label_seed(inst, pin):
    cell = inst.cell
    link = layout.find_layer(*stack[0])
    metal = pya.Region(pya.RecursiveShapeIterator(layout, cell, link)).merged()
    dots = pya.Region()
    for li in layout.layer_indexes():
        it = pya.RecursiveShapeIterator(layout, cell, li)
        while not it.at_end():
            shape = it.shape()
            if shape.is_text() and shape.text_string == pin:
                at = (it.trans() * shape.text_trans).disp
                dots.insert(pya.Box(at.x, at.y, at.x, at.y).enlarged(1, 1))
            it.next()
    return metal.interacting(dots).transformed(inst.trans)


pads = {}
taken = set()
for inst in direct:
    pin = pad_cells[inst.cell.name]
    box = inst.bbox()
    near = [
        (math.hypot(x - box.left * dbu, y - box.bottom * dbu), name)
        for name, master, x, y in placed
        if master == inst.cell.name and name not in taken
    ]
    label = f"pad {inst.cell.name} at {where(inst)}"
    if not near or min(near)[0] > 5:
        msg = f"{label} has no matching component in the DEF"
        report.append(f"FAIL {msg}")
        failures.append(f"{inst.cell.name} at {where(inst)}")
        continue
    name = min(near)[1]
    taken.add(name)
    net = supply.get(name)
    if not net:
        report.append(f"FAIL {label} ({name}) has no net on its {pin} pin")
        failures.append(f"{inst.cell.name} at {where(inst)}")
        continue
    seed = label_seed(inst, pin)
    pads.setdefault(net, []).append(
        (inst, name, flood(seed) if not seed.is_empty() else None)
    )

for name, master, _, _ in placed:
    if name not in taken and (direct or not everywhere):
        report.append(
            f"FAIL DEF component {name} ({master}) is not a top cell instance of the layout"
        )
        failures.append(f"DEF component {name}")

die_box = top.bbox()
net_rings = {}
for net, items in pads.items():
    found = [s for _, _, s in items if s is not None]
    ring = max(found, key=lambda s: sum(r.area() for r in s), default=None)
    spans = False
    if ring is not None:
        box = pya.Box()
        for r in ring:
            box += r.bbox()
        spans = (
            box.width() * 4 >= die_box.width() and box.height() * 4 >= die_box.height()
        )
        if spans:
            net_rings[net] = ring
    for inst, name, sel in items:
        label = f"net {net} pad {name} ({inst.cell.name}) at {where(inst)}"
        if sel is None:
            msg = "no top level metal touches the supply pin of the pad"
        elif not spans:
            msg = "the metal from the pad does not reach a core ring"
        elif not same(sel, ring):
            msg = "the metal from the pad does not reach the ring of the net"
        else:
            report.append(f"PASS {label}")
            continue
        report.append(f"FAIL {label}: {msg}")
        failures.append(f"{inst.cell.name} at {where(inst)}")

nets = list(net_rings)
for i, a in enumerate(nets):
    for b in nets[i + 1 :]:
        if same(net_rings[a], net_rings[b]):
            report.append(f"FAIL the rings of {a} and {b} are one metal net")
            failures.append(f"rings of {a} and {b} are shorted")

checked = sum(len(v) for v in pads.values())
with open(os.environ["REPORT"], "w") as f:
    f.write("\n".join(report) + "\n")
with open(os.environ["STATUS"], "w") as f:
    if failures:
        f.write(f"FAIL {len(failures)} pad link errors: {'; '.join(failures)}\n")
    elif checked == 0:
        f.write("PASS 0 no power pads\n")
    else:
        f.write(f"PASS 0 {checked} power pads linked\n")
print("\n".join(report), flush=True)
sys.exit(0)
