# Workflow: Test Report Generation

Combines the entry-point, CSH, and load-test results into one text report. Each JSON argument may be a JSON string or a file path.

```bash
INFO=$(bash scripts/detect-entry-point.sh <project.wep> [target])
TEST=$(py -3 scripts/look-around.py "$(echo "$INFO" | jq -r .output_dir)" --load-test --entry "$(echo "$INFO" | jq -r .entry_point)")
CSH=$(python scripts/parse-url-maps.py "$(echo "$INFO" | jq -r .output_dir)/url_maps.xml")
python scripts/generate-report.py <project.wep> "$INFO" "$CSH" "$TEST"
```

Pass `parse-url-maps.py` without `--check` here; the report expects the plain topic array. The report's overall PASS/FAIL is the load test's `success` (the `preload` signal). It does not check CSH links; run `workflows/csh-analysis.md` with `--check` for that. Show the user the report as printed.
