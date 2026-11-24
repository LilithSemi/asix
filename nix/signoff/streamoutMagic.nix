# Magic DEF to GDS for the top cell. Output top.magic.gds next to status.
{
  lib,
  mkCheck,
  callPackage,
}:
{
  name,
  pdk,
  cells,
  topCell,
}:
let
  magic = callPackage ./magic.nix { } { inherit pdk; };
  libsRef = "${magic.pdkRoot}/libs.ref/${pdk.cellLib}";
  libDir = l: "${magic.pdkRoot}/libs.ref/${l}";
  ioLib = pdk.ioLib or null;
  sramLib = pdk.sramLib or null;
  macros = lib.attrValues (lib.filterAttrs (_: c: c.kind == "macro") cells);
  macroGds = lib.concatMapStringsSep " " (c: c.gds) macros;
  macroLef = lib.concatMapStringsSep " " (c: c.lef) macros;
in
mkCheck {
  inherit name;
  nativeBuildInputs = magic.nativeBuildInputs;
  extraFiles = [ "top.magic.gds" ];
  script = ''
    cp ${cells.top.def} top.def
    read -r DX0 DY0 DX1 DY1 <<< "$(awk '
      /UNITS DISTANCE MICRONS/ { u = $4 }
      /^DIEAREA/ { gsub(/[()]/, ""); printf "%f %f %f %f", $2/u, $3/u, $4/u, $5/u; exit }
    ' top.def)"
    ${magic.runMagic {
      name = "streamout";
      script = "def/mag_gds.tcl";
      env = {
        MAGTYPE = "mag";
        DESIGN_NAME = topCell;
        CURRENT_DEF = "$PWD/top.def";
        DIE_AREA = "$DX0 $DY0 $DX1 $DY1";
        SAVE_MAG_GDS = "$PWD/top.magic.gds";
        TECH_LEF = "${libsRef}/${pdk.techLef}";
        CELL_GDS = "$(echo ${libsRef}/gds/*.gds)";
        CELL_LEFS = "$(echo ${libsRef}/lef/*.lef)";
        MACRO_GDS_FILES = macroGds;
        MACRO_LEFS = macroLef;
        MAGIC_MACRO_STD_CELL_SOURCE = "PDK";
        MAGIC_DEF_NO_BLOCKAGES = "1";
        MAGIC_DEF_LABELS = "0";
        MAGIC_ZEROIZE_ORIGIN = "0";
        MAGIC_DISABLE_CIF_INFO = "1";
        MAGIC_GDS_POLYGON_SUBCELLS = "0";
        MAGIC_GDS_MERGE = "1";
      }
      // lib.optionalAttrs (sramLib != null) {
        EXTRA_GDS = "$(echo ${libDir sramLib}/gds/*.gds)";
        EXTRA_LEFS = "$(echo ${libDir sramLib}/lef/*.lef)";
      }
      // lib.optionalAttrs (ioLib != null) {
        PAD_GDS = "$( (ls ${libDir ioLib}/gds/*.gds | grep -E '/[^/]*_fd_[^/]*$'; ls ${libDir ioLib}/gds/*.gds | grep -vE '/[^/]*_fd_[^/]*$') 2>/dev/null)";
        PAD_LEFS = "$(echo ${libDir ioLib}/lef/*.lef)";
      };
    }}
    if [ ! -s top.magic.gds ]; then
      echo "FAIL: magic wrote no GDS"
      exit 1
    fi
    echo "PASS 0 magic streamout written" > status
  '';
}
