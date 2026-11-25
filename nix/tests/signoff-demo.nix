# Runs the signoff nodes on the test design. With broken set, two SRAM data
# inputs are swapped in the powered netlist and LVS must report the nets. With
# logic set, the D pins of two flops are swapped and LVS must fail. The lvs
# argument selects the LVS engine. With sram false the design has no macro.
{
  lib,
  runCommand,
  jq,
  callPackage,
  asix,
  gf180mcu-pdk,
  broken ? false,
  logic ? false,
  lvs ? "netgen",
  sram ? true,
}:
let
  tapeout = asix.mkTapeout {
    name = "lvs-demo";
    ip = callPackage ./ip { inherit sram; };
    topCell = "lvs_demo";
    pdk = gf180mcu-pdk;
    dieWidthUm = if sram then 700 else 300;
    dieHeightUm = if sram then 700 else 300;
    clockPeriodNs = 20;
  };
  swapped = runCommand "lvs_demo_swapped_pwr.v" { } ''
    sed '/u_sram (/,/);/{s/din\[7\]/SWAP/;s/din\[6\]/din[7]/;s/SWAP/din[6]/}' \
      ${tapeout.cells.top.netlist} > $out
    if cmp -s ${tapeout.cells.top.netlist} $out; then
      echo "swap changed nothing" >&2
      exit 1
    fi
  '';
  dffSwapped = runCommand "lvs_demo_dffswap" { } ''
    mkdir $out
    awk -v nets=$out/nets -v insts=$out/insts '
      BEGIN { n = 0 }
      NR == FNR {
        if ($0 ~ /__dff[a-z]*_[0-9]+ [^ ]+ \(\.D\(/ && n < 2) {
          match($0, /\.D\([^)]*\)/)
          d[n] = substr($0, RSTART, RLENGTH)
          line[n] = FNR
          inst[n] = $2
          cur = n++
        } else if (cur != "" && $0 ~ /^ *\.Q\(/) {
          match($0, /\([^)]*\)/)
          q[cur] = substr($0, RSTART + 1, RLENGTH - 2)
          cur = ""
        }
        next
      }
      FNR == line[0] { sub(/\.D\([^)]*\)/, d[1]) }
      FNR == line[1] { sub(/\.D\([^)]*\)/, d[0]) }
      { print }
      END {
        for (i = 0; i < 2; i++) {
          print substr(d[i], 4, length(d[i]) - 4) > nets
          print q[i] > nets
          print inst[i] > insts
        }
      }
    ' ${tapeout.cells.top.netlist} ${tapeout.cells.top.netlist} > $out/netlist.v
    if [ "$(diff ${tapeout.cells.top.netlist} $out/netlist.v | grep -c "^>")" != 2 ]; then
      echo "dff swap did not change two lines" >&2
      exit 1
    fi
  '';
  brokenTapeout = tapeout // {
    cells = tapeout.cells // {
      top = tapeout.cells.top // {
        netlist = if logic then "${dffSwapped}/netlist.v" else "${swapped}";
      };
    };
  };
  filter =
    if logic then
      ''[.[-1].badnets | .. | strings] as $s | ($nets | split("\n") | map(select(. != ""))) | any(. as $n | $s | index($n) != null)''
    else
      ''[.[-1].pins | transpose[] | select(.[0] == "(no matching pin)" or .[1] == "(no matching pin)") | .[]] | index("din[7]") != null'';
  lvsNode = if lvs == "klayout" then "lvs-klayout-top" else "lvs-top";
  verify = asix.mkVerify {
    tapeout = if broken || logic then brokenTapeout else tapeout;
    drc = [
      "klayout"
      "magic"
    ];
    xor = true;
    inherit lvs;
  };
in
if broken || logic then
  runCommand "asix-signoff-demo-broken${lib.optionalString logic "-logic"}"
    {
      nativeBuildInputs = [ jq ];
      passthru = { inherit verify; };
    }
    ''
      lvs=${verify.nodes.${lvsNode}}
      case "$(cat $lvs/status)" in
        FAIL*) ;;
        *)
          echo "expected FAIL from ${lvsNode}: $(cat $lvs/status)" >&2
          exit 1
          ;;
      esac
      ${lib.optionalString (lvs == "netgen") ''
        if ! jq -e --rawfile nets ${
          if logic then "${dffSwapped}/nets" else "/dev/null"
        } '${filter}' $lvs/report/lvs.netgen.json > /dev/null; then
          echo "LVS report does not name a swapped net" >&2
          exit 1
        fi
      ''}
      ${lib.optionalString (lvs == "klayout") ''
        if [ "$(grep -iE '^ X\(lvs_demo ' $lvs/report/xref.txt | awk '{print $3}')" != X ]; then
          echo "top circuit is not marked X in xref.txt" >&2
          exit 1
        fi
        if grep -Fq "Congratulations! Netlists match." $lvs/report/lvs.log; then
          echo "lvs.log reports matching netlists" >&2
          exit 1
        fi
        ${lib.optionalString logic ''
          # The unmatched instances of the top circuit must be the two swapped flops.
          for id in $(sed -n '/^ X(lvs_demo LVS_DEMO /,$p' $lvs/report/xref.txt \
            | sed -n 's/^   X([^ ]* \([0-9]*\) 0)$/\1/p'); do
            sed -n '/^ X(LVS_DEMO$/,/^ )$/p' $lvs/report/lvs.lvsdb \
              | sed -n "s/^  X($id [^ ]* I(\(.*\))\$/\1/p" | tr -d "'"
          done | tr a-z A-Z | sort > found
          tr a-z A-Z < ${dffSwapped}/insts | sort > wanted
          if [ ! -s found ] || ! cmp -s found wanted; then
            echo "unmatched instances are not the swapped flops" >&2
            cat found wanted >&2
            exit 1
          fi
        ''}
      ''}
      touch $out
    ''
else
  runCommand "asix-signoff-demo" { } ''
    if [ "$(cat ${verify}/result)" != PASS ]; then
      cat ${verify}/summary >&2
      exit 1
    fi
    cp ${verify}/summary $out
  ''
