{
  mkCheck,
  klayout,
  common,
  name,
  gds,
}:
mkCheck {
  inherit name;
  nativeBuildInputs = [ klayout ];
  script = ''
    ${common.klayoutEnv}
    GDS="${gds}"
    cat > check_gds.py << 'PYEOF'
    import os

    import pya

    layout = pya.Layout()
    layout.read(os.environ["GDS_PATH"])
    errors = []
    if layout.cells() == 0:
        errors.append("no cells")
    if not list(layout.layer_indices()):
        errors.append("no layers")
    tops = [c for c in layout.each_cell() if c.is_top()]
    if not tops:
        errors.append("no top cell")
    if len(tops) > 1:
        errors.append(f"{len(tops)} top cells: " + " ".join(sorted(c.name for c in tops)))
    for tc in tops:
        box = tc.bbox()
        print(f"top cell {tc.name}: {box.width() / 1000:.1f} x {box.height() / 1000:.1f} um")
        if box.width() == 0 or box.height() == 0:
            errors.append(f"top cell {tc.name} has zero area")
    ghosts = sorted(c.name for c in layout.each_cell() if c.is_ghost_cell())
    if ghosts:
        errors.append("undefined cells " + " ".join(ghosts))
    with open("status", "w") as f:
        if errors:
            f.write(f"FAIL {len(errors)} {', '.join(errors)}\n")
        else:
            f.write("PASS 0 GDS structure valid\n")
    PYEOF
    if [ ! -f "$GDS" ]; then
      echo "FAIL 1 GDS file not found" > status
    elif [ "$(stat -c %s "$GDS")" -lt 100 ]; then
      echo "FAIL 1 GDS file too small" > status
    else
      GDS_PATH="$GDS" klayout -b -r check_gds.py 2>&1 | tee report/gds-check.log || {
        S=''${PIPESTATUS[0]}
        echo "FAIL: KLayout exited with status $S"
        exit 1
      }
    fi
  '';
}
