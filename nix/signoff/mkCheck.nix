# A signoff check node. The script runs in a scratch directory that has a
# report/ directory and must write a status file.
{ lib, stdenvNoCC }:
{
  name,
  nativeBuildInputs ? [ ],
  extraFiles ? [ ],
  script,
}:
stdenvNoCC.mkDerivation {
  inherit name nativeBuildInputs;
  dontUnpack = true;

  buildPhase = ''
    runHook preBuild
    mkdir -p report
    ${script}
    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall
    if [ ! -f status ]; then
      echo "FAIL: check ${name} wrote no status" >&2
      exit 1
    fi
    mkdir -p $out
    cp status $out/status
    cp -r report $out/report
    ${lib.concatMapStringsSep "\n" (f: "cp ${f} $out/") extraFiles}
    runHook postInstall
  '';
}
