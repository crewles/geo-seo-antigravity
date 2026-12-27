#!/usr/bin/env bash
set -euo pipefail

# ============================================================
# GEO-SEO Toolkit — Antigravity Plugin Uninstaller
# Removes the plugin directory while preserving ~/.geo-prospects/
# ============================================================

DEFAULT_INSTALL_DIR="${HOME}/.gemini/config/plugins/geo-seo"
INSTALL_DIR="${GEO_SEO_PLUGIN_DIR:-${DEFAULT_INSTALL_DIR}}"

if [ -d "$INSTALL_DIR" ]; then
    rm -rf "$INSTALL_DIR"
    echo "✓ Removed plugin directory: ${INSTALL_DIR}"
else
    echo "⚠ Plugin directory not found: ${INSTALL_DIR}"
fi

if [ -d "${HOME}/.geo-prospects" ]; then
    echo "→ Preserved CRM data at: ${HOME}/.geo-prospects"
    echo "  Remove manually if no longer needed: rm -rf ~/.geo-prospects"
fi
