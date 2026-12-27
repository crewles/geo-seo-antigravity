---
name: geo-update
description: >-
  Check and apply updates from the upstream zubair-trabzada/geo-seo-claude repository to
  the Antigravity geo-seo plugin (~/.gemini/config/plugins/geo-seo/). Compares upstream
  files against the installed plugin, reports what changed, and safely preserves
  Antigravity adaptations (plugin.json, agent frontmatter, .venv paths, and Linux PDF
  generator).
---

# GEO-SEO Plugin Updater (Antigravity)

Check upstream `https://github.com/zubair-trabzada/geo-seo-claude` for new skills, agent improvements, scripts, templates, or schema updates, and merge them safely into `~/.gemini/config/plugins/geo-seo/`.

## Plugin Layout

| Component | Installed Path |
|-----------|----------------|
| Plugin manifest | `~/.gemini/config/plugins/geo-seo/plugin.json` |
| Main & sub-skills | `~/.gemini/config/plugins/geo-seo/skills/geo*/SKILL.md` |
| Parallel subagents | `~/.gemini/config/plugins/geo-seo/agents/geo-*.md` |
| Python scripts | `~/.gemini/config/plugins/geo-seo/scripts/` |
| Schema templates | `~/.gemini/config/plugins/geo-seo/schema/` |
| Report templates | `~/.gemini/config/plugins/geo-seo/templates/` |
| White-label config | `~/.gemini/config/plugins/geo-seo/white-label/` |
| Isolated Python venv | `~/.gemini/config/plugins/geo-seo/.venv/` |

## Update Workflow

### Step 1: Fetch Latest Upstream to Temp Directory

```bash
TEMP_DIR=$(mktemp -d)
git clone --depth 1 https://github.com/zubair-trabzada/geo-seo-claude.git "$TEMP_DIR/repo"
git -C "$TEMP_DIR/repo" log -n 5 --oneline
```

### Step 2: Diff Upstream vs. Installed Plugin

Compare upstream `scripts/`, `schema/`, `templates/`, `white-label/`, `requirements.txt`, `geo/`, `skills/`, and `agents/` against `~/.gemini/config/plugins/geo-seo/`. Report added, modified, or removed files to the user **before** overwriting anything.

### Step 3: Apply Safe Update (Preserving Antigravity Adaptations)

When updating files from upstream:
1. **Scripts, schema, templates, white-label:** Copy updated upstream files into `~/.gemini/config/plugins/geo-seo/`, **never deleting** `scripts/generate_pdf_report.py` or `plugin.json`. Re-pin script shebangs to `#!${HOME}/.gemini/config/plugins/geo-seo/.venv/bin/python3` and `chmod +x`.
2. **Skills (`geo/SKILL.md` and `skills/*/SKILL.md`):** Re-apply Antigravity frontmatter (`name`, `description`; drop `allowed-tools`), replace `~/.claude/skills/geo/` with `~/.gemini/config/plugins/geo-seo/`, replace `python3 -c`/`-m` with `~/.gemini/config/plugins/geo-seo/.venv/bin/python3`, and replace `WebFetch`/`Bash` instructions with `fetch_page.py`/`search_web`/`run_command`. Keep Antigravity orchestration sections in `geo`, `geo-audit`, `geo-report-pdf`, and `geo-update`.
3. **Subagents (`agents/geo-*.md`):** Always preserve Antigravity frontmatter:
   ```yaml
   subagent: true
   mainAgent: false
   tools: [read_file, edit_file, write_file, run_command, manage_task, search_web]
   ```
4. **Python dependencies:** Merge upstream `requirements.txt` while keeping `markdown>=3.6,<4.0`, then sync via `uv pip install --python ~/.gemini/config/plugins/geo-seo/.venv/bin/python3 -r ~/.gemini/config/plugins/geo-seo/requirements.txt`.
5. **Clean up** `$TEMP_DIR`.

### Safety Rules

- Never touch `~/.gemini/config/config.json` or `~/.geo-prospects/` (user CRM data).
- Never run upstream `install.sh` directly — it installs into `~/.claude/`.
- Always report the upstream commit hash and exact list of updated files.
