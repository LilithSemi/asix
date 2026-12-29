# Full-chip Magic DRC on the final GDS.
{
  lib,
  mkCheck,
  callPackage,
}:
{
  name,
  pdk,
  gds,
  topCell,
  flatglob ? [ ],
}:
let
  magic = callPackage ./magic.nix { } { inherit pdk; };
  views = callPackage ./hardLibs.nix { } {
    inherit pdk gds;
    pdkRoot = magic.pdkRoot;
    tag = "magic drc";
  };
in
mkCheck {
  inherit name;
  nativeBuildInputs = magic.nativeBuildInputs ++ views.nativeBuildInputs;
  script = ''
    mkdir -p reports
    ${views.script}
    ${magic.runMagic {
      name = "drc";
      script = "drc.tcl";
      env = {
        DESIGN_NAME = topCell;
        CURRENT_GDS = gds;
        MAGIC_DRC_MAGLEFS = "$MAGLEFS";
        MAGIC_DRC_PATHS = "$MAGPATHS";
        MAGIC_GDS_FLATGLOB = lib.concatStringsSep " " flatglob;
      };
    }}
    if [ ! -s reports/drc.magic.rpt ]; then
      echo "FAIL: magic wrote no DRC report"
      exit 1
    fi
    cp -r reports/. report/
    COUNT=$(sed -n 's/^\[INFO\] COUNT: //p' reports/drc.magic.rpt)
    if [ -z "$COUNT" ]; then
      echo "FAIL: DRC report has no violation count"
      exit 1
    fi
    if [ "$COUNT" -eq 0 ]; then
      echo "PASS 0 magic drc clean" > status
    else
      echo "FAIL $COUNT magic drc violations" > status
    fi
  '';
}
