# Fails when a PnR flow wrote a <top>.report_failed marker. The flow writes it when a
# report after write_def fails, so the DEF and netlist stay but the reports are not complete.
{ mkCheck }:
{ name, pnrDirs }:
mkCheck {
  inherit name;
  script = ''
    n=0
    reasons=""
    for d in ${toString pnrDirs}; do
      for f in "$d"/*.report_failed; do
        [ -f "$f" ] || continue
        n=$((n + 1))
        b=$(basename "$f")
        cp "$f" "report/$b"
        echo "== $b"
        cat "$f"
        reasons="$reasons $b"
      done
    done
    if [ "$n" -eq 0 ]; then
      echo "PASS 0 no PnR report failed" > status
    else
      echo "FAIL $n PnR report failed in$reasons" > status
    fi
  '';
}
