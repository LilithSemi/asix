# Full-chip XOR between the KLayout and Magic streamouts of the top cell.
{
  lib,
  mkCheck,
  klayout,
  common,
}:
{
  name,
  topCell,
  gdsA,
  gdsB,
  ignoreLayers ? [ ],
  tileSize ? "",
}:
mkCheck {
  inherit name;
  nativeBuildInputs = [ klayout ];
  script = ''
    ${common.klayoutEnv}
    klayout -b -zz -r ${../scripts/signoff/xor.drc} \
      -rd top_cell=${topCell} \
      -rd a=${gdsA} \
      -rd b=${gdsB} \
      -rd jobs=$NIX_BUILD_CORES \
      -rd rdb_out=$PWD/report/xor.xml \
      -rd ignore="${lib.concatStringsSep ";" ignoreLayers}" \
      -rd tilesize="${tileSize}" \
      2>&1 | tee report/xor.log || {
      S=''${PIPESTATUS[0]}
      echo "FAIL: KLayout exited with status $S"
      exit 1
    }
    COUNT=$(sed -n 's/^%OL_METRIC_I design__xor_difference__count //p' report/xor.log)
    if [ -z "$COUNT" ]; then
      echo "FAIL: XOR script printed no difference count"
      exit 1
    fi
    grep -E 'Running XOR for layer|^XOR differences:' report/xor.log \
      | paste - - | sed 's/.*layer \(.*\) ---.*XOR differences: /\1 /' > report/xor-layers.txt || true
    if [ "$COUNT" -eq 0 ]; then
      echo "PASS 0 no XOR differences" > status
    else
      echo "FAIL $COUNT XOR differences between KLayout and Magic streamout" > status
    fi
  '';
}
