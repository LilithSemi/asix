# A copy of the GDS for the DRC nodes, read with the layer map of the fab. The wafer.space precheck
# reads the dummy layers as the active layers before its checks, so the fill gets the active rules.
{
  runCommand,
  klayout,
  common,
}:
{
  name,
  gds,
  topCell,
  layerMap,
}:
let
  maps = builtins.concatStringsSep "\n" (
    builtins.genList (
      i:
      let
        m = builtins.elemAt layerMap i;
      in
      "lm.map(pya.LayerInfo(${toString m.from.layer}, ${toString m.from.datatype}), ${toString i}, pya.LayerInfo(${toString m.to.layer}, ${toString m.to.datatype}))"
    ) (builtins.length layerMap)
  );
in
runCommand name { nativeBuildInputs = [ klayout ]; } ''
  ${common.klayoutEnv}
  cat > map.py << 'PYEOF'
  import os

  import pya

  lm = pya.LayerMap()
  ${maps}
  options = pya.LoadLayoutOptions()
  options.set_layer_map(lm, True)
  ly = pya.Layout()
  ly.read(os.environ["GDS_IN"], options)
  ly.write(os.environ["GDS_OUT"])
  PYEOF
  mkdir -p $out
  GDS_IN="${gds}" GDS_OUT="$out/${topCell}.gds" klayout -b -r map.py
  test -s "$out/${topCell}.gds"
''
