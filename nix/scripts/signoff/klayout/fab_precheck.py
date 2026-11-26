"""Check the final GDS against the fab rules.

Environment variables:
  GDS_PATH     - GDS to check
  TOP_CELL     - expected name of the single top cell
  DIE_W_UM     - die width in um, or block width for a block fab
  DIE_H_UM     - die height in um, or block height for a block fab
  FAB_JSON     - fab rules as JSON. A die fab has dbu, forbiddenLayers, sealRingLayer
                 (or sealRing) and idCells. A block fab has dbu, boundaryLayer,
                 topCellPattern and block with w, h, powerPins and forbiddenLayers.
  TEMPLATE_DEF - DEF template of the block, for a block fab
  LAYER_MAP    - KLayout LEF/DEF layer map of the PDK, for a block fab
  LVS_OK       - 1 when the LVS rule of the fab is met, empty when not
  LVS_LINE     - text of the LVS result
  STATUS       - path of the status file to write
  REPORT       - path of the report file to write
"""

import fnmatch
import json
import os
import re
import sys

import pya

gds_path = os.environ["GDS_PATH"]
top_name = os.environ["TOP_CELL"]
die_w = float(os.environ["DIE_W_UM"])
die_h = float(os.environ["DIE_H_UM"])
fab = json.loads(os.environ["FAB_JSON"])
lvs_ok = os.environ["LVS_OK"] == "1"
lvs_line = os.environ["LVS_LINE"]

layout = pya.Layout()
layout.read(gds_path)
dbu = layout.dbu

# Each entry is one failed rule
failures = []
report = []


def check(ok, passed, failed):
    if ok:
        report.append(f"PASS {passed}")
    else:
        report.append(f"FAIL {failed}")
        failures.append(failed)


def check_forbidden(top, layers):
    for lay in layers:
        li = layout.find_layer(lay["layer"], lay["datatype"])
        used = li is not None and not top.bbox_per_layer(li).empty()
        check(
            not used,
            f"no shapes on {lay['name']} {lay['layer']}/{lay['datatype']}",
            f"shapes on forbidden layer {lay['name']} {lay['layer']}/{lay['datatype']}",
        )


def check_zero_area(top):
    # A polygon without area breaks the mask data of the fab
    zero = 0
    for li in layout.layer_indexes():
        region = pya.Region(top.begin_shapes_rec(li))
        region.merged_semantics = False
        zero += region.with_area(0, 1, False).count()
    check(zero == 0, "no zero area polygons", f"{zero} polygons without area")


def read_layer_map(path):
    """Return ({layer name: [(layer, datatype)]} for pins, same for labels) from a KLayout map."""
    pins = {}
    labels = {}
    for line in open(path):
        parts = line.split()
        if len(parts) != 4 or parts[0].startswith("#"):
            continue
        name, purposes, gds_layer, gds_type = parts
        key = (int(gds_layer), int(gds_type))
        kinds = purposes.split(",")
        if name == "NAME":
            for kind in kinds:
                if kind.endswith("/LABEL"):
                    labels.setdefault(kind[: -len("/LABEL")], []).append(key)
        elif (
            "PIN" in kinds or "LEFPIN" in kinds or "ALL" in kinds
        ) and "NET" not in kinds:
            pins.setdefault(name, []).append(key)
    return pins, labels


def read_def_pins(path):
    """Return ([(pin name, layer name, box in dbu)], [names of pins in a form not read]) for a DEF."""
    text = open(path).read()
    units = re.search(r"UNITS DISTANCE MICRONS (\d+)", text)
    section = re.search(r"^PINS \d+ ;(.*?)^END PINS", text, re.S | re.M)
    if units is None or section is None:
        print(f"template DEF {path} has no UNITS DISTANCE MICRONS or no PINS section")
        sys.exit(1)
    scale = 1 / (int(units.group(1)) * dbu)
    section = section.group(1)
    orient = {
        "N": "r0",
        "W": "r90",
        "S": "r180",
        "E": "r270",
        "FN": "m90",
        "FW": "m45",
        "FS": "m0",
        "FE": "m135",
    }
    out = []
    unread = []
    place_re = r"\+ (?:PLACED|FIXED|COVER) \( (-?\d+) (-?\d+) \) (\S+)"
    rect_re = r"\+ LAYER (\S+) \( (-?\d+) (-?\d+) \) \( (-?\d+) (-?\d+) \)"
    for item in re.split(r"^\s*- ", section, flags=re.M)[1:]:
        name = item.split()[0]
        places = re.findall(place_re, item)
        rects = re.findall(rect_re, item)
        if len(places) != 1 or not rects or len(rects) != item.count("+ LAYER "):
            unread.append(name)
            continue
        x, y, direction = places[0]
        if direction not in orient:
            print(f"template DEF pin {name} has the unknown orientation {direction}")
            sys.exit(1)
        trans = pya.Trans.from_s(f"{orient[direction]} {x},{y}")
        for lay, x0, y0, x1, y1 in rects:
            rect = trans * pya.Box(int(x0), int(y0), int(x1), int(y1))
            out.append(
                (
                    name,
                    lay,
                    pya.Box(
                        round(rect.left * scale),
                        round(rect.bottom * scale),
                        round(rect.right * scale),
                        round(rect.top * scale),
                    ),
                )
            )
    return out, unread


def pin_shapes(top, keys, depth=None):
    """Return the pin boxes and the texts on layers (layer, datatype) as (region, [(string, point)]).

    With depth 0 only the shapes of the top cell count."""
    region = pya.Region()
    texts = []
    for key in keys:
        li = layout.find_layer(*key)
        if li is None:
            continue
        it = top.begin_shapes_rec(li)
        if depth is not None:
            it.max_depth = depth
        while not it.at_end():
            shape = it.shape()
            if shape.is_text():
                pos = it.trans() * pya.Point(shape.text.x, shape.text.y)
                texts.append((shape.text.string, pos))
            else:
                region.insert(it.trans() * shape.polygon)
            it.next()
    return region, texts


def check_block(top):
    block = fab["block"]
    want = pya.Box(0, 0, round(die_w / dbu), round(die_h / dbu))
    box = top.bbox()
    check(
        abs(dbu - fab["dbu"]) < 1e-12,
        f"dbu {dbu}",
        f"dbu is {dbu}, expected {fab['dbu']}",
    )
    check(
        box == want,
        f"top cell box is the block {die_w} x {die_h} um at 0,0",
        f"top cell box is {box.to_dtype(dbu)}, expected the block {die_w} x {die_h} um at 0,0",
    )

    bnd = fab["boundaryLayer"]
    li = layout.find_layer(bnd["layer"], bnd["datatype"])
    covers = li is not None and any(s.bbox() == want for s in top.shapes(li).each())
    check(
        covers,
        f"boundary shape on {bnd['layer']}/{bnd['datatype']} covers the block",
        f"no boundary shape on {bnd['layer']}/{bnd['datatype']} covers the block {die_w} x {die_h} um",
    )

    pin_map, label_map = read_layer_map(os.environ["LAYER_MAP"])
    pins, unread = read_def_pins(os.environ["TEMPLATE_DEF"])
    missing = [
        f"template pin {name} is in a DEF form that the check does not read"
        for name in unread
    ]
    by_layer = {}
    used = set()
    for name, lay, rect in pins:
        if lay not in by_layer:
            pin_keys = pin_map.get(lay, [])
            region, texts = pin_shapes(top, pin_keys)
            texts = texts + pin_shapes(top, label_map.get(lay, []))[1]
            by_layer[lay] = (region, texts, bool(pin_keys))
        region, texts, have_map = by_layer[lay]
        if not have_map:
            missing.append(
                f"template pin {name} has no pin layer for {lay} in the layer map"
            )
            continue
        if region.is_empty():
            used.add("labels")
        else:
            used.add("pin shapes")
            if not (pya.Region(rect) - region).is_empty():
                missing.append(
                    f"template pin {name} has no pin shape at {rect.to_dtype(dbu)} on {lay}"
                )
                continue
        if not any(s == name and rect.contains(p) for s, p in texts):
            missing.append(
                f"template pin {name} has no label at {rect.to_dtype(dbu)} on {lay}"
            )
    count = len({p[0] for p in pins} | set(unread))
    check(
        not missing,
        f"{count} template pins at the template position and layer ({' and '.join(sorted(used))})",
        "; ".join(missing),
    )

    power = block["powerPins"]
    lay = power["layer"]
    min_w = round(power["minWidthUm"] / dbu)
    region = pin_shapes(top, pin_map.get(lay, []), 0)[0].merged()
    keys = pin_map.get(lay, []) + label_map.get(lay, [])
    texts = pin_shapes(top, keys, 0)[1]
    for net in (power["power"], power["ground"]):
        shapes = [
            poly.bbox()
            for s, p in texts
            if s == net
            for poly in region.each()
            if poly.inside(p)
        ]
        narrow = [b for b in shapes if min(b.width(), b.height()) < min_w]
        if narrow:
            failed = (
                f"power pin {net} on {lay} is narrower than {power['minWidthUm']} um at "
                + ", ".join(sorted({str(b.to_dtype(dbu)) for b in narrow}))
            )
        else:
            failed = f"no labelled pin shape for {net} on {lay}"
        check(
            bool(shapes) and not narrow,
            f"power pin {net} on {lay} is at least {power['minWidthUm']} um wide",
            failed,
        )

    check_forbidden(top, block["forbiddenLayers"])
    check_zero_area(top)


tops = layout.top_cells()
if "block" in fab:
    pattern = fab["topCellPattern"]
    check(
        len(tops) == 1 and fnmatch.fnmatchcase(tops[0].name, pattern),
        f"one top cell {tops[0].name} matching {pattern}" if tops else "",
        f"top cells are [{' '.join(c.name for c in tops)}], expected one matching {pattern}",
    )
    if len(tops) == 1:
        check_block(tops[0])
else:
    check(
        len(tops) == 1 and tops[0].name == top_name,
        f"one top cell {top_name}",
        f"top cells are [{' '.join(c.name for c in tops)}], expected only {top_name}",
    )
    top = layout.cell(top_name)
    if top is None:
        check(False, "", f"no cell {top_name}")
    else:
        check(
            abs(dbu - fab["dbu"]) < 1e-12,
            f"dbu {dbu}",
            f"dbu is {dbu}, expected {fab['dbu']}",
        )
        box = top.bbox()
        check(
            (box.left, box.bottom) == (0, 0),
            "origin at 0,0",
            f"origin is {box.left * dbu},{box.bottom * dbu}, expected 0,0",
        )
        want = (round(die_w / dbu), round(die_h / dbu))
        check(
            (box.width(), box.height()) == want,
            f"size {die_w} x {die_h} um",
            f"size is {box.width() * dbu} x {box.height() * dbu} um, expected {die_w} x {die_h} um",
        )

        check_forbidden(top, fab.get("forbiddenLayers", []))

        ring = fab.get("sealRingLayer") or fab.get("sealRing")
        if ring:
            li = layout.find_layer(ring["layer"], ring["datatype"])
            used = li is not None and not top.bbox_per_layer(li).empty()
            check(
                used,
                f"seal ring on {ring['layer']}/{ring['datatype']}",
                f"no seal ring shapes on {ring['layer']}/{ring['datatype']}",
            )

        for spec in fab.get("idCells", []):
            name = spec["name"]
            cell = layout.cell(name)
            if cell is None:
                check(False, "", f"ID cell {name} is missing")
                continue
            insts = [i.child_inst() for i in cell.each_parent_inst()]
            if len(insts) != 1 or insts[0].parent_cell.name != top_name:
                check(
                    False,
                    "",
                    f"ID cell {name} needs one instance in {top_name}, has {len(insts)}",
                )
                continue
            rot = (spec["rotation"] // 90) % 4
            placed = pya.Trans(rot, False, 0, 0) * pya.Box(
                0, 0, round(spec["w"] / dbu), round(spec["h"] / dbu)
            )
            gap_x = round(spec["x"] / dbu)
            gap_y = round(spec["y"] / dbu)
            if spec["anchor"] == "bl":
                left, bottom = gap_x, gap_y
            else:
                left = want[0] - gap_x - placed.width()
                bottom = want[1] - gap_y - placed.height()
            expected = pya.Box(
                left, bottom, left + placed.width(), bottom + placed.height()
            )
            check(
                insts[0].bbox() == expected,
                f"ID cell {name} at {expected}",
                f"ID cell {name} is at {insts[0].bbox()}, expected {expected}",
            )

        check_zero_area(top)

check(lvs_ok, lvs_line, lvs_line)

with open(os.environ["REPORT"], "w") as f:
    f.write("\n".join(report) + "\n")
with open(os.environ["STATUS"], "w") as f:
    if failures:
        f.write(f"FAIL {len(failures)} {'; '.join(failures)}\n")
    else:
        f.write(f"PASS 0 fab rules met ({len(report)} checks)\n")
print("\n".join(report), flush=True)
sys.exit(0)
