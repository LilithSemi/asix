# Full-chip KLayout DRC nodes: one node per deck tag in drcTables except the excluded ones, or the whole deck.
# Each entry of pdk.klayoutExtraDrc adds a node that runs an asix deck for rules the PDK deck lacks.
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
  topCell,
  exclude ? [ ],
}:
assert lib.assertMsg (
  pdk.tech.klayoutDrcDeck or null != null
) "mkVerify: drc = [ \"klayout\" ] needs pdk.tech.klayoutDrcDeck, which this PDK does not set";
let
  pdkRoot = "${pdk}/${pdk.pdkPath}";
  deck = pdk.tech.klayoutDrcDeck or null;
  allTables = pdk.drcTables or [ ];
  tables = lib.subtractLists exclude allTables;
  deckOptions = lib.concatStringsSep " " (
    lib.mapAttrsToList (k: v: "-rd ${k}=${v}") (pdk.klayoutDrcOptions or { })
  );
  inherit (common) klayoutEnv;

  # Runs the deck and counts violations. extra selects rule groups, for example "-rd decks=metal1".
  deckNode =
    {
      suffix,
      extra ? "",
    }:
    mkCheck {
      name = "${name}-drc-klayout-${suffix}";
      nativeBuildInputs = [ klayout ];
      script = ''
        ${klayoutEnv}
        klayout -b -zz \
          -r "${pdkRoot}/${deck}" \
          -rd input="${gds}" \
          -rd report="$PWD/report/${suffix}.xml" \
          -rd topcell=${topCell} \
          -rd top_cell=${topCell} \
          -rd thr=$NIX_BUILD_CORES \
          -rd threads=$NIX_BUILD_CORES \
          ${deckOptions} ${extra} \
          2>&1 | tee report/${suffix}.log || {
          S=''${PIPESTATUS[0]}
          echo "FAIL: KLayout DRC deck exited with status $S"
          exit 1
        }
        if ! grep -q "</report-database>" report/${suffix}.xml 2>/dev/null; then
          echo "FAIL: KLayout DRC deck wrote no complete report"
          exit 1
        fi
        N=$(grep -c "<value>" report/${suffix}.xml || true)
        if [ "$N" = 0 ]; then
          echo "PASS 0 ${suffix} clean" > status
        else
          echo "FAIL $N ${suffix} violations" > status
        fi
      '';
    };
  # An asix deck reports one item per violation, and the category names the rule.
  extraNode =
    { suffix, file }:
    mkCheck {
      name = "${name}-drc-klayout-${suffix}";
      nativeBuildInputs = [ klayout ];
      script = ''
        ${klayoutEnv}
        klayout -b -zz \
          -r "${file}" \
          -rd input="${gds}" \
          -rd report="$PWD/report/${suffix}.xml" \
          -rd topcell=${topCell} \
          -rd threads=$NIX_BUILD_CORES \
          2>&1 | tee report/${suffix}.log || {
          S=''${PIPESTATUS[0]}
          echo "FAIL: KLayout ${suffix} deck exited with status $S"
          exit 1
        }
        if ! grep -q "</report-database>" report/${suffix}.xml 2>/dev/null; then
          echo "FAIL: KLayout ${suffix} deck wrote no complete report"
          exit 1
        fi
        N=$(grep -c "<item>" report/${suffix}.xml || true)
        if [ "$N" = 0 ]; then
          echo "PASS 0 ${suffix} clean" > status
        else
          RULES=$(sed -n '/<items>/,$p' report/${suffix}.xml \
            | grep -o "<category>[^<]*" | sed "s/<category>//; s/'//g" | sort -u | tr '\n' ' ')
          echo "FAIL $N ${suffix} violations: $RULES" > status
        fi
      '';
    };
in
assert lib.assertMsg (
  allTables == [ ] || tables != [ ]
) "drcKlayout: the exclude list removes every deck tag of the PDK";
(
  if allTables == [ ] then
    { "drc-klayout-deck" = deckNode { suffix = "deck"; }; }
  else
    lib.listToAttrs (
      map (table: {
        name = "drc-klayout-${table}";
        value = deckNode {
          suffix = table;
          extra = "-rd decks=${table}";
        };
      }) tables
    )
)
// lib.mapAttrs' (n: file: {
  name = "drc-klayout-${n}";
  value = extraNode {
    suffix = n;
    inherit file;
  };
}) (pdk.klayoutExtraDrc or { })
