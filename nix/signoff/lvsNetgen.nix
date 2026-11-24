# Netgen LVS of the Magic extraction against the powered netlist plus the
# SPICE of the standard cells and of the placed hard-lib cells.
{
  lib,
  mkCheck,
  callPackage,
  netgen-vlsi,
  jq,
}:
{
  name,
  pdk,
  cells,
  cell,
  design,
  extract,
}:
let
  magic = callPackage ./magic.nix { } { inherit pdk; };
  gds = cells.${cell}.gds;
  views = callPackage ./hardLibs.nix { } {
    inherit pdk gds;
    pdkRoot = magic.pdkRoot;
    tag = "netgen lvs";
    logViews = false;
  };
  libsRef = "${magic.pdkRoot}/libs.ref";
  hardLibs = lib.filter (l: l != null) [
    (pdk.sramLib or null)
    (pdk.ioLib or null)
  ];
  macros = lib.attrNames (lib.filterAttrs (n: c: c.kind == "macro" && n != cell) cells);
  hardSpiceDirs = lib.concatMapStringsSep " " (l: "${libsRef}/${l}/spice") hardLibs;
in
mkCheck {
  inherit name;
  nativeBuildInputs = [
    netgen-vlsi
    jq
  ]
  ++ views.nativeBuildInputs;
  script = ''
    ${views.script}
    if [ ! -s ${cells.${cell}.netlist} ]; then
      echo "FAIL: ${cell} has no netlist"
      exit 1
    fi
    SPICE_FILES="$(echo ${libsRef}/${pdk.cellLib}/spice/*.spice)"
    for c in $PLACED; do
      found=""
      for d in ${hardSpiceDirs}; do
        for f in $(grep -ilE "^\.subckt +$c( |$)" $d/*.spice || true); do
          found=1
          case " $SPICE_FILES " in
            *" $f "*) ;;
            *) SPICE_FILES="$SPICE_FILES $f" ;;
          esac
        done
      done
      if [ -z "$found" ]; then
        echo "FAIL: $c has no SPICE model"
        exit 1
      fi
    done

    cat > env.tcl << 'EOF_ENV'
    set ::env(NETGEN_SETUP) {${magic.pdkRoot}/${pdk.tech.netgenSetup}}
    EOF_ENV
    {
      echo "set circuit1 [readnet spice ${extract}/report/${design}.spice]"
      echo "set circuit2 [readnet verilog /dev/null]"
      for f in $SPICE_FILES; do
        echo "puts \"Reading SPICE netlist file '$f'...\""
        echo "readnet spice $f \$circuit2"
      done
      echo "puts \"Reading Verilog netlist file '${cells.${cell}.netlist}'...\""
      echo "readnet verilog ${cells.${cell}.netlist} \$circuit2"
      echo "lvs \"\$circuit1 ${design}\" \"\$circuit2 ${design}\" ${../scripts/signoff/netgen/setup.tcl} $PWD/report/lvs.netgen.rpt -blackbox -json"
    } > lvs_script.lvs
    cp lvs_script.lvs report/

    _TCL_ENV_IN="$PWD/env.tcl" netgen -batch source lvs_script.lvs \
      < /dev/null 2>&1 | tee report/lvs.log || {
      S=''${PIPESTATUS[0]}
      echo "FAIL: netgen exited with status $S"
      exit 1
    }
    if [ ! -s report/lvs.netgen.json ]; then
      echo "FAIL: netgen wrote no JSON report"
      exit 1
    fi

    jq -e --arg d ${design} 'length > 0 and .[-1].name[0] == $d' report/lvs.netgen.json > /dev/null || {
      echo "FAIL: lvs.netgen.json does not describe ${design}"
      exit 1
    }
    COUNT=$(jq -r -f ${./lvsCount.jq} report/lvs.netgen.json) || {
      echo "FAIL: jq could not read lvs.netgen.json"
      exit 1
    }
    BOXES=$(sed -n 's/^  Circuit ([12]): //p' report/lvs.netgen.rpt | sort -u)
    for b in $BOXES; do
      case " $PLACED ${lib.concatStringsSep " " macros} " in
        *" $b "*) ;;
        *)
          echo "FAIL: netgen black-boxed $b, which is not a placed hard-lib cell or a macro"
          exit 1
          ;;
      esac
    done
    if [ "$COUNT" -eq 0 ] && ! grep -Fq "Final result: Circuits match uniquely." report/lvs.netgen.rpt; then
      echo "FAIL 1 netgen did not report a unique match" > status
    elif [ "$COUNT" -eq 0 ]; then
      echo "PASS 0 LVS errors" > status
    else
      echo "FAIL $COUNT LVS errors" > status
    fi
  '';
}
