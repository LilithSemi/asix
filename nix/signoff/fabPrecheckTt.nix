# The precheck program of Tiny Tapeout, run on the final GDS of a tile. The program reads the
# info.yaml of the project and the GDS, the abstract LEF and the powered netlist that sit next to it.
# Nixpkgs has no yowasp-yosys, thus the Verilog syntax check uses the yosys of nixpkgs.
{
  lib,
  mkCheck,
  klayout,
  magic-vlsi,
  yosys,
  python3,
}:
{
  name,
  pdk,
  precheck,
  gds,
  lef,
  netlist,
  topCell,
  tiles,
}:
let
  py = python3.withPackages (ps: [
    ps.klayout
    ps.pyyaml
    ps.gdstk
    ps.numpy
  ]);
in
mkCheck {
  inherit name;
  nativeBuildInputs = [
    klayout
    magic-vlsi
    yosys
  ];
  script = ''
    export HOME="$TMPDIR" QT_QPA_PLATFORM=offscreen
    export PDK_ROOT="${pdk}/${dirOf pdk.pdkPath}" PDK="${pdk.variant}"
    cp -r --no-preserve=mode ${precheck.src} tt
    substituteInPlace tt/precheck/precheck.py --replace-fail '"yowasp-yosys"' '"yosys"'
    mkdir -p tt/precheck/reports project/gds
    cat > project/info.yaml << EOF2
    project:
      top_module: ${topCell}
      tiles: ${tiles}
      analog_pins: 0
    EOF2
    cp ${gds} project/gds/${topCell}.gds
    cp ${lef} project/gds/${topCell}.lef
    cp ${netlist} project/gds/${topCell}.v
    RC=0
    cd tt/precheck
    ${py}/bin/python3 precheck.py --gds "$OLDPWD/project/gds/${topCell}.gds" --tech ${pdk.variant} \
      > "$OLDPWD/report/precheck.log" 2>&1 || RC=$?
    cd "$OLDPWD"
    cp tt/precheck/reports/* report/ 2>/dev/null || true
    if [ ! -f report/results.md ]; then
      tail -20 report/precheck.log
      echo "FAIL: the precheck program crashed"
      exit 1
    fi
    FAILS=$(grep -c '| ❌ Fail' report/results.md || true)
    if [ "$FAILS" = 0 ] && [ "$RC" = 0 ]; then
      echo "PASS 0 fab precheck passed" > status
    elif [ "$FAILS" = 0 ]; then
      tail -20 report/precheck.log
      echo "FAIL 0 the precheck program crashed with exit code $RC" > status
      cat status
      exit 1
    else
      FIRST=$(grep -m1 '| ❌ Fail' report/results.md | sed 's/^| //; s/ | ❌.*//')
      echo "FAIL $FAILS $FIRST" > status
    fi
  '';
}
