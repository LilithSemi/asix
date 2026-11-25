"""Check the final GDS against the fab rules.

Environment variables:
  GDS_PATH   - GDS to check
  TOP_CELL   - expected name of the single top cell
  DIE_W_UM   - die width in um
  DIE_H_UM   - die height in um
  FAB_JSON   - fab rules as JSON: dbu, forbiddenLayers, sealRingLayer (or sealRing)
               and idCells
  LVS_OK     - 1 when the LVS rule of the fab is met, empty when not
  LVS_LINE   - text of the LVS result
  STATUS     - path of the status file to write
  REPORT     - path of the report file to write
"""

import json
import os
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


tops = layout.top_cells()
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

    for lay in fab.get("forbiddenLayers", []):
        li = layout.find_layer(lay["layer"], lay["datatype"])
        used = li is not None and not top.bbox_per_layer(li).empty()
        check(
            not used,
            f"no shapes on {lay['name']} {lay['layer']}/{lay['datatype']}",
            f"shapes on forbidden layer {lay['name']} {lay['layer']}/{lay['datatype']}",
        )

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

    # A polygon without area breaks the mask data of the fab
    zero = 0
    for li in layout.layer_indexes():
        region = pya.Region(top.begin_shapes_rec(li))
        region.merged_semantics = False
        zero += region.with_area(0, 1, False).count()
    check(zero == 0, "no zero area polygons", f"{zero} polygons without area")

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
