"""Write small layouts for the pad-power-link probes.

For each probe a directory OUT/<name> gets chip.gds, chip.def and chip.v. The die is 800 um wide.
Three Metal2 rings carry the nets VDD, VDDIO and VSS. Each ring is a frame of about a quarter of
the die, and the pads sit next to it.
"""

import os

import pya

out = os.environ["OUT"]
M2 = (36, 0)
LABEL = (36, 10)
OUTLINE = (1, 0)
PADS = {"dvdd": "gf180mcu_fd_io__dvdd", "dvss": "gf180mcu_fd_io__dvss"}
PIN = {"dvdd": "DVDD", "dvss": "DVSS"}


def probe(
    name,
    bridge=False,
    short=False,
    mislink=False,
    wrapper=False,
    empty=False,
    renamed=False,
    no_net=False,
):
    layout = pya.Layout()
    layout.dbu = 0.001
    top = layout.create_cell("chip_top")
    m2 = layout.layer(*M2)

    def box(cell, x0, y0, x1, y1, layer=m2):
        cell.shapes(layer).insert(pya.DBox(x0, y0, x1, y1))

    def frame(x0, y0, x1, y1):
        box(top, x0, y0, x1, y0 + 10)
        box(top, x0, y1 - 10, x1, y1)
        box(top, x0, y0, x0 + 10, y1)
        box(top, x1 - 10, y0, x1, y1)

    box(top, 0, 0, 800, 800, layout.layer(*OUTLINE))
    cells = {}
    for kind, master in PADS.items():
        cell = layout.create_cell(master + "$1" if renamed else master)
        box(cell, 0, 0, 100, 100, layout.layer(1, 1))
        box(cell, *((0, 40, 100, 60) if kind == "dvdd" else (40, 0, 60, 100)))
        cell.shapes(layout.layer(*LABEL)).insert(pya.DText(PIN[kind], 50, 50))
        cells[kind] = cell

    frame(100, 100, 340, 340)
    frame(480, 100, 700, 320)
    frame(100, 480, 320, 700)

    # kind, net and lower left corner of each pad
    pads = [
        ("dvdd", "VDD", 0, 150),
        ("dvdd", "VDD", 0, 250),
        ("dvdd", "VDDIO", 700, 150),
        ("dvdd", "VDDIO", 700, 250),
        ("dvss", "VSS", 150, 700),
        ("dvss", "VSS", 250, 700),
    ]
    if mislink:
        pads[2] = ("dvdd", "VDD", 700, 150)
    if bridge:
        # The second pad of ring A moves away from the ring. Only a bar to the first pad is left.
        pads[1] = ("dvdd", "VDD", 0, 360)
        box(top, 40, 190, 50, 420)
    if short:
        box(top, 330, 200, 490, 210)
    if empty:
        pads = []
    holder = top
    if wrapper:
        holder = layout.create_cell("pad_ring")
        top.insert(pya.DCellInstArray(holder.cell_index(), pya.DTrans()))
    for kind, _, x, y in pads:
        holder.insert(
            pya.DCellInstArray(cells[kind].cell_index(), pya.DTrans(float(x), float(y)))
        )

    os.makedirs(f"{out}/{name}")
    layout.write(f"{out}/{name}/chip.gds")
    with open(f"{out}/{name}/chip.def", "w") as f:
        f.write("VERSION 5.8 ;\nUNITS DISTANCE MICRONS 1000 ;\nDESIGN chip_top ;\n")
        f.write(f"COMPONENTS {len(pads)} ;\n")
        for i, (kind, _, x, y) in enumerate(pads):
            f.write(
                f"    - pad_{i} {PADS[kind]} + FIXED ( {x * 1000} {y * 1000} ) N ;\n"
            )
        f.write("END COMPONENTS\nEND DESIGN\n")
    with open(f"{out}/{name}/chip.v", "w") as f:
        f.write("module chip_top ();\n")
        for i, (kind, net, _, _) in enumerate(pads):
            pin = PIN[kind]
            if no_net and i == 0:
                net = ""
            other = ".DVSS(VSS)" if kind == "dvdd" else ".DVDD(VDD)"
            f.write(f" {PADS[kind]} pad_{i} (.{pin}({net}),\n    {other});\n")
        f.write("endmodule\n")


probe("good")
probe("mislink", mislink=True)
probe("short", short=True)
probe("bridge", bridge=True)
probe("wrapper", wrapper=True)
probe("empty", empty=True)
probe("renamed", renamed=True)
probe("nonet", no_net=True)
