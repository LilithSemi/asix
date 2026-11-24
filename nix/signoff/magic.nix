# Magic runner for signoff nodes. runMagic returns a shell snippet that runs
# one LibreLane Magic script with the PDK magicrc.
{ lib, magic-vlsi }:
{ pdk }:
let
  pdkRoot = "${pdk}/${pdk.pdkPath}";
  scripts = ../scripts/signoff;
in
{
  nativeBuildInputs = [ magic-vlsi ];
  inherit pdkRoot;

  # env is an attribute set of Tcl environment values. Shell variables in the
  # values expand when the snippet runs.
  runMagic =
    {
      name,
      script,
      env ? { },
    }:
    ''
      export HOME="$TMPDIR"
      export PDK_ROOT="${dirOf pdkRoot}" PDK="${pdk.variant}"
      export SCRIPTS_DIR="${scripts}" STEP_DIR="$PWD"
      cat > _env_${name}.tcl << EOF_ENV
      ${lib.concatStringsSep "\n" (lib.mapAttrsToList (k: v: "set ::env(${k}) {${v}}") env)}
      EOF_ENV
      _TCL_ENV_IN="$PWD/_env_${name}.tcl" _MAGIC_SCRIPT="${scripts}/magic/${script}" \
        magic -dnull -noconsole -rcfile "${pdkRoot}/${pdk.tech.magicrc}" \
        "${scripts}/magic/wrapper.tcl" < /dev/null 2>&1 | tee report/${name}.log || {
        S=''${PIPESTATUS[0]}
        echo "FAIL: magic exited with status $S"
        exit 1
      }
      ERR_RX='(DEF read.*\(Error\)|LEF read.*\(Error\)|Error while reading cell(?!.*Warning:)|Calma output error|is an abstract view)'
      if grep -Pq "$ERR_RX" report/${name}.log; then
        echo "FAIL: magic reported errors in ${name}"
        grep -P "$ERR_RX" report/${name}.log | head -20
        exit 1
      fi
    '';
}
