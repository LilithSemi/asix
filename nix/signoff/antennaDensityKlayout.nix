# Full-chip KLayout antenna and density nodes. A node exists when the PDK lists deck tags for it.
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
let
  pdkRoot = "${pdk}/${pdk.pdkPath}";
  deck = pdk.tech.klayoutDrcDeck or null;
  deckOptions = lib.concatStringsSep " " (
    lib.mapAttrsToList (k: v: "-rd ${k}=${v}") (pdk.klayoutDrcOptions or { })
  );
  inherit (common) klayoutEnv;

  node =
    { suffix, tags }:
    mkCheck {
      name = "${name}-${suffix}-klayout";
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
          ${deckOptions} -rd decks=${lib.concatStringsSep "," tags} \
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
  antennaTags = pdk.klayoutAntennaDecks or [ ];
  densityTags = pdk.klayoutDensityDecks or [ ];
in
lib.optionalAttrs (deck != null && antennaTags != [ ]) {
  "antenna-klayout" = node {
    suffix = "antenna";
    tags = antennaTags;
  };
}
// lib.optionalAttrs (deck != null && densityTags != [ ]) {
  "density-klayout" = node {
    suffix = "density";
    tags = densityTags;
  };
}
