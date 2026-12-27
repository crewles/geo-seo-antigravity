#!/usr/bin/env bash
set -euo pipefail

# ============================================================
# GEO-SEO Toolkit — Antigravity Plugin Installer
# Installs 16 skills, 5 parallel subagents, templates, schemas,
# and security-hardened Python utilities into ONE self-contained
# directory with an optional isolated .venv.
#
# Never touches ~/.gemini/config/config.json, shell rc files,
# system Python, hooks, MCP configs, or cron/systemd.
#
# Recommended (inspect first):
#   git clone https://github.com/crewles/geo-seo-antigravity.git
#   cd geo-seo-antigravity
#   ./install.sh --dry-run
#   ./install.sh
#
# Options:
#   --dry-run           Print planned actions without writing anything
#   --no-venv           Install only Markdown skills/agents/schemas/templates
#   --with-playwright   Install Playwright Chromium for PDF reports
#   --skip-playwright   Skip Chromium detection/prompt
#   --ref <tag|branch>  Git ref to clone when run outside a local checkout
#   -h, --help          Show this help message
#
# Environment:
#   GEO_SEO_PLUGIN_DIR  Override install directory
#                       (default: ~/.gemini/config/plugins/geo-seo)
# ============================================================

REPO_URL="https://github.com/crewles/geo-seo-antigravity.git"
DEFAULT_INSTALL_DIR="${HOME}/.gemini/config/plugins/geo-seo"
INSTALL_DIR="${GEO_SEO_PLUGIN_DIR:-${DEFAULT_INSTALL_DIR}}"
# Strip trailing slash unless path is "/"
if [ "${INSTALL_DIR}" != "/" ]; then
    INSTALL_DIR="${INSTALL_DIR%/}"
fi
VENV_DIR="${INSTALL_DIR}/.venv"

case "${OSTYPE:-}" in
    msys*|cygwin*|win32*) VENV_PY_REL="Scripts/python.exe" ;;
    *)                    VENV_PY_REL="bin/python3" ;;
esac
VENV_PY="${VENV_DIR}/${VENV_PY_REL}"

DRY_RUN=false
NO_VENV=false
WITH_PLAYWRIGHT=false
SKIP_PLAYWRIGHT=false
GIT_REF=""

while [ "$#" -gt 0 ]; do
    case "$1" in
        --dry-run)         DRY_RUN=true; shift ;;
        --no-venv)         NO_VENV=true; shift ;;
        --with-playwright) WITH_PLAYWRIGHT=true; shift ;;
        --skip-playwright) SKIP_PLAYWRIGHT=true; shift ;;
        --ref)
            if [ "$#" -lt 2 ] || [ -z "${2}" ]; then
                echo "Error: --ref requires a non-empty tag or branch name." >&2
                exit 1
            fi
            GIT_REF="$2"
            shift 2
            ;;
        -h|--help)
            sed -n '4,29p' "$0" | sed 's/^# \{0,1\}//'
            exit 0
            ;;
        *)
            echo "Unknown option: $1 (use --help for usage)" >&2
            exit 1
            ;;
    esac
done

if [ "$WITH_PLAYWRIGHT" = true ] && [ "$SKIP_PLAYWRIGHT" = true ]; then
    echo "Error: --with-playwright and --skip-playwright are mutually exclusive." >&2
    exit 1
fi

if [ "$NO_VENV" = true ] && [ "$WITH_PLAYWRIGHT" = true ]; then
    echo "Error: --with-playwright cannot be used together with --no-venv." >&2
    exit 1
fi

INTERACTIVE=false
if [ -t 0 ]; then
    INTERACTIVE=true
fi

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

print_success() { echo -e "${GREEN}✓ $1${NC}"; }
print_warning() { echo -e "${YELLOW}⚠ $1${NC}"; }
print_error()   { echo -e "${RED}✗ $1${NC}"; }
print_info()    { echo -e "${BLUE}→ $1${NC}"; }

validate_install_dir() {
    local target="$1"
    if [ -z "$target" ]; then
        print_error "Refusing to install: target path is empty."
        exit 1
    fi
    case "$target" in
        /|/tmp|/var|/usr|/etc|/opt|/home|\
        "${HOME}"|\
        "${HOME}/.gemini"|\
        "${HOME}/.gemini/config"|\
        "${HOME}/.gemini/config/plugins")
            print_error "Refusing to install into protected path: ${target}"
            print_error "Use a dedicated plugin directory, e.g. ${DEFAULT_INSTALL_DIR}"
            exit 1
            ;;
    esac
    # Ensure path is absolute to avoid ambiguous relative deletes/copies
    case "$target" in
        /*) ;;
        *)
            print_error "Refusing to install: target path must be absolute: ${target}"
            exit 1
            ;;
    esac
}

validate_install_dir "$INSTALL_DIR"

echo ""
echo -e "${BLUE}╔══════════════════════════════════════════════╗${NC}"
echo -e "${BLUE}║   GEO-SEO Toolkit — Antigravity Installer    ║${NC}"
echo -e "${BLUE}╚══════════════════════════════════════════════╝${NC}"
echo ""

# ---- Detect Source Mode ----
SCRIPT_DIR=""
if [ -n "${BASH_SOURCE[0]:-}" ] && [ "${BASH_SOURCE[0]}" != "bash" ]; then
    SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" 2>/dev/null && pwd)" || true
fi

LOCAL_MODE=false
if [ -n "$SCRIPT_DIR" ] && [ -f "${SCRIPT_DIR}/plugin.json" ] && [ -d "${SCRIPT_DIR}/skills/geo" ]; then
    LOCAL_MODE=true
fi

# ---- Dry Run (No Disk Writes) ----
if [ "$DRY_RUN" = true ]; then
    print_info "DRY RUN — no files or directories will be created, modified, or deleted."
    echo ""
    echo "  Target directory: ${INSTALL_DIR}"
    if [ "$LOCAL_MODE" = true ]; then
        echo "  Source:           local checkout (${SCRIPT_DIR})"
    else
        if [ -n "$GIT_REF" ]; then
            echo "  Source:           git clone --depth 1 --branch ${GIT_REF} ${REPO_URL}"
        else
            echo "  Source:           git clone --depth 1 ${REPO_URL}"
        fi
    fi
    echo "  Items copied:     plugin.json, README.md, LICENSE, SECURITY.md, requirements.txt,"
    echo "                    skills/, agents/, scripts/, schema/, templates/, white-label/"
    if [ "$NO_VENV" = true ]; then
        echo "  Python .venv:     SKIPPED (--no-venv — zero Python packages downloaded)"
        echo "  Playwright:       SKIPPED (--no-venv)"
    else
        echo "  Python .venv:     ${VENV_DIR} (isolated; system Python untouched)"
        if [ "$WITH_PLAYWRIGHT" = true ]; then
            echo "  Playwright:       will install Chromium (--with-playwright)"
        elif [ "$SKIP_PLAYWRIGHT" = true ]; then
            echo "  Playwright:       SKIPPED (--skip-playwright)"
        else
            echo "  Playwright:       auto-detect existing Chromium/Chrome; prompt only if interactive"
        fi
    fi
    echo ""
    print_success "Guaranteed NOT touched:"
    echo "  - ~/.gemini/config/config.json"
    echo "  - shell rc files (~/.bashrc, ~/.zshrc, etc.)"
    echo "  - system Python site-packages"
    echo "  - hooks, MCP servers, sidecars, cron, systemd"
    echo "  - ~/.geo-prospects/ (existing CRM data)"
    echo "  - sudo / root privileges (never used)"
    echo ""
    exit 0
fi

TEMP_DIR="$(mktemp -d)"
cleanup() { rm -rf "$TEMP_DIR"; }
trap cleanup EXIT

# ---- Check Prerequisites ----
if [ "$LOCAL_MODE" = false ]; then
    if ! command -v git &> /dev/null; then
        print_error "Git is required for remote installation but not found."
        exit 1
    fi
    print_success "Git found: $(git --version)"
fi

PYTHON_CMD=""
USE_UV=false
if [ "$NO_VENV" = false ]; then
    for cmd in python3 python3.14 python3.13 python3.12 python3.11 python3.10 python; do
        command -v "$cmd" &> /dev/null || continue
        PY_VERSION="$("$cmd" --version 2>/dev/null | grep -oE '[0-9]+\.[0-9]+' | head -1 || true)"
        [ -n "$PY_VERSION" ] || continue
        MAJOR="$(echo "$PY_VERSION" | cut -d. -f1)"
        MINOR="$(echo "$PY_VERSION" | cut -d. -f2)"
        if [ "$MAJOR" -gt 3 ] || { [ "$MAJOR" -eq 3 ] && [ "$MINOR" -ge 10 ]; }; then
            PYTHON_CMD="$cmd"
            break
        fi
    done

    if [ -z "$PYTHON_CMD" ]; then
        print_error "Python 3.10+ is required (or re-run with --no-venv for skills/agents only)."
        exit 1
    fi
    print_success "Python found: $("$PYTHON_CMD" --version)"

    if command -v uv &> /dev/null; then
        USE_UV=true
        print_success "'uv' detected — using uv for isolated virtualenv & dependency install"
    fi
fi

# ---- Resolve Source Directory ----
if [ "$LOCAL_MODE" = true ]; then
    print_info "Installing from local checkout: ${SCRIPT_DIR}"
    SOURCE_DIR="$SCRIPT_DIR"
else
    if [ -n "$GIT_REF" ]; then
        print_info "Cloning ${REPO_URL} (ref: ${GIT_REF})..."
        git clone --depth 1 --branch "$GIT_REF" "$REPO_URL" "${TEMP_DIR}/repo"
    else
        print_info "Cloning ${REPO_URL}..."
        git clone --depth 1 "$REPO_URL" "${TEMP_DIR}/repo"
    fi
    SOURCE_DIR="${TEMP_DIR}/repo"
fi

# ---- Copy Plugin Files ----
print_info "Installing plugin into ${INSTALL_DIR}..."
mkdir -p "$INSTALL_DIR"
for item in plugin.json README.md LICENSE SECURITY.md requirements.txt skills agents scripts schema templates white-label; do
    if [ ! -e "${SOURCE_DIR}/${item}" ]; then
        continue
    fi
    rm -rf "${INSTALL_DIR:?}/${item}"
    cp -a "${SOURCE_DIR}/${item}" "${INSTALL_DIR}/"
done
find "$INSTALL_DIR" -type d -name "__pycache__" -exec rm -rf {} + 2>/dev/null || true

# ---- Optional Isolated Python Environment ----
if [ "$NO_VENV" = true ]; then
    print_info "Skipping Python .venv and dependencies (--no-venv)."
else
    print_info "Creating isolated Python environment at ${VENV_DIR}..."
    rm -rf "$VENV_DIR"
    if [ "$USE_UV" = true ]; then
        uv venv "$VENV_DIR" --python "$PYTHON_CMD" --quiet
    else
        "$PYTHON_CMD" -m venv "$VENV_DIR"
    fi

    print_info "Installing Python dependencies into isolated .venv..."
    if [ "$USE_UV" = true ]; then
        uv pip install --python "$VENV_PY" -r "${INSTALL_DIR}/requirements.txt" --quiet
    else
        "$VENV_PY" -m pip install --upgrade pip --quiet
        "$VENV_PY" -m pip install -r "${INSTALL_DIR}/requirements.txt" --quiet
    fi
    print_success "Dependencies installed in isolated .venv (system Python untouched)"

    # ---- Pin Script Shebangs to Plugin Venv ----
    print_info "Pinning Python script shebangs to plugin .venv..."
    SHEBANG_COUNT=0
    for f in "${INSTALL_DIR}/scripts/"*.py "${INSTALL_DIR}/scripts/webapp/"*.py; do
        [ -f "$f" ] || continue
        "$VENV_PY" - "$f" "$VENV_PY" <<'PY'
import pathlib, sys
path = pathlib.Path(sys.argv[1])
py = sys.argv[2]
lines = path.read_text(encoding="utf-8").splitlines(keepends=True)
if lines and lines[0].startswith("#!"):
    lines[0] = f"#!{py}\n"
else:
    lines.insert(0, f"#!{py}\n")
path.write_text("".join(lines), encoding="utf-8")
PY
        chmod +x "$f"
        SHEBANG_COUNT=$((SHEBANG_COUNT + 1))
    done
    print_success "${SHEBANG_COUNT} script(s) pinned to ${VENV_PY}"

    # ---- Check / Install Playwright Chromium for PDF Reports ----
    if [ "$SKIP_PLAYWRIGHT" = true ]; then
        print_info "Skipping Chromium check/install (--skip-playwright)."
    else
        CHROMIUM_OK="$(env INSTALL_DIR="$INSTALL_DIR" "$VENV_PY" - <<'PY'
import glob, os, shutil
from pathlib import Path

found = False
try:
    from playwright.sync_api import sync_playwright
    with sync_playwright() as p:
        if p.chromium.executable_path and os.path.exists(p.chromium.executable_path):
            found = True
except Exception:
    pass

if not found:
    cache = Path.home() / ".cache" / "ms-playwright"
    for pat in (
        str(cache / "chromium-*" / "chrome-linux*" / "chrome"),
        str(cache / "chromium_headless_shell-*" / "chrome-headless-shell-linux*" / "chrome-headless-shell"),
        str(cache / "chromium_headless_shell-*" / "chrome-linux*" / "headless_shell"),
    ):
        if any(os.access(m, os.X_OK) for m in glob.glob(pat)):
            found = True
            break

if not found:
    for cand in ("google-chrome", "google-chrome-stable", "chromium", "chromium-browser"):
        if shutil.which(cand):
            found = True
            break

print("yes" if found else "no")
PY
)"

        if [ "$CHROMIUM_OK" = "yes" ]; then
            print_success "Chromium binary detected for PDF report generation"
        elif [ "$WITH_PLAYWRIGHT" = true ]; then
            print_info "Installing Playwright Chromium browser..."
            "$VENV_PY" -m playwright install chromium
            print_success "Playwright Chromium installed"
        elif [ "$INTERACTIVE" = true ]; then
            read -r -p "Install Playwright Chromium for PDF report generation? (y/N): " REPLY
            if [[ "$REPLY" =~ ^[Yy]$ ]]; then
                "$VENV_PY" -m playwright install chromium
                print_success "Playwright Chromium installed"
            else
                print_warning "Skipped Playwright Chromium. Install later with:"
                echo "  ${VENV_PY} -m playwright install chromium"
            fi
        else
            print_warning "No Chromium binary detected. For PDF reports, run:"
            echo "  ${VENV_PY} -m playwright install chromium"
        fi
    fi
fi

# ---- Verify Installation ----
echo ""
print_info "Verifying installation..."
SKILL_COUNT="$(find "${INSTALL_DIR}/skills" -mindepth 2 -maxdepth 2 -name SKILL.md | wc -l | tr -d ' ')"
AGENT_COUNT="$(find "${INSTALL_DIR}/agents" -maxdepth 1 -name '*.md' | wc -l | tr -d ' ')"

if [ -f "${INSTALL_DIR}/plugin.json" ]; then
    print_success "plugin.json present"
else
    print_error "plugin.json missing"
    exit 1
fi
if [ "$SKILL_COUNT" -ge 16 ]; then
    print_success "${SKILL_COUNT} skills installed"
else
    print_error "Expected 16 skills, found ${SKILL_COUNT}"
    exit 1
fi
if [ "$AGENT_COUNT" -ge 5 ]; then
    print_success "${AGENT_COUNT} subagents installed"
else
    print_error "Expected 5 agents, found ${AGENT_COUNT}"
    exit 1
fi
if [ -f "${INSTALL_DIR}/templates/geo-report-template.html" ]; then
    print_success "Report templates installed"
else
    print_error "Report templates missing"
    exit 1
fi
if [ "$NO_VENV" = false ]; then
    if [ -x "$VENV_PY" ]; then
        print_success "Isolated venv Python executable"
    else
        print_error "venv interpreter missing"
        exit 1
    fi
fi

if [ "$INSTALL_DIR" != "$DEFAULT_INSTALL_DIR" ]; then
    print_warning "Installed to custom path (${INSTALL_DIR}); Antigravity auto-discovers ${DEFAULT_INSTALL_DIR}."
fi

echo ""
echo -e "${GREEN}╔══════════════════════════════════════════════╗${NC}"
echo -e "${GREEN}║           Installation Complete!             ║${NC}"
echo -e "${GREEN}╚══════════════════════════════════════════════╝${NC}"
echo ""
echo "  Plugin path: ${INSTALL_DIR}"
if [ "$NO_VENV" = true ]; then
    echo "  Venv path:   (skipped via --no-venv)"
else
    echo "  Venv path:   ${VENV_DIR}"
fi
echo "  Skills:      ${SKILL_COUNT}"
echo "  Subagents:   ${AGENT_COUNT}"
echo ""
echo -e "${BLUE}Quick Start in Antigravity (next turn):${NC}"
echo '  "Run a full GEO audit on https://example.com"'
echo '  "Check AI crawler access and generate llms.txt for https://example.com"'
echo '  "Generate a PDF report from GEO-AUDIT-REPORT.md"'
if [ "$NO_VENV" = false ]; then
    echo ""
    echo -e "${BLUE}Standalone CLI tools:${NC}"
    echo "  ${INSTALL_DIR}/scripts/fetch_page.py https://example.com full"
    echo "  ${INSTALL_DIR}/scripts/citability_scorer.py https://example.com"
    echo "  ${INSTALL_DIR}/scripts/llmstxt_generator.py https://example.com validate"
    echo "  ${INSTALL_DIR}/scripts/generate_pdf_report.py GEO-AUDIT-REPORT.md -o GEO-REPORT.pdf"
fi
echo ""
