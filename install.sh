#!/usr/bin/env bash
set -euo pipefail

# ============================================================
# GEO-SEO Toolkit — Antigravity Plugin Installer
# Installs all 16 skills, 5 parallel subagents, templates, and
# security-hardened Python utilities into an isolated .venv.
#
# Supports:
#   ./install.sh
#   ./install.sh --with-playwright
#   curl -fsSL https://raw.githubusercontent.com/crewles/geo-seo-antigravity/main/install.sh | bash
#
# Override target path via:
#   GEO_SEO_PLUGIN_DIR=/path/to/plugin ./install.sh
# ============================================================

REPO_URL="https://github.com/crewles/geo-seo-antigravity.git"
DEFAULT_INSTALL_DIR="${HOME}/.gemini/config/plugins/geo-seo"
INSTALL_DIR="${GEO_SEO_PLUGIN_DIR:-${DEFAULT_INSTALL_DIR}}"
VENV_DIR="${INSTALL_DIR}/.venv"

case "${OSTYPE:-}" in
    msys*|cygwin*|win32*) VENV_PY_REL="Scripts/python.exe" ;;
    *)                    VENV_PY_REL="bin/python3" ;;
esac
VENV_PY="${VENV_DIR}/${VENV_PY_REL}"

WITH_PLAYWRIGHT=false
for arg in "$@"; do
    case "$arg" in
        --with-playwright) WITH_PLAYWRIGHT=true ;;
        -h|--help)
            echo "Usage: $0 [--with-playwright]"
            echo "Environment: GEO_SEO_PLUGIN_DIR (default: ${DEFAULT_INSTALL_DIR})"
            exit 0
            ;;
        *)
            echo "Unknown option: $arg" >&2
            exit 1
            ;;
    esac
done

INTERACTIVE=false
if [ -t 0 ]; then
    INTERACTIVE=true
fi

TEMP_DIR="$(mktemp -d)"
cleanup() { rm -rf "$TEMP_DIR"; }
trap cleanup EXIT

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

print_success() { echo -e "${GREEN}✓ $1${NC}"; }
print_warning() { echo -e "${YELLOW}⚠ $1${NC}"; }
print_error()   { echo -e "${RED}✗ $1${NC}"; }
print_info()    { echo -e "${BLUE}→ $1${NC}"; }

echo ""
echo -e "${BLUE}╔══════════════════════════════════════════════╗${NC}"
echo -e "${BLUE}║   GEO-SEO Toolkit — Antigravity Installer    ║${NC}"
echo -e "${BLUE}╚══════════════════════════════════════════════╝${NC}"
echo ""

# ---- Check Prerequisites ----
if ! command -v git &> /dev/null; then
    print_error "Git is required but not installed."
    exit 1
fi
print_success "Git found: $(git --version)"

PYTHON_CMD=""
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
    print_error "Python 3.10+ is required but not found."
    exit 1
fi
print_success "Python found: $("$PYTHON_CMD" --version)"

USE_UV=false
if command -v uv &> /dev/null; then
    USE_UV=true
    print_success "'uv' detected — using uv for fast virtualenv & dependency install"
fi

# ---- Resolve Source Directory ----
SCRIPT_DIR=""
if [ -n "${BASH_SOURCE[0]:-}" ] && [ "${BASH_SOURCE[0]}" != "bash" ]; then
    SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" 2>/dev/null && pwd)" || true
fi

if [ -n "$SCRIPT_DIR" ] && [ -f "$SCRIPT_DIR/plugin.json" ] && [ -d "$SCRIPT_DIR/skills/geo" ]; then
    print_info "Installing from local checkout: ${SCRIPT_DIR}"
    SOURCE_DIR="$SCRIPT_DIR"
else
    print_info "Cloning ${REPO_URL}..."
    git clone --depth 1 "$REPO_URL" "${TEMP_DIR}/repo"
    SOURCE_DIR="${TEMP_DIR}/repo"
fi

# ---- Copy Plugin Files ----
print_info "Installing plugin into ${INSTALL_DIR}..."
mkdir -p "$INSTALL_DIR"
for item in plugin.json README.md requirements.txt skills agents scripts schema templates white-label; do
    rm -rf "${INSTALL_DIR:?}/${item}"
    cp -a "${SOURCE_DIR}/${item}" "${INSTALL_DIR}/"
done
find "$INSTALL_DIR" -type d -name "__pycache__" -exec rm -rf {} + 2>/dev/null || true

# ---- Create Isolated Virtual Environment ----
print_info "Creating isolated Python environment at ${VENV_DIR}..."
rm -rf "$VENV_DIR"
if [ "$USE_UV" = true ]; then
    uv venv "$VENV_DIR" --python "$PYTHON_CMD" --quiet
else
    "$PYTHON_CMD" -m venv "$VENV_DIR"
fi

print_info "Installing Python dependencies..."
if [ "$USE_UV" = true ]; then
    uv pip install --python "$VENV_PY" -r "${INSTALL_DIR}/requirements.txt" --quiet
else
    "$VENV_PY" -m pip install --upgrade pip --quiet
    "$VENV_PY" -m pip install -r "${INSTALL_DIR}/requirements.txt" --quiet
fi
print_success "Dependencies installed in isolated .venv"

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
CHROMIUM_OK="$("$VENV_PY" - <<'PY'
import glob, os, shutil, sys
from pathlib import Path

sys.path.insert(0, str(Path(os.environ.get("INSTALL_DIR", "")) / "scripts"))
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

# ---- Verify Installation ----
echo ""
print_info "Verifying installation..."
SKILL_COUNT="$(find "${INSTALL_DIR}/skills" -mindepth 2 -maxdepth 2 -name SKILL.md | wc -l | tr -d ' ')"
AGENT_COUNT="$(find "${INSTALL_DIR}/agents" -maxdepth 1 -name '*.md' | wc -l | tr -d ' ')"

[ -f "${INSTALL_DIR}/plugin.json" ] && print_success "plugin.json present" || { print_error "plugin.json missing"; exit 1; }
[ "$SKILL_COUNT" -ge 16 ] && print_success "${SKILL_COUNT} skills installed" || { print_error "Expected 16 skills, found ${SKILL_COUNT}"; exit 1; }
[ "$AGENT_COUNT" -ge 5 ] && print_success "${AGENT_COUNT} subagents installed" || { print_error "Expected 5 agents, found ${AGENT_COUNT}"; exit 1; }
[ -f "${INSTALL_DIR}/templates/geo-report-template.html" ] && print_success "Report templates installed" || { print_error "Report templates missing"; exit 1; }
[ -x "$VENV_PY" ] && print_success "Isolated venv Python executable" || { print_error "venv interpreter missing"; exit 1; }

if [ "$INSTALL_DIR" != "$DEFAULT_INSTALL_DIR" ]; then
    print_warning "Installed to custom path (${INSTALL_DIR}); Antigravity auto-discovers ${DEFAULT_INSTALL_DIR}."
fi

echo ""
echo -e "${GREEN}╔══════════════════════════════════════════════╗${NC}"
echo -e "${GREEN}║           Installation Complete!             ║${NC}"
echo -e "${GREEN}╚══════════════════════════════════════════════╝${NC}"
echo ""
echo "  Plugin path: ${INSTALL_DIR}"
echo "  Venv path:   ${VENV_DIR}"
echo "  Skills:      ${SKILL_COUNT}"
echo "  Subagents:   ${AGENT_COUNT}"
echo ""
echo -e "${BLUE}Quick Start in Antigravity (next turn):${NC}"
echo '  "Run a full GEO audit on https://example.com"'
echo '  "Check AI crawler access and generate llms.txt for https://example.com"'
echo '  "Generate a PDF report from GEO-AUDIT-REPORT.md"'
echo ""
echo -e "${BLUE}Standalone CLI tools:${NC}"
echo "  ${INSTALL_DIR}/scripts/fetch_page.py https://example.com full"
echo "  ${INSTALL_DIR}/scripts/citability_scorer.py https://example.com"
echo "  ${INSTALL_DIR}/scripts/llmstxt_generator.py https://example.com validate"
echo "  ${INSTALL_DIR}/scripts/generate_pdf_report.py GEO-AUDIT-REPORT.md -o GEO-REPORT.pdf"
echo ""
