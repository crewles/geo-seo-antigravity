---
name: geo-report-pdf
description: >-
  Generate a professional styled PDF report from a GEO audit report (GEO-AUDIT-REPORT.md)
  using the bundled cross-platform Playwright Chromium pipeline (no pandoc or macOS Chrome
  required). Produces a client-ready PDF with dark navy cover page, GEO score badge,
  color-coded score tables, severity-tagged findings, and page breaks.
---

# GEO PDF Report Generator (Antigravity Cross-Platform Pipeline)

## How It Works

Uses the bundled Python generator `~/.gemini/config/plugins/geo-seo/scripts/generate_pdf_report.py` running in the plugin's isolated `.venv` (Python `markdown` + Playwright headless Chromium):

1. Reads `GEO-AUDIT-REPORT.md` (or any specified Markdown audit report)
2. Automatically extracts cover metadata from the report headers (brand name, domain, GEO score, rating label, audit date, business type, locations, CMS/platform)
3. Renders Markdown to HTML inside `~/.gemini/config/plugins/geo-seo/templates/geo-report-template.html` with inlined `~/.gemini/config/plugins/geo-seo/templates/geo-report-style.css`
4. Executes the template's color-coding & severity-tagging JS inside headless Chromium and prints `GEO-REPORT.pdf` (A4, print backgrounds enabled)

No system `pandoc` or macOS Google Chrome installation is required.

## Workflow

### Step 1: Check for audit report

Verify `GEO-AUDIT-REPORT.md` (or the user-specified `.md` report) exists in the current directory. If absent, run a `geo-audit` first.

### Step 2: Generate the PDF

Run the bundled generator via `run_command`:

```bash
~/.gemini/config/plugins/geo-seo/scripts/generate_pdf_report.py \
  GEO-AUDIT-REPORT.md \
  -o GEO-REPORT.pdf
```

The script automatically parses cover metadata (`brand_name`, `domain`, `geo_score`, `score_label`, `date`, `business_type`, `locations`, `platform`) from the top of `GEO-AUDIT-REPORT.md`.

If any cover metadata field is missing or needs override, pass explicit flags:

```bash
~/.gemini/config/plugins/geo-seo/scripts/generate_pdf_report.py \
  GEO-AUDIT-REPORT.md \
  -o GEO-REPORT.pdf \
  --brand-name "Example Corp" \
  --domain "example.com" \
  --geo-score "68" \
  --score-label "Fair" \
  --date "2026-12-27" \
  --business-type "SaaS" \
  --locations "Global" \
  --platform "Next.js"
```

Add `--keep-html` if you also want to save the standalone `GEO-REPORT.html` preview next to the PDF.

### Step 3: Report completion

Tell the user:
- Exact path to the generated `GEO-REPORT.pdf` (clickable `file://` link)
- File size in KB
- Any cover fields that were missing and omitted

## What the PDF Contains

- **Cover page** — Dark navy gradient, brand name, domain, GEO score badge, audit date, business type, locations, platform
- **Color-coded score tables** — Cells containing `XX/100` are color-coded: ≥80 green, ≥65 blue, ≥50 amber, ≥35 orange, <35 red
- **Severity-tagged findings** — `h3` headings containing Critical / High / Medium / Low get colored left-border callout blocks
- **Automatic section page breaks** — Major sections (High Priority, Medium Priority, Generated Schema, 90-Day Roadmap, Component Score) break onto new pages
- **Styled code blocks** — JSON-LD templates render in a dark monospace block
- **Page footer** — Brand name · GEO Audit + page numbers via CSS `@page`

## Customizing the Report

- **Colors / typography:** `~/.gemini/config/plugins/geo-seo/templates/geo-report-style.css`
- **Cover layout / score thresholds / page breaks:** `~/.gemini/config/plugins/geo-seo/templates/geo-report-template.html`
- **White-label config helpers:** `~/.gemini/config/plugins/geo-seo/white-label/brand_config.py`

## Troubleshooting

| Problem | Fix |
|---|---|
| `No Chromium/Chrome binary found` | Run `~/.gemini/config/plugins/geo-seo/.venv/bin/python3 -m playwright install chromium` |
| Cover metadata missing | Pass `--brand-name`, `--domain`, `--geo-score`, `--score-label`, `--date` explicitly |
| Want to inspect rendered HTML | Re-run with `--keep-html` and open the resulting `.html` file |
