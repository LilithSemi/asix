# Runs the signoff nodes on the pad ring design for the 0p5x0p5 wafer.space slot.
# With broken set, a shape on Via5 goes into a copy of the final GDS and fab-precheck must fail.
# With cutLink set, the Metal2 link between the core power ring and each dvdd pad is cut in a copy
# of the final GDS and Netgen LVS must fail.
# With fabNegatives set, copies of the final GDS with a wrong die size, no seal ring and a moved ID
# cell must each fail fab-precheck with the matching rule.
# With padLinkNegatives set, the Metal2 link of one dvdd pad and of one dvss pad is cut in a copy of the
# final GDS and pad-power-link must name that pad. Small probe layouts must give the matching status:
# a good layout with two dvdd supply nets, a pad on the wrong ring, a ring short, a pad that only
# touches another pad, a pad ring in a wrapper cell and a layout without power pads.
# With cutControl set, the same copy is written without the cut and Netgen LVS must pass.
{
  lib,
  runCommand,
  callPackage,
  klayout,
  jq,
  asix,
  gf180mcu-pdk,
  broken ? false,
  cutLink ? false,
  cutControl ? false,
  fabNegatives ? false,
  padLinkNegatives ? false,
}:
let
  fab = asix.fabs.wafer-space.gf180mcuD;
  tapeout = asix.mkTapeout {
    name = "wafer-space-demo";
    ip = callPackage ./ip-wafer-space { };
    topCell = "chip_top";
    pdk = gf180mcu-pdk;
    inherit fab;
    fabSlot = "0p5x0p5";
    clockPort = "clk_PAD";
    clockPeriodNs = 20;
  };
  verify = asix.mkVerify {
    inherit tapeout;
    drc = [
      "klayout"
      "magic"
    ];
    xor = true;
  };
  # A copy of the final GDS after the Python line in edit ran on the layout and its top cell.
  editedGds =
    name: edit:
    runCommand "chip_top-${name}.gds" { nativeBuildInputs = [ klayout ]; } ''
      cat > edit.py << 'EOF2'
      import os

      import pya

      layout = pya.Layout()
      layout.read("${tapeout}/chip_top.gds")
      top = layout.cell("chip_top")
      ${edit}
      layout.write(os.environ["OUT"])
      EOF2
      OUT=$out QT_QPA_PLATFORM=offscreen klayout -b -r edit.py
    '';
  # fab-precheck on a GDS, with the die size of the fab slot
  precheckOf =
    name: gds:
    callPackage ../signoff/fabPrecheck.nix
      {
        inherit (asix) mkCheck;
        common = callPackage ../signoff/common.nix { };
      }
      {
        name = "wafer-space-demo-fab-precheck-${name}";
        inherit fab gds;
        topCell = "chip_top";
        dieWidthUm = fab.slots."0p5x0p5".w;
        dieHeightUm = fab.slots."0p5x0p5".h;
      };
  via5Gds = editedGds "via5" "top.shapes(layout.layer(82, 0)).insert(pya.DBox(900, 1200, 910, 1210))";
  sizeGds = editedGds "size" "top.shapes(layout.layer(${toString gf180mcu-pdk.commentLayer.layer}, ${toString gf180mcu-pdk.commentLayer.datatype})).insert(pya.DBox(1900, 2500, 2000, 2600))";
  noRingGds = editedGds "noring" ''[i.delete() for i in list(top.each_inst()) if i.cell.name.startswith("sealring")]'';
  movedIdGds = editedGds "movedid" ''[i.transform(pya.Trans(1000, 0)) for i in list(top.each_inst()) if i.cell.name == "gf180mcu_ws_ip__qrcode_id"]'';
  # The final GDS holds the stamp on the comment layer. The Magic tech has no input style for that
  # layer, so the GDS reader reports an unknown layer error and the extract node fails.
  # The copy clears the layer.
  cutGds =
    runCommand "chip_top-cut.gds"
      {
        nativeBuildInputs = [ klayout ];
        CUT = if cutControl then "" else "1";
      }
      ''
        cat > cut.py << 'EOF2'
        import os

        import pya

        layout = pya.Layout()
        layout.read("${tapeout}/chip_top.gds")
        top = layout.cell("chip_top")
        m2 = layout.layer(36, 0)
        pads = pya.Region()
        for inst in top.each_inst():
            if inst.cell.name.endswith("__dvdd"):
                pads.insert(inst.bbox())
        cut = pads.sized(20000)
        if os.environ["CUT"]:
            for s in list(top.shapes(m2).each()):
                r = pya.Region(s.polygon)
                if not r.interacting(pads).is_empty():
                    top.shapes(m2).erase(s)
                    top.shapes(m2).insert(r - cut)
        top.shapes(layout.layer(${toString gf180mcu-pdk.commentLayer.layer}, ${toString gf180mcu-pdk.commentLayer.datatype})).clear()
        layout.write(os.environ["OUT"])
        EOF2
        OUT=$out QT_QPA_PLATFORM=offscreen klayout -b -r cut.py
      '';
  cutCells = tapeout.cells // {
    top = tapeout.cells.top // {
      gds = cutGds;
    };
  };
  cutExtract = callPackage ../signoff/extractMagic.nix { inherit (asix) mkCheck; } {
    name = "wafer-space-demo-extract-cut";
    pdk = gf180mcu-pdk;
    cell = "top";
    cells = cutCells;
    design = "chip_top";
  };
  cutLvs = callPackage ../signoff/lvsNetgen.nix { inherit (asix) mkCheck; } {
    name = "wafer-space-demo-lvs-cut";
    pdk = gf180mcu-pdk;
    cell = "top";
    cells = cutCells;
    design = "chip_top";
    extract = cutExtract;
  };
  # A copy of the final GDS with the Metal2 shapes around one pad cut away
  cutPadGds =
    name: cell: x: y:
    runCommand "chip_top-${name}.gds" { nativeBuildInputs = [ klayout ]; } ''
      cat > cut.py << 'EOF2'
      import os

      import pya

      layout = pya.Layout()
      layout.read("${tapeout}/chip_top.gds")
      top = layout.cell("chip_top")
      m2 = layout.layer(36, 0)
      pad = [
          i for i in top.each_inst()
          if i.cell.name == "${cell}" and (i.bbox().left, i.bbox().bottom) == (${toString x}, ${toString y})
      ][0]
      here = pya.Region(pad.bbox())
      cut = here.sized(20000)
      for s in list(top.shapes(m2).each()):
          r = pya.Region(s.polygon)
          if not r.interacting(here).is_empty():
              top.shapes(m2).erase(s)
              top.shapes(m2).insert(r - cut)
      layout.write(os.environ["OUT"])
      EOF2
      OUT=$out QT_QPA_PLATFORM=offscreen klayout -b -r cut.py
    '';
  padLinkOf =
    name: gds: def: netlist:
    callPackage ../signoff/padPowerLink.nix
      {
        inherit (asix) mkCheck;
        common = callPackage ../signoff/common.nix { };
      }
      {
        name = "wafer-space-demo-pad-power-link-${name}";
        pdk = gf180mcu-pdk;
        inherit gds def netlist;
        topCell = "chip_top";
      };
  onTop = name: gds: padLinkOf name gds tapeout.cells.top.def tapeout.cells.top.netlist;
  cutDvdd = onTop "cut-dvdd" (cutPadGds "cut-dvdd" "gf180mcu_fd_io__dvdd" 722340 26000);
  cutDvss = onTop "cut-dvss" (cutPadGds "cut-dvss" "gf180mcu_fd_io__dvss" 1560000 1227840);
  # Small layouts with a DEF and a powered netlist for the pad-power-link probes
  probeFiles = runCommand "pad-link-probes" { nativeBuildInputs = [ klayout ]; } ''
    mkdir $out
    OUT=$out QT_QPA_PLATFORM=offscreen klayout -b -r ${./pad-link-probes.py}
  '';
  probe =
    name:
    padLinkOf "probe-${name}" "${probeFiles}/${name}/chip.gds" "${probeFiles}/${name}/chip.def"
      "${probeFiles}/${name}/chip.v";
  bad = precheckOf "via5" via5Gds;
in
if cutControl then
  runCommand "asix-signoff-wafer-space-cut-control" { } ''
    case "$(cat ${cutLvs}/status)" in
      PASS*) ;;
      *)
        echo "expected PASS from LVS on the rewritten GDS: $(cat ${cutLvs}/status)" >&2
        exit 1
        ;;
    esac
    cp ${cutLvs}/status $out
  ''
else if cutLink then
  runCommand "asix-signoff-wafer-space-cut" { nativeBuildInputs = [ jq ]; } ''
    case "$(cat ${cutLvs}/status)" in
      FAIL*) ;;
      *)
        echo "expected FAIL from LVS on the cut link: $(cat ${cutLvs}/status)" >&2
        exit 1
        ;;
    esac
    if ! jq -e '[.[-1].badnets | .. | strings | select(startswith("VDD_uq"))] | length > 0' \
      ${cutLvs}/report/lvs.netgen.json > /dev/null; then
      echo "LVS failed, but the report names no split VDD net" >&2
      exit 1
    fi
    cp ${cutLvs}/status $out
  ''
else if padLinkNegatives then
  runCommand "asix-signoff-wafer-space-pad-link-negatives" { } ''
    expect() {
      if [ "$(cat $2/status)" != "$1" ]; then
        echo "expected '$1': $(cat $2/status)" >&2
        exit 1
      fi
      cat $2/status
    }
    {
      expect "FAIL 1 pad link errors: gf180mcu_fd_io__dvdd at (722.34,26)" ${cutDvdd}
      expect "FAIL 1 pad link errors: gf180mcu_fd_io__dvss at (1560,1227.84)" ${cutDvss}
      expect "PASS 0 6 power pads linked" ${probe "good"}
      expect "FAIL 1 pad link errors: gf180mcu_fd_io__dvdd at (700,150)" ${probe "mislink"}
      expect "FAIL 1 pad link errors: rings of VDD and VDDIO are shorted" ${probe "short"}
      expect "FAIL 1 pad link errors: gf180mcu_fd_io__dvdd at (0,360)" ${probe "bridge"}
      expect "FAIL 1 pad link errors: 6 power pads are below the top cell, a pad ring in a wrapper cell is not supported" ${probe "wrapper"}
      expect "PASS 0 no power pads" ${probe "empty"}
      expect "FAIL 6 pad link errors: DEF component pad_0; DEF component pad_1; DEF component pad_2; DEF component pad_3; DEF component pad_4; DEF component pad_5" ${probe "renamed"}
      expect "FAIL 1 pad link errors: gf180mcu_fd_io__dvdd at (0,150)" ${probe "nonet"}
    } > $out
  ''
else if fabNegatives then
  runCommand "asix-signoff-wafer-space-fab-negatives" { } ''
    expect() {
      case "$(cat $2/status)" in
        FAIL*"$1"*) echo "$1: $(cat $2/status)" ;;
        *)
          echo "expected FAIL with '$1' from fab-precheck: $(cat $2/status)" >&2
          exit 1
          ;;
      esac
    }
    {
      expect "size is" ${precheckOf "size" sizeGds}
      expect "no seal ring shapes" ${precheckOf "noring" noRingGds}
      expect "ID cell gf180mcu_ws_ip__qrcode_id is at" ${precheckOf "movedid" movedIdGds}
    } > $out
  ''
else if broken then
  runCommand "asix-signoff-wafer-space-broken" { } ''
    case "$(cat ${bad}/status)" in
      FAIL*Via5*) ;;
      *)
        echo "expected FAIL on Via5 from fab-precheck: $(cat ${bad}/status)" >&2
        exit 1
        ;;
    esac
    cp ${bad}/status $out
  ''
else
  runCommand "asix-signoff-wafer-space" { passthru = { inherit tapeout verify; }; } ''
    if [ "$(cat ${verify}/result)" != PASS ]; then
      cat ${verify}/summary >&2
      exit 1
    fi
    cp ${verify}/summary $out
  ''
