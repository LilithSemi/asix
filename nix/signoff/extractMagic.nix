# Magic SPICE extraction from the GDS of one cell. Cells of the libs in pdk.extractFullLibs keep their
# full layout, so the link from the core to the pads is extracted. SRAM cells and the other macros are abstract.
{
  lib,
  mkCheck,
  callPackage,
}:
{
  name,
  pdk,
  cells,
  cell,
  design,
}:
let
  magic = callPackage ./magic.nix { } { inherit pdk; };
  gds = cells.${cell}.gds;
  views = callPackage ./hardLibs.nix { } {
    inherit pdk gds;
    pdkRoot = magic.pdkRoot;
    tag = "magic extract";
    logViews = false;
    fullLibs = pdk.extractFullLibs or [ ];
  };
  libsRef = "${magic.pdkRoot}/libs.ref/${pdk.cellLib}";
  macros = lib.attrNames (lib.filterAttrs (n: c: c.kind == "macro" && n != cell) cells);
  macroLefs = lib.concatMapStringsSep " " (m: cells.${m}.lef) macros;
in
mkCheck {
  inherit name;
  nativeBuildInputs = magic.nativeBuildInputs ++ views.nativeBuildInputs;
  script = ''
    ${views.script}
    EXPECTED=$(echo $PLACED | wc -w)
    EXPECTED=$((EXPECTED - $(echo $FULL | wc -w)))
    for m in ${lib.concatStringsSep " " macros}; do
      if grep -Fxq "$m" gds_cells.txt; then
        EXPECTED=$((EXPECTED + 1))
        echo "magic extract: $m black-boxed from LEF"
      fi
    done
    for lf in ${macroLefs}; do
      if [ ! -s "$lf" ]; then
        echo "FAIL: macro LEF $lf is missing"
        exit 1
      fi
    done
    ${magic.runMagic {
      name = "extract";
      script = "extract_spice.tcl";
      env = {
        DESIGN_NAME = design;
        CURRENT_GDS = gds;
        CELL_SPICE_MODELS = "$(echo ${libsRef}/spice/*.spice)";
        TECH_LEF = "${libsRef}/${pdk.techLef}";
        MAGIC_EXT_LEFS = "$LEFS ${macroLefs}";
      };
    }}
    GOT=$(grep -c "already existed before reading GDS" report/extract.log || true)
    echo "magic extract: $GOT of $EXPECTED abstract cells matched the GDS"
    if [ "$GOT" -lt "$EXPECTED" ]; then
      echo "FAIL: only $GOT of $EXPECTED abstract cells were black-boxed"
      exit 1
    fi
    if [ ! -s ${design}.spice ] || [ ! -f feedback.txt ]; then
      echo "FAIL: magic wrote no SPICE netlist"
      exit 1
    fi
    cp ${design}.spice feedback.txt report/
    COUNT=$(grep -c "Illegal overlap" feedback.txt || true)
    if [ "$COUNT" -eq 0 ]; then
      echo "PASS 0 magic extraction clean" > status
    else
      echo "FAIL $COUNT illegal overlaps in extraction" > status
    fi
  '';
}
