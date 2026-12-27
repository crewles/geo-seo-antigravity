---
name: geo
description: >-
  GEO-first SEO analysis tool for Antigravity. Optimizes websites for AI-powered search
  engines (ChatGPT, Claude, Perplexity, Gemini, Google AI Overviews) while maintaining
  traditional SEO foundations. Performs full GEO audits with 5 parallel subagents,
  citability scoring, AI crawler analysis, llms.txt generation, brand mention scanning,
  platform-specific optimization, schema markup, technical SEO, content quality (E-E-A-T),
  CRM prospect tracking, and styled PDF reports. Use when user says "geo", "GEO audit",
  "AI search", "AI visibility", "citability", "llms.txt", "GEO report", or gives a URL
  for GEO/AI-search analysis.
---

# GEO-SEO Analysis Tool — Antigravity Plugin

> **Philosophy:** GEO-first, SEO-supported. AI search is eating traditional search.
> This tool optimizes for where traffic is going, not where it was.

All plugin assets live under `~/.gemini/config/plugins/geo-seo/`:
- Utility scripts (self-executable via isolated `.venv`): `~/.gemini/config/plugins/geo-seo/scripts/`
- JSON-LD schema templates: `~/.gemini/config/plugins/geo-seo/schema/`
- Report HTML/CSS templates: `~/.gemini/config/plugins/geo-seo/templates/`
- White-label brand config: `~/.gemini/config/plugins/geo-seo/white-label/`
- Isolated Python interpreter: `~/.gemini/config/plugins/geo-seo/.venv/bin/python3`

---

## Quick Reference (Natural Language or Shorthand)

Users in Antigravity can ask naturally (e.g., *"Run a full GEO audit on https://example.com"*) or use the shorthand commands below:

| Shorthand | Sub-Skill | What It Does |
|-----------|-----------|--------------|
| `/geo audit <url>` | `geo-audit` | Full GEO + SEO audit with 5 parallel subagents |
| `/geo page <url>` | `geo-citability`, `geo-schema`, `geo-technical` | Deep single-page GEO analysis |
| `/geo citability <url>` | `geo-citability` | Score content for AI citation readiness |
| `/geo crawlers <url>` | `geo-crawlers` | Check AI crawler access (`robots.txt`, headers, Content-Signal) |
| `/geo llmstxt <url>` | `geo-llmstxt` | Analyze or generate `llms.txt` file |
| `/geo brands <url>` | `geo-brand-mentions` | Scan brand mentions across AI-cited platforms |
| `/geo platforms <url>` | `geo-platform-optimizer` | Platform-specific optimization (ChatGPT, Perplexity, Google AIO) |
| `/geo schema <url>` | `geo-schema` | Detect, validate, and generate structured data (JSON-LD) |
| `/geo technical <url>` | `geo-technical` | Traditional technical SEO + SSR/CWV audit |
| `/geo content <url>` | `geo-content` | Content quality and E-E-A-T assessment |
| `/geo report <url>` | `geo-report` | Generate client-ready GEO Markdown deliverable |
| `/geo report-pdf [file]` | `geo-report-pdf` | Generate professional styled PDF report (via Playwright Chromium) |
| `/geo quick <url>` | `geo` | 60-second GEO visibility snapshot |
| `/geo prospect <cmd>` | `geo-prospect` | CRM-lite: manage prospects in `~/.geo-prospects/` |
| `/geo proposal <domain>` | `geo-proposal` | Auto-generate client proposal from audit data |
| `/geo compare <domain>` | `geo-compare` | Monthly delta report showing score improvements |
| `/geo update` | `geo-update` | Check upstream updates from `zubair-trabzada/geo-seo-claude` |

---

## Bundled Python Utilities

Run directly via `run_command` (all scripts are pinned to the plugin's isolated `.venv`):

| Script | Purpose | Example |
|--------|---------|---------|
| `fetch_page.py` | Fetch HTML, headers, JSON-LD, SSR check, `robots.txt`, `llms.txt`, sitemap crawl | `~/.gemini/config/plugins/geo-seo/scripts/fetch_page.py https://example.com page` (modes: `page`, `robots`, `llms`, `sitemap`, `blocks`, `full`) |
| `citability_scorer.py` | Automated passage-level AI citability scoring | `~/.gemini/config/plugins/geo-seo/scripts/citability_scorer.py https://example.com` |
| `brand_scanner.py` | Brand entity & mention scanning helpers | `~/.gemini/config/plugins/geo-seo/scripts/brand_scanner.py "Brand Name" example.com` |
| `llmstxt_generator.py` | Validate or generate `llms.txt` | `~/.gemini/config/plugins/geo-seo/scripts/llmstxt_generator.py https://example.com validate` (or `generate`) |
| `generate_pdf_report.py` | Convert `GEO-AUDIT-REPORT.md` to styled `GEO-REPORT.pdf` | `~/.gemini/config/plugins/geo-seo/scripts/generate_pdf_report.py GEO-AUDIT-REPORT.md -o GEO-REPORT.pdf` |
| `crm_dashboard.py` | Terminal CRM pipeline dashboard (`~/.geo-prospects/`) | `~/.gemini/config/plugins/geo-seo/scripts/crm_dashboard.py` |

---

## Orchestration Logic

### Full Audit (`/geo audit <url>`)

**Phase 1: Discovery (Sequential)**
1. Run `~/.gemini/config/plugins/geo-seo/scripts/fetch_page.py <url> full` via `run_command` to capture homepage HTML, headers, JSON-LD, `robots.txt`, `llms.txt`, and key sitemap/internal URLs (up to 50 pages).
2. Detect business type (SaaS, Local Business, E-commerce, Publisher, Agency/Services, Hybrid).
3. Save discovery summary so all subagents share the same URL list and detected business context.

**Phase 2: Parallel Analysis (Delegate via `invoke_subagent`)**
Launch all 5 specialized subagents simultaneously in a single turn using `invoke_subagent`:

| `TypeName` | Role | Responsibility |
|------------|------|----------------|
| `geo-ai-visibility` | `GEO AI Visibility Analyst` | Citability scoring, AI crawlers, `llms.txt`, brand mentions |
| `geo-platform-analysis` | `GEO Platform Analyst` | Platform-specific optimization (ChatGPT, Perplexity, Google AIO, Gemini, Copilot) |
| `geo-technical` | `GEO Technical Auditor` | Technical SEO, Core Web Vitals, SSR, crawlability, security, mobile |
| `geo-content` | `GEO Content Auditor` | Content quality, E-E-A-T, readability, freshness, topical authority |
| `geo-schema` | `GEO Schema Specialist` | JSON-LD schema detection, validation, and generation |

Pass each subagent the target URL, detected business type, key discovered URLs, and ask it to return its structured score (0–100) and prioritized findings.

**Phase 3: Synthesis (Sequential)**
1. Collect all 5 subagent reports once they finish.
2. Calculate composite GEO Score (0–100) using the weights below.
3. Generate prioritized action plan (Critical / High / Medium / Low + Quick Wins + 30/90-day roadmap).
4. Write `GEO-AUDIT-REPORT.md` (and optionally convert to `GEO-REPORT.pdf` via `generate_pdf_report.py`).

### Scoring Methodology

| Category | Weight | Measured By |
|----------|--------|-------------|
| AI Citability & Visibility | 25% | Passage scoring, answer block quality, AI crawler access |
| Brand Authority Signals | 20% | Mentions on Reddit, YouTube, Wikipedia, LinkedIn; entity presence |
| Content Quality & E-E-A-T | 20% | Expertise signals, original data, author credentials |
| Technical Foundations | 15% | SSR, Core Web Vitals, crawlability, mobile, security |
| Structured Data | 10% | Schema completeness, JSON-LD validation, rich result eligibility |
| Platform Optimization | 10% | Platform-specific readiness (Google AIO, ChatGPT, Perplexity) |

---

## Business Type Detection

| Type | Signals |
|------|---------|
| **SaaS** | Pricing page, "Sign up", "Free trial", `/app`, `/dashboard`, API docs |
| **Local Business** | Phone number, address, "Near me", Google Maps embed, service area |
| **E-commerce** | Product pages, cart, "Add to cart", price elements, Product schema |
| **Publisher** | Blog, articles, bylines, publication dates, Article schema |
| **Agency** | Portfolio, case studies, "Our services", client logos, testimonials |
| **Other** | Default — apply general GEO best practices |

Adjust recommendations based on detected type. Local businesses need `LocalBusiness` schema and Google Business Profile optimization; SaaS needs `SoftwareApplication` schema and comparison pages; E-commerce needs `Product` schema and review aggregation.

---

## Output Files

| Workflow | Output File |
|----------|-------------|
| Full audit (`geo-audit`) | `GEO-AUDIT-REPORT.md` |
| Single page (`geo page`) | `GEO-PAGE-ANALYSIS.md` |
| Citability (`geo-citability`) | `GEO-CITABILITY-SCORE.md` |
| Crawlers (`geo-crawlers`) | `GEO-CRAWLER-ACCESS.md` |
| `llms.txt` (`geo-llmstxt`) | `llms.txt` |
| Brand mentions (`geo-brand-mentions`) | `GEO-BRAND-MENTIONS.md` |
| Platforms (`geo-platform-optimizer`) | `GEO-PLATFORM-OPTIMIZATION.md` |
| Schema (`geo-schema`) | `GEO-SCHEMA-REPORT.md` + generated JSON-LD |
| Technical (`geo-technical`) | `GEO-TECHNICAL-AUDIT.md` |
| Content (`geo-content`) | `GEO-CONTENT-ANALYSIS.md` |
| Client report (`geo-report`) | `GEO-CLIENT-REPORT.md` |
| PDF report (`geo-report-pdf`) | `GEO-REPORT.pdf` |
| Quick snapshot (`geo quick`) | Inline summary (no file) |
| Prospect CRM (`geo-prospect`) | `~/.geo-prospects/prospects.json` |
| Proposal (`geo-proposal`) | `~/.geo-prospects/proposals/<domain>-proposal-<date>.md` |
| Monthly compare (`geo-compare`) | `~/.geo-prospects/reports/<domain>-monthly-<YYYY-MM>.md` |

---

## PDF Report Generation

Convert `GEO-AUDIT-REPORT.md` into a styled PDF with one command (no `pandoc` or macOS Chrome required — uses Playwright Chromium + bundled HTML/CSS templates):

```bash
~/.gemini/config/plugins/geo-seo/scripts/generate_pdf_report.py \
  GEO-AUDIT-REPORT.md \
  -o GEO-REPORT.pdf
```

See the `geo-report-pdf` skill for custom metadata flags (`--brand-name`, `--domain`, `--geo-score`, `--score-label`, `--date`, `--business-type`, `--locations`, `--platform`) and styling customization.

---

## Quality Gates

- **Crawl limit:** Max 50 pages per audit (focus on quality over quantity)
- **Timeout:** 30 seconds per page fetch
- **Rate limiting:** 1-second delay between requests, max 5 concurrent
- **Robots.txt:** Always respect, always check
- **Duplicate detection:** Skip pages with >80% content similarity
- **Live data only:** Never fabricate crawl results, scores, or brand mentions if a fetch or search fails
