"""Write a SPICE netlist for the KLayout LVS schematic.

Usage: verilog_to_spice.py OUT.spice TOP "CDL1 CDL2 ..." VERILOG...

The Verilog files hold the powered netlists of the top cell and the macros.
The CDL files hold the library cells. Fill, tap and endcap cells are dropped.
Only library cells that the design uses are copied.
"""

import re
import sys

DROP = re.compile(r"__(fill|filltie|endcap|tap|tapvpwrvgnd)(_|$)")
LAYOUT_HINT = re.compile(r"\s\$[A-Za-z]+=.*$")


def logical_lines(path):
    out = []
    with open(path) as f:
        for raw in f:
            line = LAYOUT_HINT.sub("", raw.rstrip("\n"))
            if line.startswith("+") and out:
                out[-1] += " " + line[1:].strip()
            else:
                out.append(line)
    return out


def read_cdl(paths):
    cells = {}
    for path in paths:
        name = None
        for line in logical_lines(path):
            low = line.lower()
            if low.startswith(".subckt"):
                words = line.split()
                name = words[1]
                cells[name] = {
                    "pins": [w for w in words[2:] if "=" not in w],
                    "lines": [line],
                }
            elif name is not None:
                cells[name]["lines"].append(line)
                if low.startswith(".ends"):
                    name = None
    for cell in cells.values():
        refs = set()
        for line in cell["lines"][1:]:
            if line[:1] in "Xx":
                words = [w for w in line.split() if "=" not in w and w != "/"]
                refs.add(words[-1])
        cell["refs"] = refs
    return cells


def strip_comments(text):
    text = re.sub(r"/\*.*?\*/", " ", text, flags=re.S)
    return re.sub(r"//[^\n]*", " ", text)


def expand(name, rng):
    if rng is None:
        return [name]
    msb, lsb = int(rng[0]), int(rng[1])
    step = -1 if msb >= lsb else 1
    return [f"{name}[{i}]" for i in range(msb, lsb + step, step)]


def parse_modules(paths):
    modules = {}
    for path in paths:
        with open(path) as f:
            text = strip_comments(f.read())
        if "\\" in text:
            sys.exit(f"FAIL: {path} has escaped identifiers")
        for m in re.finditer(
            r"\bmodule\s+(\w+)\s*\((.*?)\)\s*;(.*?)\bendmodule", text, re.S
        ):
            name, header, body = m.groups()
            order = [p.strip() for p in header.split(",") if p.strip()]
            ranges = {}
            insts = []
            for stmt in body.split(";"):
                stmt = " ".join(stmt.split())
                decl = re.match(
                    r"(input|output|inout|wire)\s*(\[(\d+):(\d+)\])?\s*(.*)$", stmt
                )
                if decl:
                    rng = decl.group(3, 4) if decl.group(2) else None
                    for n in decl.group(5).split(","):
                        ranges[n.strip()] = rng
                    continue
                if stmt.startswith("assign"):
                    sys.exit(f"FAIL: {name} has an assign statement")
                inst = re.match(r"(\w+)\s+(\w+)\s*\((.*)\)$", stmt)
                if inst:
                    insts.append(
                        (inst.group(1), inst.group(2), parse_ports(inst.group(3)))
                    )
            pins = []
            for p in order:
                pins += expand(p, ranges.get(p))
            modules[name] = {"pins": pins, "insts": insts}
    return modules


def parse_ports(text):
    ports = {}
    pos = 0
    while True:
        m = re.compile(r"\s*,?\s*\.(\w+)\s*\(").match(text, pos)
        if not m:
            break
        depth = 1
        i = m.end()
        while depth:
            depth += {"(": 1, ")": -1}.get(text[i], 0)
            i += 1
        expr = text[m.end() : i - 1].strip()
        if expr.startswith("{"):
            ports[m.group(1)] = [e.strip() for e in expr[1:-1].split(",")]
        elif expr:
            ports[m.group(1)] = expr
        else:
            ports[m.group(1)] = None
        pos = i
    return ports


def main():
    out_path, top, cdl_paths = sys.argv[1], sys.argv[2], sys.argv[3].split()
    modules = parse_modules(sys.argv[4:])
    if top not in modules:
        sys.exit(f"FAIL: top module {top} not found")
    cdl = read_cdl(cdl_paths)
    order = {n: m["pins"] for n, m in modules.items()}
    order.update({n: c["pins"] for n, c in cdl.items() if n not in modules})

    used = set()
    lines = []
    counter = [0]
    for name, mod in sorted(modules.items(), key=lambda kv: kv[0] == top):
        lines.append(f".SUBCKT {name} {' '.join(mod['pins'])}")
        for cell, inst, ports in mod["insts"]:
            if DROP.search(cell):
                continue
            if cell not in order:
                sys.exit(f"FAIL: {cell} ({inst}) has no CDL or module definition")
            used.add(cell)
            nets = []
            for pin in order[cell]:
                base, _, idx = pin.partition("[")
                expr = ports.get(base, ports.get(pin))
                if expr is None:
                    counter[0] += 1
                    nets.append(f"_nc{counter[0]}")
                elif isinstance(expr, list):
                    nets.append(expr[len(expr) - 1 - int(idx.rstrip("]"))])
                elif idx and "[" not in expr:
                    nets.append(f"{expr}[{idx}")
                else:
                    nets.append(expr)
            lines.append(f"X{inst} {' '.join(nets)} {cell}")
        lines.append(".ENDS")

    todo = [c for c in used if c not in modules]
    keep = set()
    while todo:
        c = todo.pop()
        if c in keep:
            continue
        keep.add(c)
        todo += [r for r in cdl[c]["refs"] if r in cdl]
    with open(out_path, "w") as f:
        for name in sorted(keep):
            f.write("\n".join(cdl[name]["lines"]) + "\n")
        f.write("\n".join(lines) + "\n")


main()
