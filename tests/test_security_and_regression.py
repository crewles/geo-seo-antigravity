"""Security and regression tests for the geo-seo Antigravity plugin."""

from __future__ import annotations

import json
import os
import pathlib
import re
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import MagicMock, patch

REPO_ROOT = pathlib.Path(__file__).resolve().parent.parent
SCRIPTS_DIR = REPO_ROOT / "scripts"
WEBAPP_DIR = SCRIPTS_DIR / "webapp"

sys.path.insert(0, str(SCRIPTS_DIR))
sys.path.insert(0, str(WEBAPP_DIR))

import app as crm_app  # noqa: E402
import brand_scanner  # noqa: E402
import citability_scorer  # noqa: E402
import crm_dashboard  # noqa: E402
import fetch_page  # noqa: E402
import generate_pdf_report as pdfgen  # noqa: E402
import llmstxt_generator  # noqa: E402


class TestPluginManifestAndFrontmatter(unittest.TestCase):
    def test_plugin_json_valid_fields(self) -> None:
        allowed = {
            "name",
            "displayName",
            "version",
            "description",
            "logo",
            "suggestedPrompts",
            "author",
            "homepage",
            "repository",
            "disabled",
        }
        manifest = json.loads((REPO_ROOT / "plugin.json").read_text(encoding="utf-8"))
        self.assertEqual(manifest["name"], "geo-seo")
        self.assertTrue(set(manifest.keys()).issubset(allowed), f"Unexpected keys: {set(manifest) - allowed}")

    def test_skills_frontmatter_and_cli_contracts(self) -> None:
        skills = sorted((REPO_ROOT / "skills").glob("*/SKILL.md"))
        self.assertEqual(len(skills), 16)
        for skill in skills:
            text = skill.read_text(encoding="utf-8")
            m = re.match(r"^---\n(.*?)\n---\n", text, re.S)
            self.assertIsNotNone(m, f"Missing frontmatter in {skill}")
            fm = m.group(1)
            m_name = re.search(r"^name:\s*(\S+)", fm, re.M)
            self.assertIsNotNone(m_name)
            self.assertEqual(m_name.group(1), skill.parent.name)
            self.assertIn("description:", fm)
            self.assertNotIn("allowed-tools:", fm)
            self.assertIsNone(
                re.search(r"fetch_page\.py\s+\S+\s+crawl\b", text),
                f"Invalid crawl mode reference in {skill}",
            )

    def test_agents_frontmatter_and_cli_contracts(self) -> None:
        agents = sorted((REPO_ROOT / "agents").glob("*.md"))
        self.assertEqual(len(agents), 5)
        for agent in agents:
            text = agent.read_text(encoding="utf-8")
            m = re.match(r"^---\n(.*?)\n---\n", text, re.S)
            self.assertIsNotNone(m, f"Missing frontmatter in {agent}")
            fm = m.group(1)
            for req in ("name:", "description:", "subagent: true", "mainAgent: false", "tools:"):
                self.assertIn(req, fm, f"Missing {req} in {agent}")
            self.assertNotIn("allowed-tools:", fm)
            self.assertIsNone(re.search(r"fetch_page\.py\s+\S+\s+crawl\b", text))

    def test_no_hardcoded_home_paths_in_scripts(self) -> None:
        for script in list(SCRIPTS_DIR.glob("*.py")) + list(WEBAPP_DIR.glob("*.py")):
            first_line = script.read_text(encoding="utf-8").splitlines()[0]
            self.assertEqual(first_line, "#!/usr/bin/env python3", f"Non-portable shebang in {script}: {first_line}")
            self.assertNotIn("/home/", script.read_text(encoding="utf-8"))


class TestPdfReportGenerator(unittest.TestCase):
    def test_sanitize_render_css_escape_dollars_and_checkboxes(self) -> None:
        evil_md = (
            '# GEO Audit Report: Evil "Corp" </style><script>alert(1)</script>\n\n'
            "**Domain:** https://example.com/\n"
            "**Audit Date:** 2026-12-27\n\n"
            "## Overall GEO Score: 72 / 100 (Good)\n\n"
            "Price is $$100 and bash PID is `$$`.\n\n"
            "<script>window.pwned = true;</script>\n"
            '<iframe src="file:///etc/passwd"></iframe>\n'
            '<img src="http://169.254.169.254/ssrf" onerror="alert(1)">\n'
            '<a href="javascript:alert(1)">bad</a>\n'
            '<a href="https://example.com">ok</a>\n\n'
            "## 30-Day Action Plan\n"
            "- [ ] Add llms.txt\n"
            "- [x] Fix robots.txt\n"
        )

        import markdown

        meta = pdfgen.extract_metadata(evil_md)
        raw_body = markdown.markdown(evil_md, extensions=["tables", "fenced_code", "sane_lists", "toc"])
        safe_body = pdfgen.sanitize_body_html(raw_body)
        template_text = (REPO_ROOT / "templates" / "geo-report-template.html").read_text(encoding="utf-8")
        css_text = (REPO_ROOT / "templates" / "geo-report-style.css").read_text(encoding="utf-8")
        html_out = pdfgen.render_pandoc_template(template_text, css_text, safe_body, meta)

        self.assertNotIn("window.pwned", html_out)
        self.assertNotIn("<iframe", html_out.lower())
        self.assertNotIn("onerror=", html_out.lower())
        self.assertNotIn("javascript:", html_out.lower())
        self.assertIn("$$100", html_out)
        self.assertIn("<code>$$</code>", html_out)
        self.assertIn(r"/^(\d{1,3})\/100$/", html_out)
        self.assertIn("☐ ", html_out)
        self.assertIn("☑ ", html_out)

        style_blocks = re.findall(r"<style\b[^>]*>.*?</style>", html_out, re.S | re.I)
        self.assertTrue(any('\\"Corp\\"' in s and "<\\/style" in s for s in style_blocks))

    def test_preserves_existing_html_when_using_temp_file(self) -> None:
        with tempfile.TemporaryDirectory() as td:
            td_path = pathlib.Path(td)
            md_file = td_path / "GEO-AUDIT-REPORT.md"
            md_file.write_text("# Test Brand\n", encoding="utf-8")
            existing_html = td_path / "GEO-REPORT.html"
            existing_html.write_text("KEEP ME INTACT", encoding="utf-8")
            out_pdf = td_path / "GEO-REPORT.pdf"

            def fake_render(html_path: pathlib.Path, pdf_path: pathlib.Path) -> None:
                self.assertNotEqual(html_path.resolve(), existing_html.resolve())
                pdf_path.write_bytes(b"%PDF-1.4 stub")

            with patch.object(pdfgen, "render_pdf", side_effect=fake_render), patch.object(
                sys, "argv", ["generate_pdf_report.py", str(md_file), "-o", str(out_pdf)]
            ):
                self.assertEqual(pdfgen.main(), 0)

            self.assertEqual(existing_html.read_text(encoding="utf-8"), "KEEP ME INTACT")
            self.assertTrue(out_pdf.is_file())


class TestWebappCrmSecurity(unittest.TestCase):
    def test_path_traversal_atomic_save_and_escaped_status(self) -> None:
        with tempfile.TemporaryDirectory() as td:
            td_path = pathlib.Path(td)
            orig_crm = crm_app.CRM_PATH
            orig_prop = crm_app.PROPOSALS_DIR
            try:
                crm_app.CRM_PATH = td_path / "nested" / "prospects.json"
                crm_app.PROPOSALS_DIR = td_path / "proposals"
                crm_app.PROPOSALS_DIR.mkdir()
                (td_path / "secret.pdf").write_bytes(b"%PDF-1.4 secret")
                (crm_app.PROPOSALS_DIR / "acme.com-proposal.pdf").write_bytes(b"%PDF-1.4 ok")

                self.assertIsNone(crm_app.find_pdf({"domain": "../secret"}))
                self.assertIsNone(crm_app.find_pdf({"domain": "../../etc/passwd"}))
                self.assertIsNone(crm_app.find_pdf({"domain": "acme.com/../../secret"}))
                self.assertIsNone(crm_app.find_pdf({"domain": "*"}))
                found = crm_app.find_pdf({"domain": "acme.com"})
                self.assertIsNotNone(found)
                self.assertEqual(found.name, "acme.com-proposal.pdf")

                crm_app.save_prospects([{"id": "P-1", "domain": "acme.com", "status": "<script>x</script>"}])
                self.assertTrue(crm_app.CRM_PATH.is_file())

                client = crm_app.app.test_client()
                resp = client.post("/prospect/P-1/status", data={"status": "invalid"})
                self.assertEqual(resp.status_code, 200)
                self.assertNotIn(b"<script>", resp.data)
                self.assertIn(b"&lt;script&gt;", resp.data)
            finally:
                crm_app.CRM_PATH = orig_crm
                crm_app.PROPOSALS_DIR = orig_prop


class TestFetchAndScorers(unittest.TestCase):
    def test_ssrf_blocked_across_scripts(self) -> None:
        for bad_url in (
            "http://127.0.0.1/admin",
            "http://169.254.169.254/latest/meta-data/",
            "http://10.0.0.1/",
            "http://localhost:5387/healthz",
            "file:///etc/passwd",
        ):
            ok, _ = fetch_page.validate_public_http_url(bad_url)
            self.assertFalse(ok, f"SSRF check failed to block {bad_url}")
            self.assertTrue(fetch_page.fetch_page(bad_url)["errors"])
            self.assertTrue(fetch_page.fetch_robots_txt(bad_url)["errors"])
            self.assertTrue(llmstxt_generator.validate_llmstxt(bad_url)["issues"])
            self.assertIn("error", citability_scorer.analyze_page_citability(bad_url))

    def test_ssrf_redirect_blocked(self) -> None:
        redirect_resp = MagicMock(status_code=302, headers={"Location": "http://169.254.169.254/latest/meta-data/"})
        with patch.object(
            fetch_page,
            "validate_public_http_url",
            side_effect=[(True, ""), (False, "Blocked non-public target")],
        ), patch.object(fetch_page.requests, "get", return_value=redirect_resp):
            with self.assertRaisesRegex(ValueError, "Blocked non-public"):
                fetch_page.safe_http_get("https://example.com/start")

    def test_robots_case_insensitive_comments_and_relative_sitemap(self) -> None:
        fake_robots = MagicMock(
            status_code=200,
            text="User-agent: gptbot # inline comment\nDisallow: /\nUser-agent: ClaudeBot\nAllow: /\nSitemap: /sitemap.xml\n",
        )
        with patch.object(fetch_page, "validate_public_http_url", return_value=(True, "")), patch.object(
            fetch_page, "safe_http_get", return_value=(fake_robots, [])
        ):
            rb = fetch_page.fetch_robots_txt("https://example.com")
            self.assertEqual(rb["ai_crawler_status"]["GPTBot"], "BLOCKED")
            self.assertEqual(rb["ai_crawler_status"]["ClaudeBot"], "ALLOWED")
            self.assertEqual(rb["sitemaps"], ["https://example.com/sitemap.xml"])

    def test_extract_content_blocks_per_block_tags(self) -> None:
        html_doc = (
            "<h1>One</h1><p>Alpha</p>"
            "<h2>Two</h2><ul><li>Beta</li></ul>"
            "<h3>Three</h3><table><tr><td>Gamma</td></tr></table>"
        )
        blocks = fetch_page.extract_content_blocks(html_doc)
        self.assertEqual(len(blocks), 3)
        self.assertEqual(blocks[0]["tag_types"], ["p"])
        self.assertEqual(blocks[1]["tag_types"], ["ul"])
        self.assertEqual(blocks[2]["tag_types"], ["table"])

    def test_brand_scanner_iso_date(self) -> None:
        with patch.object(brand_scanner.requests, "get", side_effect=Exception("offline")):
            rep = brand_scanner.generate_brand_report("Acme")
        self.assertRegex(rep["analysis_date"], r"^\d{4}-\d{2}-\d{2}$")
        self.assertNotIn("Claude", rep["analysis_date"])

    def test_citability_scorer_dynamic_year(self) -> None:
        sc_2027 = citability_scorer.score_passage("In 2027, Acme grew significantly in the market.")
        sc_old = citability_scorer.score_passage("In 1999, Acme grew significantly in the market.")
        self.assertGreater(sc_2027["breakdown"]["statistical_density"], sc_old["breakdown"]["statistical_density"])

    def test_crm_dashboard_handles_missing_keys(self) -> None:
        crm_dashboard.view_prospect_detail([{"id": "P-99", "audit_file": "~/nonexistent-test-audit.md"}], "P-99")


class TestSupplyChainAndTransparencyInvariants(unittest.TestCase):
    def test_no_hooks_mcp_or_sidecars(self) -> None:
        self.assertFalse((REPO_ROOT / "hooks.json").exists())
        self.assertFalse((REPO_ROOT / "mcp_config.json").exists())
        self.assertFalse((REPO_ROOT / "sidecars").exists())
        self.assertFalse((REPO_ROOT / "sidecars.json").exists())

    def test_no_dangerous_calls_and_explicit_localhost_bind(self) -> None:
        py_files = list(SCRIPTS_DIR.rglob("*.py")) + list((REPO_ROOT / "white-label").rglob("*.py"))
        forbidden = (
            (re.compile(r"\beval\s*\("), "eval("),
            (re.compile(r"\bexec\s*\("), "exec("),
            (re.compile(r"\bos\.system\s*\("), "os.system("),
            (re.compile(r"\bshell\s*=\s*True\b"), "shell=True"),
            (re.compile(r"\b0\.0\.0\.0\b"), "0.0.0.0"),
        )
        for py_file in py_files:
            content = py_file.read_text(encoding="utf-8")
            for pattern, label in forbidden:
                self.assertIsNone(
                    pattern.search(content),
                    f"Forbidden pattern {label} found in {py_file}",
                )

        app_text = (WEBAPP_DIR / "app.py").read_text(encoding="utf-8")
        self.assertIn('host="127.0.0.1"', app_text)

    def test_install_dry_run_creates_nothing(self) -> None:
        with tempfile.TemporaryDirectory() as td:
            target = pathlib.Path(td) / "should-not-exist"
            env = {**os.environ, "GEO_SEO_PLUGIN_DIR": str(target)}
            proc = subprocess.run(
                ["bash", str(REPO_ROOT / "install.sh"), "--dry-run"],
                env=env,
                capture_output=True,
                text=True,
                check=False,
            )
            self.assertEqual(proc.returncode, 0, proc.stderr + proc.stdout)
            self.assertFalse(target.exists(), "--dry-run created the target directory!")

    def test_uninstall_refuses_unsafe_and_unverified_dirs(self) -> None:
        # Protected directory must be refused
        proc_tmp = subprocess.run(
            ["bash", str(REPO_ROOT / "uninstall.sh")],
            env={**os.environ, "GEO_SEO_PLUGIN_DIR": "/tmp"},
            capture_output=True,
            text=True,
            check=False,
        )
        self.assertNotEqual(proc_tmp.returncode, 0)

        # Unrelated directory without geo-seo plugin.json must be refused and kept intact
        with tempfile.TemporaryDirectory() as td:
            marker = pathlib.Path(td) / "keep.txt"
            marker.write_text("important", encoding="utf-8")
            proc_unverified = subprocess.run(
                ["bash", str(REPO_ROOT / "uninstall.sh")],
                env={**os.environ, "GEO_SEO_PLUGIN_DIR": td},
                capture_output=True,
                text=True,
                check=False,
            )
            self.assertNotEqual(proc_unverified.returncode, 0)
            self.assertTrue(marker.exists(), "uninstall.sh deleted an unverified directory!")


if __name__ == "__main__":
    unittest.main()
