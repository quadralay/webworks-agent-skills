# Workflow: Test Report Generation

Combines the entry-point, CSH, and browser-test results into one text report. Each JSON argument may be a JSON string or a file path.

```bash
INFO=$(bash scripts/detect-entry-point.sh <project.wep> [target])
CHROME=$(bash scripts/detect-chrome.sh)
TEST=$(node scripts/browser-test.js "$CHROME" "$(echo "$INFO" | jq -r .entry_url)")
CSH=$(python scripts/parse-url-maps.py "$(echo "$INFO" | jq -r .output_dir)/url_maps.xml")
python scripts/generate-report.py <project.wep> "$INFO" "$CSH" "$TEST"
```

Pass `parse-url-maps.py` without `--check` here; the report expects the plain topic array. The report's overall PASS/FAIL is the browser test's `success` (the `preload` signal). It does not check CSH links; run `workflows/csh-analysis.md` with `--check` for that. Show the user the report as printed.
