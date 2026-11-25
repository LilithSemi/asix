# Hard-lib cell views for Magic. The script sets MAGLEFS (view files), MAGPATHS (view directories),
# LEFS (LEF files), PLACED (hard-lib cells found in the GDS) and FULL (the placed cells of fullLibs).
# Magic reads the FULL cells from the GDS layout and not from an abstract view.
{
  lib,
  klayout,
  callPackage,
}:
{
  pdk,
  pdkRoot,
  gds,
  tag,
  logViews ? true,
  fullLibs ? [ ],
}:
let
  common = callPackage ./common.nix { };
  hardLibs = lib.filter (l: l != null) [
    (pdk.sramLib or null)
    (pdk.ioLib or null)
  ];
in
{
  nativeBuildInputs = [ klayout ];
  script = ''
    ${common.klayoutEnv}
    cat > list_cells.py << 'PYEOF'
    import os

    import pya

    layout = pya.Layout()
    layout.read(os.environ["GDS_PATH"])
    with open("gds_cells.txt", "w") as f:
        for cell in layout.each_cell():
            f.write(cell.name + "\n")
    PYEOF
    GDS_PATH="${gds}" klayout -b -r list_cells.py || {
      S=$?
      echo "FAIL: KLayout cell listing exited with status $S"
      exit 1
    }
    MAGLEFS=""
    MAGPATHS=""
    LEFS=""
    PLACED=""
    FULL=""
    for l in ${lib.concatStringsSep " " hardLibs}; do
      d=${pdkRoot}/libs.ref/$l
      if [ ! -d "$d/lef" ]; then
        echo "FAIL: $l has no lef directory"
        exit 1
      fi
      cat "$d"/lef/*.lef | sed -n 's/^ *MACRO  *\([^ ]*\).*/\1/p' | sort -u > lib_cells.txt
      placed=$(grep -Fxf lib_cells.txt gds_cells.txt || true)
      for c in $placed; do
        PLACED="$PLACED $c"
        case " ${lib.concatStringsSep " " fullLibs} " in
          *" $l "*)
            FULL="$FULL $c"
            echo "${tag}: $c ($l) reads the GDS layout"
            continue
            ;;
        esac
        defs=$(grep -lE "^ *MACRO +$c( |$)" "$d"/lef/*.lef || true)
        if [ -z "$defs" ]; then
          echo "FAIL: $c ($l) has no defining LEF"
          exit 1
        fi
        for lf in $defs; do
          case " $LEFS " in
            *" $lf "*) ;;
            *) LEFS="$LEFS $lf" ;;
          esac
        done
        sub=""
        ${lib.optionalString logViews ''
          for s in maglef mag; do
            [ -z "$sub" ] && [ -e "$d/$s/$c.mag" ] && sub=$s
          done
        ''}
        if [ -z "$sub" ]; then
          ${
            if logViews then
              ''echo "${tag}: $c ($l) has no view, reading GDS"''
            else
              ''echo "${tag}: $c ($l) black-boxed from LEF"''
          }
        else
          echo "${tag}: $c ($l) uses $sub view"
          MAGLEFS="$MAGLEFS $d/$sub/$c.mag"
          case " $MAGPATHS " in
            *" $d/$sub "*) ;;
            *) MAGPATHS="$MAGPATHS $d/$sub" ;;
          esac
        fi
      done
      [ -z "$placed" ] && echo "${tag}: no $l cells placed"
    done
  '';
}
