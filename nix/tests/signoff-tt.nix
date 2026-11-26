# Runs the signoff nodes on the Tiny Tapeout tile of the tt-block test. Every node status must start
# with PASS.
# With negatives set, copies of the final GDS with a moved pin, swapped pin labels, a narrow power pin,
# a shape on a forbidden layer, no boundary shape, a top cell name that does not match the fab pattern
# and a die grown by 10 um must each fail fab-precheck with the matching rule. A copy without pin
# shapes must still pass the template pin rule through the labels.
# The precheck program of the fab must fail on the Pin check for the copy with the moved pin.
{
  lib,
  runCommand,
  callPackage,
  klayout,
  asix,
  pdk,
  negatives ? false,
  # How the precheck program of the fab names the pin layer and the forbidden layer in its log.
  toolLog ? {
    pinLayer = "Metal4_label";
    forbidden = "Metal5";
  },
}:
let
  fab = asix.fabs.tiny-tapeout.${pdk.variant};
  block = "1x1";
  tapeout = asix.mkTapeout {
    name = "tt-block";
    ip = callPackage ./ip-tt { inherit pdk; };
    topCell = "tt_um_asix_counter";
    inherit pdk fab;
    fabBlock = block;
  };
  verify = asix.mkVerify {
    inherit tapeout;
    drc = [
      "klayout"
      "magic"
    ];
  };
  # A copy of the final GDS after the Python line in edit ran on the layout and its top cell.
  editedGds =
    name: edit:
    runCommand "tt_um_asix_counter-${name}.gds" { nativeBuildInputs = [ klayout ]; } ''
      cat > edit.py << 'EOF2'
      import os

      import pya

      layout = pya.Layout()
      layout.read("${tapeout}/tt_um_asix_counter.gds")
      top = layout.cell("tt_um_asix_counter")


      def purpose_layers(name):
          pins, labels, drawings = [], [], []
          for line in open("${tapeout.layerMap}"):
              p = line.split()
              if len(p) != 4 or p[0].startswith("#"):
                  continue
              kinds = p[1].split(",")
              key = (int(p[2]), int(p[3]))
              if p[0] == "NAME" and name + "/LABEL" in kinds:
                  labels.append(key)
              elif p[0] == name and "NET" in kinds:
                  drawings.append(key)
              elif p[0] == name and ("PIN" in kinds or "LEFPIN" in kinds):
                  pins.append(key)
          return layout.layer(*pins[0]), layout.layer(*labels[0]), [layout.layer(*k) for k in drawings]


      pin_li, label_li, drawing_lis = purpose_layers("${tapeout.blockRules.powerPins.layer}")
      ${edit}
      layout.write(os.environ["OUT"])
      EOF2
      OUT=$out QT_QPA_PLATFORM=offscreen klayout -b -r edit.py
    '';
  precheckOf =
    name: gds:
    callPackage ../signoff/fabPrecheck.nix
      {
        inherit (asix) mkCheck;
        common = callPackage ../signoff/common.nix { };
      }
      {
        name = "tt-block-fab-precheck-${name}";
        inherit fab gds;
        topCell = "tt_um_asix_counter";
        lvs = "netgen";
        block = fab.blocks.${block} // tapeout.blockRules;
        layerMap = tapeout.layerMap;
      };
  toolOf =
    name: gds:
    callPackage ../signoff/fabPrecheckTt.nix { inherit (asix) mkCheck; } {
      name = "tt-block-fab-precheck-tool-${name}";
      inherit pdk;
      inherit (fab) precheck;
      inherit gds;
      lef = tapeout.topLef;
      netlist = tapeout.cells.top.netlist;
      topCell = "tt_um_asix_counter";
      tiles = block;
    };
  # The pin box, the metal under it and its label move 5 um.
  movedPinGds = editedGds "movedpin" ''
    label = [s for s in top.shapes(label_li).each() if s.is_text() and s.text.string == "clk"][0]
    point = pya.Point(label.text.x, label.text.y)
    boxes = [s for s in top.shapes(pin_li).each() if s.is_box() and s.box.contains(point)]
    pin_box = boxes[0].box
    for li in drawing_lis:
        boxes += [s for s in top.shapes(li).each() if s.is_box() and s.box == pin_box]
    for s in [label] + boxes:
        s.transform(pya.Trans(5000, 0))
  '';
  noBoundaryGds = editedGds "noboundary" "top.shapes(layout.layer(${toString fab.boundaryLayer.layer}, ${toString fab.boundaryLayer.datatype})).clear()";
  renamedGds = editedGds "renamed" ''top.name = "wrong_top"'';
  # The labels of clk and ena trade places.
  swappedLabelsGds = editedGds "swapped" ''
    for s in list(top.shapes(label_li).each()):
        if s.is_text() and s.text.string in ("clk", "ena"):
            s.text_string = "ena" if s.text.string == "clk" else "clk"
  '';
  # The pin shape under the first VPWR label shrinks to 0.4 um across, centered on its label.
  narrowPowerGds = editedGds "narrowpower" ''
    label = [s for s in top.shapes(label_li).each() if s.is_text() and s.text.string == "VPWR"][0]
    point = pya.Point(label.text.x, label.text.y)
    for s in list(top.shapes(pin_li).each()):
        if not s.is_text() and s.polygon.inside(point):
            b = s.polygon.bbox()
            if b.width() < b.height():
                s.box = pya.Box(point.x - 200, b.bottom, point.x + 200, b.top)
            else:
                s.box = pya.Box(b.left, point.y - 200, b.right, point.y + 200)
  '';
  forbidden = lib.head fab.forbiddenLayers;
  forbiddenGds = editedGds "forbidden" "top.shapes(layout.layer(${toString forbidden.layer}, ${toString forbidden.datatype})).insert(pya.Box(0, 0, 2000, 2000))";
  # Without pin shapes on the pin layers, the labels alone prove the template pins.
  labelsOnlyGds = editedGds "labelsonly" ''
    for s in list(top.shapes(pin_li).each()):
        if not s.is_text():
            s.delete()
  '';
  power = (fab.blocks.${block} // tapeout.blockRules).powerPins;
  w = fab.blocks.${block}.w;
  h = fab.blocks.${block}.h;
  # The Python text of a number keeps the .0, the text of KLayout does not.
  pyNum = builtins.toJSON;
  klNum = n: lib.removeSuffix ".0" (builtins.toJSON n);
  growLayer = pdk.lefGdsLayers.${pdk.stdCells.railLayer};
  grownGds = editedGds "grown" "top.shapes(layout.layer(${toString growLayer.layer}, ${toString growLayer.datatype})).insert(pya.DBox(${toString w}, 0, ${toString (w + 10)}, 1))";
in
if negatives then
  runCommand "asix-signoff-tt-negatives" { } ''
    expect() {
      case "$(cat $2/status)" in
        FAIL*"$1"*) echo "$1: $(cat $2/status)" ;;
        *)
          echo "expected FAIL with '$1' from fab-precheck: $(cat $2/status)" >&2
          exit 1
          ;;
      esac
    }
    expect_log() {
      if grep -qF "$1" $2/report/precheck.log; then
        grep -F "$1" $2/report/precheck.log
      else
        echo "expected log line '$1' from the precheck program:" >&2
        cat $2/report/precheck.log >&2
        exit 1
      fi
    }
    expect_report() {
      if grep -qxF "$1" $2/report/fab-precheck.txt; then
        grep -xF "$1" $2/report/fab-precheck.txt
      else
        echo "expected report line '$1' from fab-precheck:" >&2
        cat $2/report/fab-precheck.txt >&2
        exit 1
      fi
    }
    {
      expect "template pin clk has no pin shape at" ${precheckOf "movedpin" movedPinGds}
      expect "Pin check" ${toolOf "movedpin" movedPinGds}
      expect_log "Port clk missing from layer ${toolLog.pinLayer}" ${toolOf "movedpin" movedPinGds}
      expect "1 KLayout Checks" ${toolOf "forbidden" forbiddenGds}
      expect_log "Forbidden layer ${toolLog.forbidden} found in" ${toolOf "forbidden" forbiddenGds}
      expect "no boundary shape on ${toString fab.boundaryLayer.layer}/${toString fab.boundaryLayer.datatype} covers the block" ${precheckOf "noboundary" noBoundaryGds}
      expect "expected one matching ${fab.topCellPattern}" ${precheckOf "renamed" renamedGds}
      expect "top cell box is (0,0;${klNum (w + 10)},${klNum h}), expected the block ${pyNum w} x ${pyNum h} um at 0,0" ${precheckOf "grown" grownGds}
      expect "template pin clk has no label at" ${precheckOf "swapped" swappedLabelsGds}
      expect "template pin ena has no label at" ${precheckOf "swapped" swappedLabelsGds}
      expect "power pin VPWR on ${power.layer} is narrower than ${builtins.toJSON power.minWidthUm} um at" ${precheckOf "narrowpower" narrowPowerGds}
      expect "shapes on forbidden layer ${forbidden.name} ${toString forbidden.layer}/${toString forbidden.datatype}" ${precheckOf "forbidden" forbiddenGds}
      expect_report "PASS 43 template pins at the template position and layer (labels)" ${precheckOf "labelsonly" labelsOnlyGds}
    } > $out
  ''
else
  runCommand "asix-signoff-tt" { passthru = { inherit tapeout verify; }; } ''
    if [ "$(cat ${verify}/result)" != PASS ]; then
      cat ${verify}/summary >&2
      exit 1
    fi
    ${lib.concatStringsSep "\n" (
      lib.mapAttrsToList (n: node: ''
        case "$(cat ${node}/status)" in
          PASS*) echo "${n}: $(cat ${node}/status)" >> $out ;;
          *)
            echo "node ${n} did not pass: $(cat ${node}/status)" >&2
            exit 1
            ;;
        esac
      '') verify.nodes
    )}
    cat ${verify}/summary >> $out
  ''
