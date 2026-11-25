# streamoutKlayout writes the GDS of one cell from its DEF with KLayout.
#
# Outputs:
#   $out/<name>.gds: Layout with standard cell and macro GDS merged
#   $out/klayout.log: KLayout log
{
  lib,
  stdenv,
  klayout,
}:
{
  name,
  pdk,
  cellLib ? pdk.cellLib or "default",
  libCorner ? pdk.libCorner or "",
  techLef ? pdk.techLef or "",
  def,
  macroGds ? [ ],
  macroLef ? [ ],
  layerMap,
}:
let
  env = import ./lib/pdkEnv.nix { inherit lib; } {
    inherit
      pdk
      cellLib
      libCorner
      techLef
      ;
  };
  copyAll = dir: files: lib.concatMapStringsSep "\n" (f: "cp ${f} ${dir}/") files;
in
stdenv.mkDerivation {
  name = "asix-streamout-${name}";

  dontUnpack = true;
  dontConfigure = true;

  nativeBuildInputs = [ klayout ];

  buildPhase = ''
    runHook preBuild

    ${env.resolveTechLef}
    ${env.exportLibDirs}

    mkdir -p macro_gds macro_lef
    ${copyAll "macro_gds" macroGds}
    ${copyAll "macro_lef" macroLef}

    echo "=== DEF to GDS ==="
    CELL_GDS_DIR="${env.libsRef}/gds" \
    MACRO_GDS_DIR="macro_gds" \
    MACRO_LEF_DIR="macro_lef" \
    LEF_DIR="${env.libsRef}/lef" \
    TECH_LEF="$TECH_LEF" \
    DEF_FILE="${def}" \
    OUT_GDS="${name}.gds" \
    LAYER_MAP="${layerMap}" \
    VIA_PREFIX="${import ./lib/viaCellPrefix.nix}" \
    QT_QPA_PLATFORM=offscreen \
    klayout -b -r ${./scripts/def2gds.py} \
      2>&1 | tee klayout.log || {
      DEF2GDS_STATUS=''${PIPESTATUS[0]}
      echo "FAIL: def2gds exited with status $DEF2GDS_STATUS"
      exit 1
    }

    if [ ! -f "${name}.gds" ]; then
      echo "FAIL: def2gds wrote no ${name}.gds"
      exit 1
    fi

    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall
    mkdir -p $out
    cp ${name}.gds klayout.log $out/
    runHook postInstall
  '';
}
