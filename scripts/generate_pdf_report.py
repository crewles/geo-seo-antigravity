#!/usr/bin/env python3
"""Cross-platform GEO Audit PDF report generator for Antigravity.

Converts GEO-AUDIT-REPORT.md into a styled, self-contained HTML document and
renders it to PDF using Playwright Chromium (auto-detecting cached Playwright
Chromium or system Chrome/Chromium). Does not require pandoc or macOS Chrome.
"""

from __future__ import annotations

import argparse
import glob
import html
import os
import re
import shutil
import sys
import tempfile
from pathlib import Path
from typing import Dict, Optional
from urllib.parse import urlparse

import markdown
from bs4 import BeautifulSoup
from playwright.sync_api import sync_playwright

PLUGIN_DIR = Path(__file__).resolve().parent.parent
DEFAULT_TEMPLATE = PLUGIN_DIR / "templates" / "geo-report-template.html"
DEFAULT_CSS = PLUGIN_DIR / "templates" / "geo-report-style.css"

DANGEROUS_TAGS = {
    "script",
    "iframe",
    "object",
    "embed",
    "applet",
    "form",
    "input",
    "button",
    "textarea",
    "select",
    "link",
    "meta",
    "style",
    "base",
    "svg",
    "math",
}
ALLOWED_URL_SCHEMES = {"", "http", "https", "mailto"}
META_KEYS = (
    "title",
    "brand_name",
    "domain",
    "geo_score",
    "score_label",
    "date",
    "business_type",
    "locations",
    "platform",
    "footer_text",
)


def extract_metadata(md_text: str) -> Dict[str, str]:
    """Extract cover metadata from standard GEO-AUDIT-REPORT.md headers."""
    meta: Dict[str, str] = {}

    # First H1: "# GEO Audit Report: Brand Name" or "# Brand Name — GEO Audit"
    m = re.search(r"^#\s+(?:GEO\s+Audit\s+Report:\s*)?(.+?)\s*$", md_text, re.M)
    if m:
        meta["brand_name"] = m.group(1).strip()

    # Overall score: "## Overall GEO Score: 64 / 100 (Fair)" or "**Overall GEO Score: 64/100 (Fair)**"
    m = re.search(
        r"Overall\s+GEO\s+Score:\s*(\d{1,3})\s*/\s*100(?:\s*[\(\[—-]\s*([A-Za-z][A-Za-z\s-]{1,25})[\)\]]?|\s+([A-Za-z]+))?",
        md_text,
        re.I,
    )
    if m:
        meta["geo_score"] = m.group(1).strip()
        label = (m.group(2) or m.group(3) or "").strip(" *-_()[]")
        if label:
            meta["score_label"] = label

    field_patterns = {
        "domain": r"\*\*(?:Domain|URL|Website|Site):\*\*\s*(.+)",
        "date": r"\*\*(?:Audit\s+Date|Date):\*\*\s*(.+)",
        "business_type": r"\*\*Business\s+Type:\*\*\s*(.+)",
        "locations": r"\*\*Locations?:\*\*\s*(.+)",
        "platform": r"\*\*(?:CMS|Platform|Tech\s+Stack):\*\*\s*(.+)",
    }
    for key, pattern in field_patterns.items():
        match = re.search(pattern, md_text, re.I)
        if match:
            val = match.group(1).strip().strip("`")
            if key == "domain":
                val = re.sub(r"^https?://", "", val).rstrip("/")
            meta[key] = val

    if "brand_name" in meta:
        meta["title"] = f"GEO Audit Report — {meta['brand_name']}"
    else:
        meta["title"] = "GEO Audit Report"

    return meta


def css_escape_string(value: str) -> str:
    """Safely escape a string for inclusion inside a double-quoted CSS string."""
    escaped = value.replace("\\", "\\\\")
    escaped = escaped.replace('"', '\\"')
    escaped = escaped.replace("'", "\\'")
    escaped = escaped.replace("\r", " ").replace("\n", " ")
    # Prevent closing the surrounding <style> tag
    escaped = re.sub(r"</style", "<\\/style", escaped, flags=re.I)
    return escaped


def sanitize_body_html(raw_html: str) -> str:
    """Strip unsafe HTML/JS and normalize task-list checkboxes in rendered Markdown."""
    soup = BeautifulSoup(raw_html, "lxml")

    for tag in soup.find_all(list(DANGEROUS_TAGS)):
        tag.decompose()

    for el in soup.find_all(True):
        for attr in list(el.attrs.keys()):
            lower_attr = attr.lower()
            if lower_attr.startswith("on") or lower_attr in ("srcdoc", "style"):
                del el.attrs[attr]
                continue
            if lower_attr in ("href", "src", "action", "xlink:href"):
                val = el.attrs.get(attr)
                if isinstance(val, str):
                    scheme = urlparse(val.strip()).scheme.lower()
                    if scheme not in ALLOWED_URL_SCHEMES:
                        del el.attrs[attr]

    # Render Markdown task list items ("[ ] " / "[x] ") with crisp print checkboxes
    for li in soup.find_all("li"):
        if not li.contents:
            continue
        first = li.contents[0]
        if isinstance(first, str):
            m = re.match(r"^\[([ xX])\]\s+", first)
            if m:
                checked = m.group(1).lower() == "x"
                rest = first[m.end():]
                first.replace_with(rest)
                box = soup.new_tag(
                    "span",
                    attrs={
                        "class": "task-checkbox checked" if checked else "task-checkbox",
                        "aria-hidden": "true",
                    },
                )
                box.string = "☑ " if checked else "☐ "
                li.insert(0, box)

    body = soup.body
    if body is not None:
        return "".join(str(child) for child in body.contents)
    return str(soup)


def render_pandoc_template(
    template_text: str,
    css_text: str,
    body_html: str,
    meta: Dict[str, str],
) -> str:
    """Render the bundled Pandoc-style HTML template safely with inlined CSS."""
    out = template_text

    # Prevent </style> breakout inside CSS
    safe_css = re.sub(r"</style", "<\\/style", css_text, flags=re.I)
    inline_style = f"<style>\n{safe_css}\n</style>"
    out = re.sub(r"\$for\(css\)\$.*?\$endfor\$", lambda _: inline_style, out, flags=re.S)

    # Evaluate innermost $if(var)$...$else$...$endif$ blocks iteratively
    if_else_re = re.compile(
        r"\$if\(([a-zA-Z0-9_]+)\)\$([^\$]*(?:\$(?!if\(|else\$|endif\$)[^\$]*)*?)(?:\$else\$([^\$]*(?:\$(?!if\(|else\$|endif\$)[^\$]*)*?))?\$endif\$",
        re.S,
    )

    for _ in range(10):
        changed = False

        def repl(match: re.Match[str]) -> str:
            nonlocal changed
            changed = True
            var_name = match.group(1)
            true_branch = match.group(2)
            false_branch = match.group(3) or ""
            return true_branch if meta.get(var_name) else false_branch

        new_text = if_else_re.sub(repl, out)
        out = new_text
        if not changed:
            break

    # Protect Pandoc literal '$$' escapes inside the template BEFORE substituting
    # user metadata and $body$, so '$$' inside report content is never corrupted.
    dollar_sentinel = "\x00PANDOC_LITERAL_DOLLAR\x00"
    out = out.replace("$$", dollar_sentinel)

    # Substitute metadata inside <style> blocks with CSS-string escaping
    token_re = re.compile(r"\$(" + "|".join(META_KEYS) + r")\$")

    def replace_style_block(match: re.Match[str]) -> str:
        style_block = match.group(0)
        return token_re.sub(
            lambda m: css_escape_string(meta.get(m.group(1), "")),
            style_block,
        )

    out = re.sub(r"<style\b[^>]*>.*?</style>", replace_style_block, out, flags=re.S | re.I)

    # Single-pass replacement for remaining HTML metadata tokens and $body$
    all_token_re = re.compile(r"\$(" + "|".join((*META_KEYS, "body")) + r")\$")

    def replace_html_token(match: re.Match[str]) -> str:
        key = match.group(1)
        if key == "body":
            return body_html
        return html.escape(meta.get(key, ""), quote=True)

    out = all_token_re.sub(replace_html_token, out)
    out = out.replace(dollar_sentinel, "$")
    return out


def find_chromium_executable() -> Optional[str]:
    """Locate a working Chromium/Chrome binary if Playwright's default is absent."""
    cache_root = Path.home() / ".cache" / "ms-playwright"
    patterns = [
        str(cache_root / "chromium-*" / "chrome-linux*" / "chrome"),
        str(
            cache_root
            / "chromium_headless_shell-*"
            / "chrome-headless-shell-linux*"
            / "chrome-headless-shell"
        ),
        str(cache_root / "chromium_headless_shell-*" / "chrome-linux*" / "headless_shell"),
    ]
    for pat in patterns:
        matches = sorted(glob.glob(pat), reverse=True)
        for m in matches:
            if os.access(m, os.X_OK):
                return m

    for candidate in (
        "google-chrome",
        "google-chrome-stable",
        "chromium",
        "chromium-browser",
        "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome",
    ):
        found = (
            shutil.which(candidate)
            if not candidate.startswith("/")
            else (candidate if os.access(candidate, os.X_OK) else None)
        )
        if found:
            return found

    return None


def render_pdf(html_path: Path, pdf_path: Path, wait_ms: int = 1000) -> None:
    """Render HTML to PDF offline via Playwright headless Chromium."""
    target_uri = html_path.resolve().as_uri()
    with sync_playwright() as p:
        base_kwargs = {"headless": True}
        default_exe = p.chromium.executable_path
        if not default_exe or not os.path.exists(default_exe):
            alt_exe = find_chromium_executable()
            if not alt_exe:
                raise RuntimeError(
                    "No Chromium/Chrome binary found. Run: "
                    f"{PLUGIN_DIR}/.venv/bin/python3 -m playwright install chromium"
                )
            base_kwargs["executable_path"] = alt_exe

        # Prefer sandboxed Chromium; fall back to --no-sandbox only if restricted
        try:
            browser = p.chromium.launch(args=["--disable-gpu"], **base_kwargs)
        except Exception:
            print(
                "Note: Chromium sandbox unavailable in this environment; "
                "falling back to --no-sandbox (offline route blocking remains active).",
                file=sys.stderr,
            )
            browser = p.chromium.launch(
                args=["--no-sandbox", "--disable-gpu"], **base_kwargs
            )

        try:
            context = browser.new_context(offline=True)
            page = context.new_page()

            # Block all subresource requests (external network or other file:// paths)
            def enforce_offline(route):
                if route.request.url == target_uri:
                    route.continue_()
                else:
                    route.abort()

            page.route("**/*", enforce_offline)
            page.goto(target_uri, wait_until="load")
            if wait_ms > 0:
                page.wait_for_timeout(wait_ms)
            page.emulate_media(media="print")
            page.pdf(
                path=str(pdf_path),
                format="A4",
                print_background=True,
                prefer_css_page_size=True,
            )
            context.close()
        finally:
            browser.close()


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Convert GEO-AUDIT-REPORT.md to styled HTML and PDF."
    )
    parser.add_argument(
        "input",
        nargs="?",
        default="GEO-AUDIT-REPORT.md",
        help="Input Markdown report path (default: GEO-AUDIT-REPORT.md)",
    )
    parser.add_argument(
        "-o",
        "--output",
        default="GEO-REPORT.pdf",
        help="Output PDF path (default: GEO-REPORT.pdf)",
    )
    parser.add_argument(
        "--html-output",
        default=None,
        help="Optional HTML output path (default: temporary file unless --keep-html)",
    )
    parser.add_argument(
        "--keep-html",
        action="store_true",
        help="Save rendered HTML alongside the PDF",
    )
    parser.add_argument(
        "--template", default=str(DEFAULT_TEMPLATE), help="HTML template path"
    )
    parser.add_argument("--css", default=str(DEFAULT_CSS), help="CSS stylesheet path")
    parser.add_argument("--brand-name", dest="brand_name")
    parser.add_argument("--domain", dest="domain")
    parser.add_argument("--geo-score", dest="geo_score")
    parser.add_argument("--score-label", dest="score_label")
    parser.add_argument("--date", dest="date")
    parser.add_argument("--business-type", dest="business_type")
    parser.add_argument("--locations", dest="locations")
    parser.add_argument("--platform", dest="platform")
    parser.add_argument("--footer-text", dest="footer_text")
    args = parser.parse_args()

    input_path = Path(args.input).expanduser().resolve()
    if not input_path.is_file():
        print(f"Error: Input report not found: {input_path}", file=sys.stderr)
        return 1

    template_path = Path(args.template).expanduser().resolve()
    if not template_path.is_file():
        print(f"Error: HTML template not found: {template_path}", file=sys.stderr)
        return 1

    css_path = Path(args.css).expanduser().resolve()
    if not css_path.is_file():
        print(f"Error: CSS stylesheet not found: {css_path}", file=sys.stderr)
        return 1

    pdf_path = Path(args.output).expanduser().resolve()
    pdf_path.parent.mkdir(parents=True, exist_ok=True)

    md_text = input_path.read_text(encoding="utf-8")
    meta = extract_metadata(md_text)

    for key in (
        "brand_name",
        "domain",
        "geo_score",
        "score_label",
        "date",
        "business_type",
        "locations",
        "platform",
        "footer_text",
    ):
        val = getattr(args, key, None)
        if val:
            meta[key] = val
    if meta.get("brand_name"):
        meta["title"] = f"GEO Audit Report — {meta['brand_name']}"

    raw_body_html = markdown.markdown(
        md_text,
        extensions=["tables", "fenced_code", "sane_lists", "toc"],
    )
    body_html = sanitize_body_html(raw_body_html)

    template_text = template_path.read_text(encoding="utf-8")
    css_text = css_path.read_text(encoding="utf-8")
    full_html = render_pandoc_template(template_text, css_text, body_html, meta)

    temp_html_path: Optional[Path] = None
    if args.html_output or args.keep_html:
        html_path = (
            Path(args.html_output).expanduser().resolve()
            if args.html_output
            else pdf_path.with_suffix(".html")
        )
        html_path.parent.mkdir(parents=True, exist_ok=True)
        html_path.write_text(full_html, encoding="utf-8")
    else:
        with tempfile.NamedTemporaryFile(
            mode="w", suffix=".html", encoding="utf-8", delete=False
        ) as tmp:
            tmp.write(full_html)
            temp_html_path = Path(tmp.name)
        html_path = temp_html_path

    try:
        render_pdf(html_path, pdf_path)
    finally:
        if temp_html_path is not None and temp_html_path.exists():
            temp_html_path.unlink(missing_ok=True)

    size_kb = pdf_path.stat().st_size / 1024
    print(f"Generated PDF: {pdf_path} ({size_kb:.1f} KB)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
