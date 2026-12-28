# The precheck program of the fab, run on the final GDS. The program is the fab's own LibreLane
# based flow: it checks the die, fills the ID cells, and runs the density, antenna, Magic and KLayout
# checks. nixpkgs pins click below the version that its own librelane needs, and newer nixpkgs ships
# deprecated 3, above the librelane pin. Both pins are relaxed.
{
  lib,
  mkCheck,
  klayout,
  magic-vlsi,
  python3,
  librelane,
  pdk-ciel,
}:
{
  name,
  pdk,
  precheck,
  gds,
  topCell,
  slot,
}:
let
  ll =
    (librelane.override {
      pdk-ciel = pdk-ciel.overridePythonAttrs (_: {
        pythonRelaxDeps = [ "click" ];
      });
    }).overridePythonAttrs
      (old: {
        pythonRelaxDeps = (old.pythonRelaxDeps or [ ]) ++ [ "deprecated" ];
      });
  py = python3.withPackages (
    ps:
    ll.propagatedBuildInputs
    ++ [
      ps.qrcode
      ps.pillow
      ps.click
    ]
  );
in
mkCheck {
  inherit name;
  nativeBuildInputs = [
    klayout
    magic-vlsi
  ];
  script = ''
    mkdir -p run
    export HOME="$TMPDIR" QT_QPA_PLATFORM=offscreen
    export PATH="${py}/bin:$PATH" PYTHONPATH="${ll}/${python3.sitePackages}"
    export PDK_ROOT="${pdk}/${dirOf pdk.pdkPath}" PDK="${pdk.variant}"
    RC=0
    ${py}/bin/python3 ${precheck.src}/precheck.py \
      --input "${gds}" \
      --top ${topCell} \
      --slot ${slot} \
      --id ${precheck.id} \
      ${lib.optionalString (precheck.cob or false) "--cob"} \
      --dir "$PWD/run" \
      --threads "$(( NIX_BUILD_CORES > 0 ? NIX_BUILD_CORES : 1 ))" \
      --skip KLayout.Render \
      > report/precheck.log 2>&1 || RC=$?
    if [ -d run ]; then
      find run -type f \( -name '*.log' -o -name '*.json' -o -name '*.xml' -o -name '*.lyrdb' -o -name '*.rpt' \) \
        | while read -r f; do mkdir -p "report/$(dirname "$f")" && cp "$f" "report/$f"; done
    fi
    # The program wraps its log lines to the terminal width and puts a source tag at the right edge
    tr '\n' ' ' < report/precheck.log | tr -s ' ' > report/precheck.flat
    if [ "$RC" = 0 ] && grep -q "Precheck successfully completed" report/precheck.flat; then
      echo "PASS 0 fab precheck passed" > status
    elif grep -q "The precheck failed with the following" report/precheck.flat; then
      REASON=$(sed 's/.*exception: *//; s/ subprocess.*//' report/precheck.flat | cut -c1-200)
      echo "FAIL 1 $REASON" > status
    else
      tail -20 report/precheck.log
      echo "FAIL: the precheck program crashed"
      exit 1
    fi
  '';
}
