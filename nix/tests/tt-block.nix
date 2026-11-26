# Builds a Tiny Tapeout tile and checks it against the DEF template of the fab.
{
  runCommand,
  klayout,
  callPackage,
  asix,
  pdk,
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
in
runCommand "asix-tt-block-${pdk.variant}" { nativeBuildInputs = [ klayout ]; } ''
  TEMPLATE_DEF=${fab.blocks.${block}.def} \
  FINAL_DEF=${tapeout}/tt_um_asix_counter_final.def \
  GDS_FILE=${tapeout}/tt_um_asix_counter.gds \
  TOP_CELL=tt_um_asix_counter \
  BLOCK_W_UM=${toString fab.blocks.${block}.w} \
  BLOCK_H_UM=${toString fab.blocks.${block}.h} \
  POWER_NET=${tapeout.blockRules.powerPins.power} \
  GROUND_NET=${tapeout.blockRules.powerPins.ground} \
  POWER_PIN_LAYER=${tapeout.blockRules.powerPins.layer} \
  LAYER=${toString fab.boundaryLayer.layer} \
  DATATYPE=${toString fab.boundaryLayer.datatype} \
  QT_QPA_PLATFORM=offscreen \
  klayout -b -r ${./tt-block-check.py} | tee check.log
  if grep -q FAIL check.log || [ "$(grep -c '^PASS' check.log)" != 4 ]; then
    exit 1
  fi
  cp check.log $out
''
