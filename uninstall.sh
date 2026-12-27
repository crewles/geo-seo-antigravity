#!/usr/bin/env bash
set -euo pipefail

# ============================================================
# GEO-SEO Toolkit — Antigravity Plugin Uninstaller
# Removes ONLY the verified geo-seo plugin directory while
# preserving ~/.geo-prospects/ CRM data.
#
# Options:
#   --dry-run   Show what would be removed without deleting anything
#   -h, --help  Show this help message
#
# Environment:
#   GEO_SEO_PLUGIN_DIR  Override target directory
#                       (default: ~/.gemini/config/plugins/geo-seo)
# ============================================================

DEFAULT_INSTALL_DIR="${HOME}/.gemini/config/plugins/geo-seo"
INSTALL_DIR="${GEO_SEO_PLUGIN_DIR:-${DEFAULT_INSTALL_DIR}}"
if [ "${INSTALL_DIR}" != "/" ]; then
    INSTALL_DIR="${INSTALL_DIR%/}"
fi

DRY_RUN=false
while [ "$#" -gt 0 ]; do
    case "$1" in
        --dry-run) DRY_RUN=true; shift ;;
        -h|--help)
            sed -n '4,16p' "$0" | sed 's/^# \{0,1\}//'
            exit 0
            ;;
        *)
            echo "Unknown option: $1 (use --help for usage)" >&2
            exit 1
            ;;
    esac
done

# ---- Safety Guards (prevent accidental deletion of unrelated directories) ----
if [ -z "$INSTALL_DIR" ]; then
    echo "✗ Refusing to uninstall: target path is empty." >&2
    exit 1
fi

case "$INSTALL_DIR" in
    /*) ;;
    *)
        echo "✗ Refusing to uninstall: target path must be absolute: ${INSTALL_DIR}" >&2
        exit 1
        ;;
esac

case "$INSTALL_DIR" in
    /|/tmp|/var|/usr|/etc|/opt|/home|\
    "${HOME}"|\
    "${HOME}/.gemini"|\
    "${HOME}/.gemini/config"|\
    "${HOME}/.gemini/config/plugins")
        echo "✗ Refusing to uninstall protected path: ${INSTALL_DIR}" >&2
        exit 1
        ;;
esac

if [ ! -d "$INSTALL_DIR" ]; then
    echo "⚠ Plugin directory not found: ${INSTALL_DIR}"
    exit 0
fi

# Verify directory actually contains the geo-seo plugin manifest before rm -rf
MANIFEST="${INSTALL_DIR}/plugin.json"
if [ ! -f "$MANIFEST" ] || ! grep -Eq '"name"[[:space:]]*:[[:space:]]*"geo-seo"' "$MANIFEST"; then
    echo "✗ Refusing to remove ${INSTALL_DIR}: missing geo-seo plugin.json manifest." >&2
    echo "  This safeguard prevents deleting an unrelated directory." >&2
    exit 1
fi

if [ "$DRY_RUN" = true ]; then
    echo "→ DRY RUN — would remove verified geo-seo plugin directory:"
    echo "  ${INSTALL_DIR}"
    if [ -d "${HOME}/.geo-prospects" ]; then
        echo "→ Would preserve CRM data at: ${HOME}/.geo-prospects"
    fi
    exit 0
fi

rm -rf "$INSTALL_DIR"
echo "✓ Removed plugin directory: ${INSTALL_DIR}"

if [ -d "${HOME}/.geo-prospects" ]; then
    echo "→ Preserved CRM data at: ${HOME}/.geo-prospects"
    echo "  Remove manually if no longer needed: rm -rf ~/.geo-prospects"
fi
