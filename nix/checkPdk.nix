# Fails when a path that the PDK passthru names is missing.
{ lib, runCommand }:
pdk:
let
  root = "${pdk}/${pdk.pdkPath}";
  cellRef = "${root}/libs.ref/${pdk.cellLib}";
  paths = [
    "${cellRef}/lib/${pdk.cellLib}__${pdk.libCorner}.lib"
    "${cellRef}/${pdk.techLef}"
    "${cellRef}/lef"
    "${cellRef}/gds"
    "${cellRef}/spice"
  ]
  ++ lib.optional (pdk.ioLib != null) "${root}/libs.ref/${pdk.ioLib}"
  ++ lib.optional (pdk.sramLib != null) "${root}/libs.ref/${pdk.sramLib}"
  ++ lib.mapAttrsToList (_: p: "${root}/${p}") (lib.filterAttrs (_: p: p != null) pdk.tech);
in
runCommand "asix-check-pdk-${pdk.variant}" { } ''
  for p in ${lib.escapeShellArgs paths}; do
    if [ ! -e "$p" ]; then
      echo "checkPdk: missing $p" >&2
      exit 1
    fi
  done
  touch $out
''
