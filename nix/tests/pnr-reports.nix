# The pnr-reports node passes on clean PnR outputs and fails on a report_failed marker.
{
  asix,
  callPackage,
  runCommand,
}:
let
  clean = runCommand "pnr-clean" { } "mkdir -p $out && touch $out/top_final.def";
  failed = runCommand "pnr-failed" { } ''
    mkdir -p $out
    echo "A report failed: no clock" > $out/top.report_failed
  '';
  node =
    pnrDirs:
    callPackage ../signoff/pnrReports.nix { inherit (asix) mkCheck; } {
      name = "pnr-reports-test";
      inherit pnrDirs;
    };
  pass = node [ clean ];
  fail = node [
    clean
    failed
  ];
in
runCommand "asix-pnr-reports" { } ''
  case "$(cat ${pass}/status)" in
    PASS*) ;;
    *) echo "clean dirs did not pass: $(cat ${pass}/status)" >&2; exit 1 ;;
  esac
  case "$(cat ${fail}/status)" in
    "FAIL 1 PnR report failed in top.report_failed") ;;
    *) echo "marker did not fail: $(cat ${fail}/status)" >&2; exit 1 ;;
  esac
  grep -q "no clock" ${fail}/report/top.report_failed
  cat ${pass}/status ${fail}/status > $out
''
