# Shell snippets that point the flow scripts at the PDK libraries.
{ lib }:
{
  pdk,
  cellLib,
  libCorner,
  techLef,
}:
rec {
  pdkPath = "${pdk}/${pdk.pdkPath or ""}";
  libsRef = "${pdkPath}/libs.ref/${cellLib}";

  resolveTechLef = ''
    TECH_LEF="${libsRef}/${techLef}"
    if [ ! -f "$TECH_LEF" ]; then
      echo "tech LEF '${techLef}' not found in ${libsRef}" >&2
      exit 1
    fi
  '';

  exportLibDirs = ''
    export LIB_CORNER="${libCorner}"
    ${lib.optionalString ((pdk.ioLib or null) != null) ''
      export IO_DIR="${pdkPath}/libs.ref/${pdk.ioLib}" IO_LIB_NAME="${pdk.ioLib}"
    ''}
    ${lib.optionalString ((pdk.sramLib or null) != null) ''
      export SRAM_DIR="${pdkPath}/libs.ref/${pdk.sramLib}" SRAM_LIB_NAME="${pdk.sramLib}"
    ''}
  '';
}
