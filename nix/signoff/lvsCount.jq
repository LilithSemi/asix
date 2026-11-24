# Sums the six LVS error counts the same way as LibreLane Checker.LVS.
def minlen: [(.[0] | length), (.[1] | length)] | min;
def pairs: . as $p | [range(0; $p | minlen)] | map([$p[0][.], $p[1][.]]);
last as $top
| ([.[] | (.properties // []) | length] | add // 0) as $property
| (($top.badnets // []) | length) as $badnets
| (($top.badelements // []) | length) as $badelems
| ((($top.nets // [0, 0]) | .[0] - .[1]) | fabs) as $nets
| ([($top.devices // [[], []]) | pairs[] | ((.[0][1] - .[1][1]) | fabs)] | add // 0) as $devices
| ([($top.pins // [[], []]) | pairs[]
    | map(ascii_downcase | sub("!$"; "")) as $n
    | select($n[0] != $n[1] and $n[0] != "(no pin)" and $n[1] != "(no pin)")] | length) as $pins
| $property + $badnets + $badelems + $nets + $devices + $pins
