# Fab rule check on the final GDS. A die fab gets the top cell, origin, die size, dbu, forbidden
# layers, seal ring layer, ID cells, polygons without area and the LVS rule of the fab.
# A block fab gets the top cell name, block size, boundary shape, template pins, power pins,
# forbidden layers, polygons without area and the LVS rule of the fab.
{
  lib,
  mkCheck,
  klayout,
  common,
}:
{
  name,
  fab,
  gds,
  topCell,
  dieWidthUm ? null,
  dieHeightUm ? null,
  # A block has w, h, def, powerPins and forbiddenLayers. Needs layerMap.
  block ? null,
  layerMap ? null,
  lvs ? null,
}:
assert lib.assertMsg (
  (block == null) != (dieWidthUm == null || dieHeightUm == null)
) "fabPrecheck: give a block, or the die width and height";
assert lib.assertMsg (block == null || layerMap != null) "fabPrecheck: a block needs layerMap";
let
  lvsRule = import ./fabLvsLine.nix { inherit fab lvs; };
  rules =
    if block == null then
      {
        inherit (fab) dbu;
        forbiddenLayers = fab.forbiddenLayers or [ ];
        idCells = map (c: removeAttrs c [ "gds" ]) (fab.idCells or [ ]);
      }
      // lib.optionalAttrs (fab ? sealRingLayer) { inherit (fab) sealRingLayer; }
      // lib.optionalAttrs (fab ? sealRing) { inherit (fab) sealRing; }
    else
      {
        inherit (fab) dbu boundaryLayer topCellPattern;
        block = {
          inherit (block)
            w
            h
            powerPins
            forbiddenLayers
            ;
        };
      };
in
mkCheck {
  inherit name;
  nativeBuildInputs = [ klayout ];
  script = ''
    ${common.klayoutEnv}
    GDS_PATH="${gds}" \
    TOP_CELL="${topCell}" \
    DIE_W_UM="${toString (if block == null then dieWidthUm else block.w)}" \
    DIE_H_UM="${toString (if block == null then dieHeightUm else block.h)}" \
    ${
      lib.optionalString (block != null) ''
        TEMPLATE_DEF="${block.def}" \
        LAYER_MAP="${layerMap}" \
      ''
    }LVS_OK="${if lvsRule.ok then "1" else ""}" \
    LVS_LINE=${lib.escapeShellArg lvsRule.line} \
    FAB_JSON=${lib.escapeShellArg (builtins.toJSON rules)} \
    STATUS="$PWD/status" \
    REPORT="$PWD/report/fab-precheck.txt" \
    klayout -b -r ${../scripts/signoff/klayout/fab_precheck.py} \
      2>&1 | tee report/fab-precheck.log || {
      S=''${PIPESTATUS[0]}
      echo "FAIL: KLayout fab precheck exited with status $S"
      exit 1
    }
  '';
}
