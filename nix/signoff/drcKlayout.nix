# Full-chip KLayout DRC nodes: one node per deck tag in drcTables, or the whole deck.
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
}:
assert lib.assertMsg (
  pdk.tech.klayoutDrcDeck or null != null
) "mkVerify: drc = [ \"klayout\" ] needs pdk.tech.klayoutDrcDeck, which this PDK does not set";
let
  pdkRoot = "${pdk}/${pdk.pdkPath}";
  deck = pdk.tech.klayoutDrcDeck or null;
  tables = pdk.drcTables or [ ];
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
        if [ ! -f report/${suffix}.xml ]; then
          echo "FAIL: KLayout DRC deck wrote no report"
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
in
(
  if tables == [ ] then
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
