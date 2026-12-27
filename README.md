# GEO-SEO Toolkit for Google Antigravity

[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)
[![CI](https://github.com/crewles/geo-seo-antigravity/actions/workflows/ci.yml/badge.svg)](https://github.com/crewles/geo-seo-antigravity/actions/workflows/ci.yml)
[![Python 3.10+](https://img.shields.io/badge/Python-3.10+-3776AB.svg?logo=python&logoColor=white)](requirements.txt)
[![Antigravity Plugin](https://img.shields.io/badge/Google%20Antigravity-Native%20Plugin-1B6EF3.svg)](#quick-install)
[![Upstream](https://img.shields.io/badge/Port%20of-geo--seo--claude-orange.svg)](https://github.com/zubair-trabzada/geo-seo-claude)

**GEO-first, SEO-supported.** Native **Google Antigravity** plugin port of [`zubair-trabzada/geo-seo-claude`](https://github.com/zubair-trabzada/geo-seo-claude) — built to audit and optimize websites for AI search engines (**ChatGPT, Claude, Perplexity, Gemini, Google AI Overviews, Bing Copilot**) alongside traditional technical SEO.

Includes **16 skills**, **5 parallel subagents**, **7 Python CLI utilities**, JSON-LD schema templates, white-label config helpers, a CRM pipeline (CLI + Flask Web UI), and a **cross-platform PDF report generator** that works on Linux, macOS, and Windows without `pandoc` or macOS Chrome.

---

## Why This Port? (Improvements Over Upstream)

| Capability | Upstream `geo-seo-claude` | `geo-seo-antigravity` |
|---|---|---|
| Packaging | Loose `~/.claude/` files | Native Antigravity plugin bundle (`plugin.json`) — enable/disable/remove cleanly as one unit |
| Subagents | Claude Code `allowed-tools` | 5 native parallel subagents (`subagent: true`, `mainAgent: false`, explicit `tools:`) via `invoke_subagent` |
| Tool mapping | `WebFetch` / `Bash` instructions | Adapted for `fetch_page.py`, `search_web`, `run_command` |
| PDF reports | Requires `pandoc` + macOS Chrome path | Cross-platform Playwright Chromium pipeline (`generate_pdf_report.py`) — **no `pandoc` or macOS Chrome needed** |
| PDF safety & formatting | Raw HTML/JS + `$$` corruption risk | HTML sanitization, offline Chromium route blocking, CSS `@page` escaping, literal `$$` preservation, task-list checkboxes (`☐`/`☑`), temp-file safety |
| SSRF / Path Traversal | Unchecked sitemap/redirect fetches & PDF glob | DNS + IP SSRF guard on every redirect hop (`validate_public_http_url`), strict `is_relative_to` PDF guard, atomic JSON saves, XSS-escaped HTMX badges |
| `robots.txt` & parsing | Case-sensitive UA, `O(N²)` tag scan | RFC 9309 case-insensitive `User-agent`, inline `#` comment stripping, `urljoin` relative `Sitemap:`, `O(N)` block parsing |
| Updater (`geo-update`) | Overwrites `~/.claude/` silently | Safe diff-first workflow preserving Antigravity adaptations |
| Tests & CI | Minimal | Automated `unittest` security & regression suite running in GitHub Actions |

---

## Quick Install

### One-Command Install (Linux / macOS / Git Bash)

```bash
curl -fsSL https://raw.githubusercontent.com/crewles/geo-seo-antigravity/main/install.sh | bash
```

### Manual Install

```bash
git clone https://github.com/crewles/geo-seo-antigravity.git
cd geo-seo-antigravity
./install.sh
```

> Pass `--with-playwright` to install Playwright's Chromium browser automatically for PDF generation (`./install.sh --with-playwright`). If Chromium or Chrome is already installed locally (or in `~/.cache/ms-playwright/`), the installer detects and reuses it automatically.

The installer:
1. Checks `git` and Python 3.10+ (uses `uv` if available, otherwise stdlib `venv` + `pip`).
2. Copies the plugin bundle to `~/.gemini/config/plugins/geo-seo/` (override with `GEO_SEO_PLUGIN_DIR`).
3. Creates an isolated `.venv` and pins all script shebangs to it.
4. Verifies `plugin.json`, 16 skills, 5 subagents, templates, and interpreter.

### Uninstall

```bash
./uninstall.sh
```

Your prospect CRM data in `~/.geo-prospects/` is intentionally preserved.

---

## Usage in Antigravity

Once installed, Antigravity discovers **`geo-seo`** automatically from the next turn. Ask naturally or use shorthand triggers:

- *"Run a full GEO audit on `https://example.com`"* → orchestrates 5 parallel subagents and writes `GEO-AUDIT-REPORT.md`
- *"Give me a quick 60-second GEO snapshot of `https://example.com`"*
- *"Check AI crawler access and `robots.txt` on `https://example.com`"*
- *"Validate or generate `llms.txt` for `https://example.com`"*
- *"Score AI citability for `https://example.com/blog/guide`"*
- *"Audit and generate JSON-LD schema for `https://example.com`"*
- *"Generate a PDF report from `GEO-AUDIT-REPORT.md`"* → produces styled `GEO-REPORT.pdf`
- *"Add `example.com` to my prospect CRM"* / *"Create a proposal from the audit"* / *"Compare two audits"*

---

## Standalone CLI & Local CRM Web UI

All Python scripts are pinned to the plugin's isolated `.venv` after installation and can be executed directly:

```bash
PLUGIN="$HOME/.gemini/config/plugins/geo-seo"

# Fetch HTML, headers, JSON-LD, SSR check, robots.txt, llms.txt & sitemap (JSON output)
"$PLUGIN/scripts/fetch_page.py" https://example.com full
# modes: page | robots | llms | sitemap | blocks | full

# Passage-level AI citability scoring
"$PLUGIN/scripts/citability_scorer.py" https://example.com

# Validate or generate llms.txt
"$PLUGIN/scripts/llmstxt_generator.py" https://example.com validate
"$PLUGIN/scripts/llmstxt_generator.py" https://example.com generate

# Wikipedia/Wikidata API check + platform mention links
"$PLUGIN/scripts/brand_scanner.py" "Brand Name" example.com

# Convert Markdown audit report to styled PDF
"$PLUGIN/scripts/generate_pdf_report.py" GEO-AUDIT-REPORT.md -o GEO-REPORT.pdf

# Terminal CRM dashboard (rich) — reads ~/.geo-prospects/prospects.json
"$PLUGIN/scripts/crm_dashboard.py"
# options: --pipeline | --prospect PRO-001

# Local Flask + HTMX CRM Web UI (opens http://127.0.0.1:5050)
"$PLUGIN/scripts/webapp/app.py"
```

---

## Architecture

```text
geo-seo-antigravity/
├── plugin.json                        # Antigravity plugin manifest
├── install.sh / uninstall.sh          # Cross-platform installer (uses uv or venv)
├── requirements.txt                   # Isolated Python dependencies
├── skills/                            # 16 Antigravity skills
│   ├── geo/                           # Main orchestrator & router
│   ├── geo-audit/                     # Full audit + 5 parallel subagent dispatch
│   ├── geo-citability/                # Passage-level citation readiness scoring
│   ├── geo-crawlers/                  # AI crawler access (robots.txt, Content-Signal)
│   ├── geo-llmstxt/                   # llms.txt validation & generation
│   ├── geo-brand-mentions/            # Wikipedia/Wikidata, Reddit, YouTube, LinkedIn
│   ├── geo-platform-optimizer/        # ChatGPT, Perplexity, Google AIO, Gemini, Copilot
│   ├── geo-schema/                    # JSON-LD detection, validation & generation
│   ├── geo-technical/                 # Technical SEO, SSR, CWV, security headers
│   ├── geo-content/                   # Content quality & E-E-A-T
│   ├── geo-report/                    # Client-ready Markdown report
│   ├── geo-report-pdf/                # Cross-platform Playwright PDF report
│   ├── geo-prospect/                  # CRM-lite pipeline (~/.geo-prospects/)
│   ├── geo-proposal/                  # Auto-generated client proposals
│   ├── geo-compare/                   # Monthly delta tracking
│   └── geo-update/                    # Safe upstream update checker
├── agents/                            # 5 parallel Antigravity subagents
│   ├── geo-ai-visibility.md
│   ├── geo-platform-analysis.md
│   ├── geo-technical.md
│   ├── geo-content.md
│   └── geo-schema.md
├── scripts/                           # Hardened Python utilities
│   ├── fetch_page.py                  # SSRF-safe fetcher + RFC 9309 robots.txt parser
│   ├── citability_scorer.py           # Citability scoring engine
│   ├── brand_scanner.py               # Brand entity checks
│   ├── llmstxt_generator.py           # llms.txt validator/generator
│   ├── generate_pdf_report.py         # Offline Playwright Chromium PDF generator
│   ├── crm_dashboard.py               # Rich CLI dashboard
│   └── webapp/app.py                  # Flask + HTMX CRM Web UI
├── schema/                            # 6 JSON-LD templates
├── templates/                         # Styled HTML/CSS report templates
├── white-label/                       # White-label brand config helpers
└── tests/                             # Security & regression unittest suite
```

## Composite GEO Score Weights

| Category | Weight |
|---|---|
| AI Citability & Visibility | 25% |
| Brand Authority Signals | 20% |
| Content Quality & E-E-A-T | 20% |
| Technical Foundations | 15% |
| Structured Data (JSON-LD) | 10% |
| Platform Optimization | 10% |

---

## Development & Tests

```bash
bash -n install.sh uninstall.sh
python3 -m unittest discover -s tests -v
```

## Credits & License

Original toolkit and scoring methodology by **Zubair Trabzada** ([`geo-seo-claude`](https://github.com/zubair-trabzada/geo-seo-claude)), MIT License.  
Antigravity plugin adaptation, cross-platform PDF pipeline, installer, automated tests, and security hardening by **crewles** — see [LICENSE](LICENSE).
