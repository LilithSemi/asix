# Joins check nodes into one result. Fails when a gating node reports FAIL.
{ lib, stdenvNoCC }:
{
  name,
  nodes,
  gating,
}:
assert lib.assertMsg (lib.all (
  g: builtins.hasAttr g nodes
) gating) "collect: gating names a missing node";
stdenvNoCC.mkDerivation {
  inherit name;
  dontUnpack = true;

  buildPhase = ''
    runHook preBuild
    mkdir -p $out
    : > $out/summary
    RESULT=PASS
    ${lib.concatStringsSep "\n" (
      lib.mapAttrsToList (
        n: node:
        let
          isGating = lib.elem n gating;
        in
        ''
          ln -s ${node} $out/${n}
          LINE=$(head -n1 ${node}/status)
          echo "${n} ${if isGating then "yes" else "no"} $LINE" >> $out/summary
          ${lib.optionalString isGating ''
            case "$LINE" in PASS|PASS\ *) ;; *) RESULT=FAIL ;; esac
          ''}
        ''
      ) nodes
    )}
    echo $RESULT > $out/result
    cat $out/summary
    if [ "$RESULT" = FAIL ]; then
      echo "FAIL: a gating check failed" >&2
      exit 1
    fi
    runHook postBuild
  '';

  dontInstall = true;
}
