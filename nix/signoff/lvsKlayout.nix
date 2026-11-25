# KLayout LVS of the top GDS against a SPICE netlist built from the powered
# Verilog and the CDL of the standard cells and the placed hard-lib cells.
{
  lib,
  mkCheck,
  callPackage,
  python3,
  procps,
}:
{
  name,
  pdk,
  cells,
  topCell,
  gds,
}:
assert lib.assertMsg (
  pdk.tech.klayoutLvs != null
) "mkVerify: lvs = \"klayout\" needs pdk.tech.klayoutLvs, which this PDK does not set";
assert lib.assertMsg (lib.hasSuffix ".lvs" pdk.tech.klayoutLvs)
  "mkVerify: pdk.tech.klayoutLvs must name a KLayout LVS deck (.lvs), not a runner script";
let
  common = callPackage ./common.nix { };
  pdkRoot = "${pdk}/${pdk.pdkPath}";
  libsRef = "${pdkRoot}/libs.ref";
  views = callPackage ./hardLibs.nix { } {
    inherit pdk pdkRoot gds;
    tag = "klayout lvs";
    logViews = false;
  };
  hardLibs = lib.filter (l: l != null) [
    (pdk.sramLib or null)
    (pdk.ioLib or null)
  ];
  hardCdlFiles = lib.concatMapStringsSep " " (l: "${libsRef}/${l}/cdl/*.cdl") hardLibs;
  verilogs = lib.concatMapStringsSep " " (c: c.netlist) (
    lib.attrValues (lib.filterAttrs (_: c: c.kind == "macro") cells) ++ [ cells.top ]
  );
  inlineCells = lib.optional ((pdk.antennaCell or null) != null) pdk.antennaCell;
  options = lib.concatStringsSep " " (
    lib.mapAttrsToList (k: v: "-rd ${k}=${v}") (pdk.klayoutLvsOptions or { })
  );
in
mkCheck {
  inherit name;
  nativeBuildInputs = [
    python3
    procps
  ]
  ++ views.nativeBuildInputs;
  script = ''
    ${views.script}
    for v in ${verilogs}; do
      if [ ! -s "$v" ]; then
        echo "FAIL: $(basename $v) has no netlist"
        exit 1
      fi
    done
    CDLS="$(echo ${libsRef}/${pdk.cellLib}/cdl/*.cdl)"
    for c in $PLACED; do
      found=""
      for f in $(grep -ilE "^\.subckt +$c( |$)" ${hardCdlFiles} || true); do
        found=1
        case " $CDLS " in
          *" $f "*) ;;
          *) CDLS="$CDLS $f" ;;
        esac
      done
      if [ -z "$found" ]; then
        echo "FAIL: $c has no CDL model"
        exit 1
      fi
    done

    python3 -I ${../scripts/signoff/klayout/verilog_to_spice.py} \
      report/schematic.spice ${topCell} "$CDLS" "${lib.concatStringsSep " " inlineCells}" ${verilogs} || {
      echo "FAIL: schematic conversion failed"
      exit 1
    }

    ${common.klayoutEnv}
    klayout -b -zz \
      -r "${pdkRoot}/${pdk.tech.klayoutLvs}" \
      -rd input="${gds}" \
      -rd topcell=${topCell} \
      -rd top_cell=${topCell} \
      -rd schematic="$PWD/report/schematic.spice" \
      -rd report="$PWD/report/lvs.lvsdb" \
      -rd target_netlist="$PWD/report/extracted.cir" \
      -rd thr=$NIX_BUILD_CORES \
      ${options} \
      2>&1 | tee report/lvs.log || {
      S=''${PIPESTATUS[0]}
      echo "FAIL: KLayout LVS exited with status $S"
      exit 1
    }
    if [ ! -s report/lvs.lvsdb ]; then
      echo "FAIL: KLayout wrote no lvsdb"
      exit 1
    fi

    # The cross reference section starts at the first line in column 0 that reads Z(.
    sed -n '/^Z(/,$p' report/lvs.lvsdb > report/xref.txt
    TOP=$(grep -iE "^ X\(${topCell} ${topCell} " report/xref.txt || true)
    if [ -z "$TOP" ]; then
      echo "FAIL: lvsdb has no comparison of ${topCell}"
      exit 1
    fi
    TOPSTATUS=$(echo "$TOP" | awk '{print $3}')
    BADCIRCUITS=$(grep -E "^ X\(" report/xref.txt | awk '$3 != "1" && $3 != "W"' | wc -l)
    ERRORS=$(grep -cE "^ +M\(E " report/xref.txt || true)
    if grep -Fq "INFO : Congratulations! Netlists match." report/lvs.log \
      && { [ "$TOPSTATUS" = 1 ] || [ "$TOPSTATUS" = W ]; } && [ "$BADCIRCUITS" -eq 0 ]; then
      echo "PASS 0 LVS errors" > status
    else
      [ "$ERRORS" -eq 0 ] && ERRORS=$BADCIRCUITS
      [ "$ERRORS" -eq 0 ] && ERRORS=1
      echo "FAIL $ERRORS LVS errors" > status
    fi
  '';
}
