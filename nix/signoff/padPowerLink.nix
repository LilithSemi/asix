# Each power pad must have its own metal link to the core power ring of its net. The powered netlist
# gives the net of a pad. The pad cells stay out of the connectivity, so a path through the abutted
# pad rails or through another pad does not count.
{
  lib,
  mkCheck,
  klayout,
  common,
}:
{
  name,
  pdk,
  gds,
  def,
  netlist,
  topCell,
}:
let
  stack = map (n: [
    pdk.lefGdsLayers.${n}.layer
    pdk.lefGdsLayers.${n}.datatype
  ]) pdk.ioPowerLinkStack;
in
mkCheck {
  inherit name;
  nativeBuildInputs = [ klayout ];
  script = ''
    ${common.klayoutEnv}
    GDS_PATH="${gds}" \
    DEF_FILE="${def}" \
    NETLIST="${netlist}" \
    TOP_CELL="${topCell}" \
    PAD_CELLS=${lib.escapeShellArg (builtins.toJSON pdk.ioPowerCells)} \
    STACK=${lib.escapeShellArg (builtins.toJSON stack)} \
    VIA_PREFIX="${import ../lib/viaCellPrefix.nix}" \
    STATUS="$PWD/status" \
    REPORT="$PWD/report/pad-power-link.txt" \
    klayout -b -r ${../scripts/signoff/klayout/pad_power_link.py} \
      2>&1 | tee report/pad-power-link.log || {
      S=''${PIPESTATUS[0]}
      echo "FAIL: KLayout pad power link check exited with status $S"
      exit 1
    }
  '';
}
