# Runs the real DRC nodes on a GDS with a width violation and on a clean GDS.
{
  lib,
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
  # layers is a list of [layer, datatype, [boxes]] in Python syntax.
  layerProbe =
    {
      name,
      layers,
    }:
    runCommand "drc-probe-${name}.gds" { nativeBuildInputs = [ klayout ]; } ''
      cat > probe.py << 'EOF2'
      import pya

      layout = pya.Layout()
      layout.dbu = 0.001
      top = layout.create_cell("drc_probe")
      for layer, datatype, boxes in ${layers}:
          idx = layout.layer(layer, datatype)
          for x0, y0, x1, y1 in boxes:
              top.shapes(idx).insert(pya.DBox(x0, y0, x1, y1))
      layout.write("out.gds")
      EOF2
      QT_QPA_PLATFORM=offscreen klayout -b -r probe.py
      cp out.gds $out
    '';
  adFor =
    gds:
    callPackage ../signoff/antennaDensityKlayout.nix
      {
        inherit (asix) mkCheck;
        common = callPackage ../signoff/common.nix { };
      }
      {
        name = "probe";
        pdk = gf180mcu-pdk;
        topCell = "drc_probe";
        inherit gds;
      };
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
  # Poly gate with a long metal1 wire and no diode, and the same gate with a short wire.
  antBadGds = layerProbe {
    name = "ant-bad";
    layers = "[(22, 0, [(0, 0, 2, 2)]), (30, 0, [(0.9, -1, 1.1, 3), (0.9, 3, 1.5, 3.4)]), (33, 0, [(1, 3.1, 1.3, 3.3)]), (34, 0, [(0.9, 3, 1.4, 2000)])]";
  };
  antGoodGds = layerProbe {
    name = "ant-good";
    layers = "[(22, 0, [(0, 0, 2, 2)]), (30, 0, [(0.9, -1, 1.1, 3), (0.9, 3, 1.5, 3.4)]), (33, 0, [(1, 3.1, 1.3, 3.3)]), (34, 0, [(0.9, 3, 1.4, 6)])]";
  };
  # Stripes of 50 percent coverage on every layer the density deck reads, and a layout with one small metal box.
  stripes =
    layer: off:
    "(${toString layer}, 0, ["
    + lib.concatMapStringsSep ", " (
      i: "(${toString (i * 10 + off)}, 0, ${toString (i * 10 + off + 5)}, 100)"
    ) (lib.range 0 9)
    + "])";
  densGoodGds = layerProbe {
    name = "dens-good";
    layers =
      "["
      + lib.concatStringsSep ", " [
        (stripes 22 0)
        (stripes 30 5)
        (stripes 34 0)
        (stripes 36 0)
        (stripes 42 0)
        (stripes 46 0)
        (stripes 81 0)
      ]
      + "]";
  };
  densBadGds = layerProbe {
    name = "dens-bad";
    layers = "[(34, 0, [(0, 0, 10, 10), (990, 990, 1000, 1000)])]";
  };
  # Dummy Metal2 over drawn Metal1 and Metal3, and a dummy 0.5 um from Metal1. The good layout keeps 1.5 um.
  dmOverPrevGds = layerProbe {
    name = "dm-over-prev";
    layers = "[(34, 0, [(0, 0, 4, 4)]), (36, 4, [(1, 1, 3, 3)])]";
  };
  dmOverNextGds = layerProbe {
    name = "dm-over-next";
    layers = "[(42, 0, [(0, 0, 4, 4)]), (36, 4, [(1, 1, 3, 3)])]";
  };
  dmCloseGds = layerProbe {
    name = "dm-close";
    layers = "[(34, 0, [(0, 0, 4, 4)]), (36, 4, [(4.5, 1, 6.5, 3)])]";
  };
  dmGoodGds = layerProbe {
    name = "dm-good";
    layers = "[(34, 0, [(0, 0, 4, 4)]), (42, 0, [(0, 10, 4, 14)]), (36, 4, [(5.5, 1, 7.5, 3), (5.5, 5, 7.5, 7)])]";
  };
  dmSpaceGds = layerProbe {
    name = "dm-space";
    layers = "[(36, 4, [(0, 0, 2, 2), (3, 0, 5, 2)])]";
  };
  # Two dummies 0.7 um apart in x and in y, 0.99 um corner to corner. A projection metric passes them.
  dmCornerGds = layerProbe {
    name = "dm-corner";
    layers = "[(36, 4, [(0, 0, 2, 2), (2.7, 2.7, 4.7, 4.7)])]";
  };
  # A design box inside the seal ring margin of a 400 um die.
  sealIntrudeGds = layerProbe {
    name = "seal-intrude";
    layers = "[(34, 0, [(0, 0, 100, 100)])]";
  };
  sealFitGds = layerProbe {
    name = "seal-fit";
    layers = "[(34, 0, [(100, 100, 300, 300)])]";
  };
  sealRingRun =
    gds: dieUm:
    runCommand "seal-ring-probe" { nativeBuildInputs = [ klayout ]; } ''
      cp ${gds} in.gds
      chmod u+w in.gds
      set +e
      GDS_FILE=in.gds TOP_CELL=drc_probe DIE_W_UM=${dieUm} DIE_H_UM=${dieUm} \
        SEAL_MARGIN_UM=${toString gf180mcu-pdk.sealRingMarginUm} \
        SEAL_PYMACROS=${gf180mcu-pdk}/${gf180mcu-pdk.pdkPath}/${gf180mcu-pdk.tech.klayoutSealRing} \
        SEAL_MODULE=${gf180mcu-pdk.sealRingPcell.module} \
        SEAL_LIBRARY=${gf180mcu-pdk.sealRingPcell.library} \
        SEAL_CELL=${gf180mcu-pdk.sealRingPcell.cell} \
        SEAL_PARAMS='${builtins.toJSON gf180mcu-pdk.sealRingOptions}' \
        QT_QPA_PLATFORM=offscreen klayout -b -r ${../scripts/seal_ring.py} > log 2>&1
      echo $? > $out
      cat log >> $out
    '';
  stampRun =
    {
      gds,
      top ? "drc_probe",
    }:
    runCommand "stamp-probe" { nativeBuildInputs = [ klayout ]; } ''
      cp ${gds} in.gds
      chmod u+w in.gds
      set +e
      GDS_FILE=in.gds TOP_CELL=${top} STAMP_TEXT=/nix/store/probe-stamp \
        QT_QPA_PLATFORM=offscreen klayout -b -r ${../scripts/stamp_text.py} > log 2>&1
      echo $? > $out
      cat log >> $out
    '';
  stampFitGds = layerProbe {
    name = "stamp-fit";
    layers = "[(34, 0, [(0, 0, 400, 400)])]";
  };
  stampSmallGds = layerProbe {
    name = "stamp-small";
    layers = "[(34, 0, [(0, 0, 100, 100)])]";
  };
  twoTopsGds = runCommand "two-tops-probe.gds" { nativeBuildInputs = [ klayout ]; } ''
    cat > tops.py << 'EOF2'
    import pya

    layout = pya.Layout()
    layout.dbu = 0.001
    top = layout.create_cell("drc_probe")
    top.shapes(layout.layer(34, 0)).insert(pya.DBox(0, 0, 1, 5))
    orphan = layout.create_cell("orphan")
    orphan.shapes(layout.layer(34, 0)).insert(pya.DBox(10, 0, 11, 5))
    layout.write("out.gds")
    EOF2
    QT_QPA_PLATFORM=offscreen klayout -b -r tops.py
    cp out.gds $out
  '';
  emptyTopGds = runCommand "empty-top-probe.gds" { nativeBuildInputs = [ klayout ]; } ''
    cat > empty.py << 'EOF2'
    import pya

    layout = pya.Layout()
    layout.dbu = 0.001
    top = layout.create_cell("drc_probe")
    top.shapes(layout.layer(34, 0)).insert(pya.DBox(0, 0, 1, 5))
    layout.create_cell("fill_pattern")
    layout.write("out.gds")
    EOF2
    QT_QPA_PLATFORM=offscreen klayout -b -r empty.py
    cp out.gds $out
  '';
  pruneFor =
    gds:
    runCommand "pruned-probe.gds" { nativeBuildInputs = [ klayout ]; } ''
      cp ${gds} in.gds
      chmod u+w in.gds
      GDS_FILE=in.gds TOP_CELL=drc_probe QT_QPA_PLATFORM=offscreen klayout -b -r ${../scripts/prune_top_cells.py}
      cp in.gds $out
    '';
  dmFor = gds: (nodesFor gf180mcu-pdk gds)."drc-klayout-dummy-metal";
  antBad = (adFor antBadGds)."antenna-klayout";
  antGood = (adFor antGoodGds)."antenna-klayout";
  densBad = (adFor densBadGds)."density-klayout";
  densGood = (adFor densGoodGds)."density-klayout";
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
  expect FAIL ${gdsCheckFor twoTopsGds}
  grep -q "2 top cells" ${gdsCheckFor twoTopsGds}/status
  expect FAIL ${gdsCheckFor emptyTopGds}
  grep -q "2 top cells" ${gdsCheckFor emptyTopGds}/status
  expect PASS ${gdsCheckFor (pruneFor emptyTopGds)}
  expect FAIL ${gdsCheckFor (pruneFor twoTopsGds)}
  expect FAIL ${dmFor dmOverPrevGds}
  grep -q "DM2.7" ${dmFor dmOverPrevGds}/status
  expect FAIL ${dmFor dmOverNextGds}
  grep -q "DM2.6" ${dmFor dmOverNextGds}/status
  expect FAIL ${dmFor dmCloseGds}
  grep -q "DM2.5" ${dmFor dmCloseGds}/status
  expect FAIL ${dmFor dmSpaceGds}
  grep -q "DM2.2a" ${dmFor dmSpaceGds}/status
  expect PASS ${dmFor dmGoodGds}
  expect PASS ${dmFor dmCornerGds}
  test "$(head -1 ${sealRingRun sealIntrudeGds "400"})" = 1
  grep -q "seal ring margin" ${sealRingRun sealIntrudeGds "400"}
  test "$(head -1 ${sealRingRun sealFitGds "400"})" = 0
  test "$(head -1 ${stampRun { gds = stampFitGds; }})" = 0
  grep -q "Stamped" ${stampRun { gds = stampFitGds; }}
  test "$(head -1 ${stampRun { gds = stampSmallGds; }})" = 1
  grep -q "ERROR" ${stampRun { gds = stampSmallGds; }}
  test "$(head -1 ${
    stampRun {
      gds = stampFitGds;
      top = "missing";
    }
  })" = 1
  grep -q "not found" ${
    stampRun {
      gds = stampFitGds;
      top = "missing";
    }
  }
  expect FAIL ${antBad}
  grep -q "ANT.16_i_ANT.2" ${antBad}/status
  expect PASS ${antGood}
  expect FAIL ${densBad}
  grep -q "M1.4" ${densBad}/status
  expect PASS ${densGood}
  touch $out
''
