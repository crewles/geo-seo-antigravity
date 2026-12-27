# Security & Transparency Policy

This document describes exactly what **GEO-SEO Toolkit for Google Antigravity** installs, touches, accesses over the network, and protects against — so you can audit every claim before installing.

## Core Guarantees

- **Zero background execution:** No `hooks.json`, no `mcp_config.json`, no `sidecars/`, no cron jobs, no systemd services, and no daemon processes.
- **Zero edits to host configuration:** Never modifies `~/.gemini/config/config.json`, shell rc files (`~/.bashrc`, `~/.zshrc`, etc.), or system Python `site-packages`. Never calls `sudo`.
- **Zero telemetry / zero secrets required:** No analytics, no tracking, no phone-home requests, and no API keys required.
- **Contained inside one directory:** Everything lives inside `~/.gemini/config/plugins/geo-seo/` (or your `GEO_SEO_PLUGIN_DIR`). Deleting it via `./uninstall.sh` removes the entire plugin cleanly.

---

## Exact Filesystem & Network Footprint

| Phase | Filesystem writes | Network activity |
|---|---|---|
| **Install (`./install.sh --dry-run`)** | **None** | **None** |
| **Install (`./install.sh --no-venv`)** | `~/.gemini/config/plugins/geo-seo/` only (Markdown, JSON schemas, HTML/CSS templates, scripts) | None (local checkout) or `git clone` from `github.com/crewles/geo-seo-antigravity` |
| **Install (`./install.sh`)** | `~/.gemini/config/plugins/geo-seo/` including isolated `.venv/` | PyPI packages listed in [requirements.txt](requirements.txt); optional Playwright Chromium download only with `--with-playwright` or interactive `y` |
| **Runtime (Audit / CLI)** | Only report files you request (e.g., `GEO-AUDIT-REPORT.md`, `GEO-REPORT.pdf`), or `~/.geo-prospects/` if you explicitly use CRM skills (`geo-prospect`, `geo-proposal`, `geo-compare`) | Only the target URL(s) you ask to audit (`http`/`https` public IPs only), plus public Wikipedia/Wikidata search APIs during brand-mention checks |
| **Runtime (Optional CRM Web UI)** | `~/.geo-prospects/prospects.json` (atomic temp-file + `os.replace`) | Binds strictly to `127.0.0.1:5050` (localhost only; not exposed to LAN/internet) |
| **Uninstall (`./uninstall.sh`)** | Deletes **only** the verified `geo-seo` plugin directory (checks `plugin.json` contains `"name": "geo-seo"` first) | **None** |

---

## Subagent Permissions

The 5 parallel subagents (`agents/geo-*.md`) run with `subagent: true` and `mainAgent: false` using Antigravity's native tool list:

- `read_file`, `write_file`, `edit_file` — read templates/reports and save audit Markdown outputs
- `run_command`, `manage_task` — run bundled Python audit scripts (`fetch_page.py`, `citability_scorer.py`, `llmstxt_generator.py`, `brand_scanner.py`, `generate_pdf_report.py`)
- `search_web` — check brand presence and AI-cited mentions

Antigravity's own permission prompts, workspace boundaries, and approval controls remain fully enforced for every tool call.

---

## Built-In Security Controls

1. **SSRF Protection (`scripts/fetch_page.py`, `llmstxt_generator.py`, `citability_scorer.py`)**
   - `validate_public_http_url()` restricts schemes to `http`/`https`, resolves DNS, and blocks loopback, private, link-local (including cloud metadata `169.254.169.254`), multicast, reserved, and unspecified IP addresses.
   - `safe_http_get()` validates **every redirect hop** manually (`allow_redirects=False`), preventing redirect-based SSRF.
   - `llmstxt_generator.py` enforces same-origin (`allowed_netloc`) when crawling internal links for `llms-full.txt`.
2. **Offline, Sanitized PDF Generation (`scripts/generate_pdf_report.py`)**
   - `sanitize_body_html()` removes dangerous tags (`script`, `iframe`, `object`, `embed`, `style`, `svg`, `math`, forms), inline `on*` event handlers, inline `style`, and unsafe URL schemes (`javascript:`, `file:`, `data:`).
   - Metadata injected into `<style>` / `@page` uses `css_escape_string()` to block CSS breakout and `</style>` injection; literal `$$` inside report text/code is preserved safely.
   - Playwright runs with `offline=True` and `page.route("**/*", ...)` aborting every request except the single temporary HTML file being printed.
   - Prefers Chromium's built-in sandbox; if the host environment disallows sandboxing, falls back to `--no-sandbox` **with a visible notice on `stderr`** while offline route blocking remains active.
   - Uses `tempfile.NamedTemporaryFile` for intermediate HTML so an existing `GEO-REPORT.html` is never overwritten or deleted.
3. **CRM Web UI Hardening (`scripts/webapp/app.py`)**
   - Binds explicitly to `host="127.0.0.1"`, port `5050`.
   - `find_pdf()` validates prospect domains (`^[A-Za-z0-9._-]+$`, rejects `..`) and enforces `resolved.is_relative_to(PROPOSALS_DIR.resolve())` against path traversal.
   - `save_prospects()` writes atomically via temp file + `os.replace`.
   - `update_status()` escapes values via `markupsafe.escape` and avoids `KeyError` on unknown statuses.
4. **Safe Installer & Uninstaller (`install.sh`, `uninstall.sh`)**
   - Refuse empty, relative, system, or parent config directories (`/`, `/tmp`, `$HOME`, `~/.gemini`, `~/.gemini/config`, `~/.gemini/config/plugins`).
   - `uninstall.sh` verifies `plugin.json` contains `"name": "geo-seo"` before deleting anything.
   - Both scripts support `--dry-run` and pass `shellcheck` + `bash -n` in CI.
   - Remote installation supports pinned refs via `--ref <tag>` (e.g., `--ref v2.0.1`).

---

## Audit & Verify Before Installing

```bash
git clone https://github.com/crewles/geo-seo-antigravity.git
cd geo-seo-antigravity

# 1. Preview every action without writing anything
./install.sh --dry-run

# 2. Verify shell scripts & run the automated security/regression suite
bash -n install.sh uninstall.sh
python3 -m unittest discover -s tests -v

# 3. Choose your install mode:
./install.sh --no-venv           # Markdown skills/agents only (zero pip installs)
./install.sh                     # Full install with isolated .venv
./install.sh --with-playwright   # Full install + Chromium for PDF reports
```

---

## Reporting a Vulnerability

Please report security issues privately via **GitHub Security Advisories** on [`crewles/geo-seo-antigravity`](https://github.com/crewles/geo-seo-antigravity/security/advisories/new) instead of opening a public issue.
