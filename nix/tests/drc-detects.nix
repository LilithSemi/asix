# Runs the real DRC nodes on a GDS with a width violation and on a clean GDS.
{
  callPackage,
  runCommand,
  klayout,
  asix,
  gf180mcu-pdk,
  sky130-pdk,
}:
let
  probe =
    {
      name,
      boxes,
      layer ? "34, 0",
    }:
    runCommand "drc-probe-${name}.gds" { nativeBuildInputs = [ klayout ]; } ''
      cat > probe.py << 'EOF2'
      import pya

      layout = pya.Layout()
      layout.dbu = 0.001
      top = layout.create_cell("drc_probe")
      metal1 = layout.layer(${layer})
      for x0, y0, x1, y1 in [${boxes}]:
          top.shapes(metal1).insert(pya.DBox(x0, y0, x1, y1))
      layout.write("out.gds")
      EOF2
      QT_QPA_PLATFORM=offscreen klayout -b -r probe.py
      cp out.gds $out
    '';
  nodesFor =
    pdk: gds:
    callPackage ../signoff/drcKlayout.nix
      {
        inherit (asix) mkCheck;
        common = callPackage ../signoff/common.nix { };
      }
      {
        name = "probe";
        inherit pdk;
        topCell = "drc_probe";
        inherit gds;
      };
  magicFor =
    gds:
    callPackage ../signoff/drcMagic.nix { inherit (asix) mkCheck; } {
      name = "probe-magic";
      pdk = gf180mcu-pdk;
      topCell = "drc_probe";
      inherit gds;
    };
  badGds = probe {
    name = "bad";
    boxes = "(0, 0, 0.05, 5)";
  };
  goodGds = probe {
    name = "good";
    boxes = "(0, 0, 1, 5)";
  };
  farGds = probe {
    name = "far";
    boxes = "(10, 10, 11, 15), (12, 10, 12.05, 15), (200, 200, 201, 205)";
  };
  skyBadGds = probe {
    name = "sky-bad";
    boxes = "(0, 0, 0.05, 5)";
    layer = "68, 20";
  };
  skyGoodGds = probe {
    name = "sky-good";
    boxes = "(0, 0, 1, 5)";
    layer = "68, 20";
  };
  ghostGds = runCommand "ghost-probe.gds" { nativeBuildInputs = [ klayout ]; } ''
    cat > ghost.py << 'EOF2'
    import pya

    layout = pya.Layout()
    layout.dbu = 0.001
    top = layout.create_cell("drc_probe")
    top.shapes(layout.layer(34, 0)).insert(pya.DBox(0, 0, 1, 5))
    missing = layout.create_cell("missing_macro")
    top.insert(pya.CellInstArray(missing.cell_index(), pya.Trans()))
    missing.ghost_cell = True
    layout.write("out.gds")
    EOF2
    QT_QPA_PLATFORM=offscreen klayout -b -r ghost.py
    cp out.gds $out
  '';
  gdsCheckFor =
    gds:
    callPackage ../signoff/gdsCheck.nix {
      inherit (asix) mkCheck;
      common = callPackage ../signoff/common.nix { };
      name = "probe-gds-check";
      inherit gds;
    };
  bad = nodesFor gf180mcu-pdk badGds;
  skyBad = nodesFor sky130-pdk skyBadGds;
  good = nodesFor gf180mcu-pdk goodGds;
  skyGood = nodesFor sky130-pdk skyGoodGds;
in
runCommand "asix-drc-detects" { } ''
  expect() {
    if [ "$(head -c4 $2/status)" != "$1" ]; then
      echo "expected $1 from $2: $(cat $2/status)" >&2
      exit 1
    fi
  }
  expect FAIL ${skyBad."drc-klayout-deck"}
  expect FAIL ${bad."drc-klayout-metal1"}
  expect PASS ${skyGood."drc-klayout-deck"}
  expect PASS ${good."drc-klayout-metal1"}
  expect FAIL ${magicFor badGds}
  expect PASS ${magicFor goodGds}
  expect FAIL ${magicFor farGds}
  expect PASS ${gdsCheckFor goodGds}
  expect FAIL ${gdsCheckFor ghostGds}
  touch $out
''
