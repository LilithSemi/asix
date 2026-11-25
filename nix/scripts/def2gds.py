"""Convert a DEF file to GDS, merging with cell and macro GDS libraries.

Environment variables:
  CELL_GDS_DIR  - directory containing PDK standard cell GDS files
  MACRO_GDS_DIR - directory containing macro GDS files (optional)
  MACRO_LEF_DIR - directory containing macro LEF files (optional)
  LEF_DIR       - directory containing LEF files for cell/macro definitions
  IO_DIR        - PDK I/O cell library with lef/ and gds/ (optional)
  SRAM_DIR      - PDK SRAM macro library with lef/ and gds/ (optional)
  TECH_LEF      - path to tech LEF file
  DEF_FILE      - path to routed DEF file
  OUT_GDS       - output GDS path
  LAYER_MAP     - path to KLayout LEF/DEF layer map file (optional)
  VIA_PREFIX    - name prefix of the via cells that the DEF reader creates (optional)
"""

import glob
import os
import re
import sys

import pya

cell_gds_dir = os.environ["CELL_GDS_DIR"]
macro_gds_dir = os.environ.get("MACRO_GDS_DIR", "")
macro_lef_dir = os.environ.get("MACRO_LEF_DIR", "")
lef_dir = os.environ.get("LEF_DIR", "")
tech_lef = os.environ.get("TECH_LEF", "")
def_file = os.environ["DEF_FILE"]
out_gds = os.environ["OUT_GDS"]
layer_map = os.environ.get("LAYER_MAP", "")
hard_lib_dirs = [
    d for d in (os.environ.get("IO_DIR", ""), os.environ.get("SRAM_DIR", "")) if d
]

layout = pya.Layout()

# Collect standard cell and tech LEF files for the DEF reader
lef_files = []
if tech_lef and os.path.exists(tech_lef):
    lef_files.append(tech_lef)
if lef_dir and os.path.isdir(lef_dir):
    for lef in sorted(glob.glob(os.path.join(lef_dir, "*.lef"))):
        if "tech" not in os.path.basename(lef).lower():
            lef_files.append(lef)

# Read macro LEFs first so their MACRO definitions are in the
# layout database before the DEF reader tries to resolve them.
macro_lef_files = []
if macro_lef_dir and os.path.isdir(macro_lef_dir):
    macro_lef_files = sorted(glob.glob(os.path.join(macro_lef_dir, "*.lef")))
    for lef in macro_lef_files:
        lef_files.append(lef)
    print(f"Including {len(macro_lef_files)} macro LEF files from {macro_lef_dir}")
for d in hard_lib_dirs:
    hard_lefs = sorted(glob.glob(os.path.join(d, "lef", "*.lef")))
    macro_lef_files += hard_lefs
    lef_files += hard_lefs

# Read all LEFs first, then read DEF referencing them
opts = pya.LoadLayoutOptions()
lefdef = opts.lefdef_config
lefdef.read_lef_with_def = True
lefdef.lef_files = lef_files
if os.environ.get("VIA_PREFIX"):
    lefdef.via_cellname_prefix = os.environ["VIA_PREFIX"]
if layer_map and os.path.exists(layer_map):
    lefdef.map_file = layer_map
    print(f"Using layer map: {layer_map}")
print(f"Reading DEF with {len(lef_files)} LEF files")
print(f"  Tech LEF: {tech_lef}")

# Pre-populate macro cell definitions before the DEF reader processes COMPONENTS.
if macro_lef_files:
    lef_opts = pya.LoadLayoutOptions()
    lef_lefdef = lef_opts.lefdef_config
    if tech_lef and os.path.exists(tech_lef):
        lef_lefdef.read_lef_with_def = True
        lef_lefdef.lef_files = [tech_lef]
    if layer_map and os.path.exists(layer_map):
        lef_lefdef.map_file = layer_map
    for lef in macro_lef_files:
        print(f"  Pre-reading macro LEF: {os.path.basename(lef)}")
        layout.read(lef, lef_opts)

print(f"Reading DEF: {def_file}")
known_cells = {c.name for c in layout.each_cell()}
layout.read(def_file, opts)

top_cells = [c.name for c in layout.top_cells() if c.name not in known_cells]
if len(top_cells) != 1:
    print(f"Expected one top cell after DEF read, found: {top_cells}")
    sys.exit(1)
def_top = top_cells[0]
used_cells = {layout.cell(i).name for i in layout.cell(def_top).each_child_cell()}

# Replace LEF abstract cells with full GDS geometry
gds_opts = pya.LoadLayoutOptions()
gds_opts.cell_conflict_resolution = (
    pya.LoadLayoutOptions.CellConflictResolution.OverwriteCell
)

gds_files = sorted(glob.glob(os.path.join(cell_gds_dir, "*.gds")))
print(f"Reading {len(gds_files)} cell GDS files from {cell_gds_dir}")
for gds in gds_files:
    layout.read(gds, gds_opts)

# Read macro GDS files
if macro_gds_dir and os.path.isdir(macro_gds_dir):
    macro_files = sorted(glob.glob(os.path.join(macro_gds_dir, "*.gds")))
    print(f"Reading {len(macro_files)} macro GDS files from {macro_gds_dir}")
    for gds in macro_files:
        layout.read(gds, gds_opts)

# Hard-lib GDS files can share subcell names with different contents.
# Read per-cell files for the placed cells first, then merged library
# files only for directories whose placed cells have no per-cell file.
placed_hard = set()
gds_defined = set()


def read_hard_gds(gds):
    print(f"Reading hard-lib GDS: {gds}")
    layout.read(gds, gds_opts)
    probe = pya.Layout()
    probe.read(gds)
    gds_defined.update(c.name for c in probe.each_cell() if not c.is_ghost_cell())


for d in hard_lib_dirs:
    macro_names = set()
    for lef in glob.glob(os.path.join(d, "lef", "*.lef")):
        with open(lef) as f:
            macro_names.update(re.findall(r"^\s*MACRO\s+(\S+)", f.read(), re.M))
    placed = used_cells & macro_names
    placed_hard |= placed
    loaded = set()
    for name in sorted(placed):
        gds = os.path.join(d, "gds", f"{name}.gds")
        if os.path.isfile(gds):
            read_hard_gds(gds)
            loaded.add(name)
    if placed - loaded:
        for gds in sorted(glob.glob(os.path.join(d, "gds", "*.gds"))):
            base = os.path.basename(gds)[:-4]
            if base in macro_names and base not in placed:
                continue
            if base in loaded:
                continue
            read_hard_gds(gds)

missing = sorted(placed_hard - gds_defined)
if missing:
    print(f"No GDS geometry for placed hard-lib cells: {missing}")
    sys.exit(1)

# Drop cells that are top level only because of the GDS merge.
# prune_cell keeps subcells that the DEF top cell still uses.
stale = [c.cell_index() for c in layout.top_cells() if c.name != def_top]
for index in stale:
    if layout.is_valid_cell_index(index):
        layout.prune_cell(index, -1)

layout.write(out_gds)
print(f"Wrote {out_gds}")
