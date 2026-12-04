import importlib.util
import json
import tempfile
import unittest
from pathlib import Path

SCRIPT_PATH = Path(__file__).resolve().parent.parent / "scripts" / "check_leaks.py"
if not SCRIPT_PATH.exists():
    SCRIPT_PATH = Path(__file__).resolve().parent.parent / "scripts" / "check-leaks.py"


def load_module():
    spec = importlib.util.spec_from_file_location("check_leaks", SCRIPT_PATH)
    if spec is None or spec.loader is None:
        raise ImportError(f"Cannot load {SCRIPT_PATH}")
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


class CheckLeaksTests(unittest.TestCase):
    def test_clean_placeholder_passes(self):
        mod = load_module()
        findings = mod.scan_text(
            "docs/ejemplo.md",
            "Nunca uses rutas como C:\\Users\\... o /home/<usuario> en la capa comun.",
        )
        self.assertEqual(findings, [])

    def test_real_user_path_fails(self):
        mod = load_module()
        findings_win = mod.scan_text("rules/bad.md", r"Ruta: C:\Users\jdoe\repo")
        findings_nix = mod.scan_text("rules/bad.sh", "cd /home/jdoe/ai-config")
        self.assertTrue(len(findings_win) >= 1)
        self.assertTrue(len(findings_nix) >= 1)

    def test_secrets_fail(self):
        mod = load_module()
        samples = [
            "ghp_1234567890abcdef1234567890abcdef1234",
            "glpat-abcdef1234567890abcd",
            "-----BEGIN RSA PRIVATE KEY-----",
        ]
        for s in samples:
            with self.subTest(sample=s[:12]):
                self.assertTrue(len(mod.scan_text("config.txt", s)) >= 1)

    def test_forbidden_paths_fail(self):
        mod = load_module()
        for rel in ["work/rules/corp.md", "local/knowledge/tabula.md", ".ai-config.local.json"]:
            with self.subTest(rel=rel):
                self.assertTrue(len(mod.scan_path(rel)) >= 1)

    def test_extra_terms_from_local_config_or_arg(self):
        mod = load_module()
        with tempfile.TemporaryDirectory() as tmp:
            cfg = Path(tmp) / ".ai-config.local.json"
            cfg.write_text(json.dumps({"forbiddenTerms": ["intranet-secreta"]}), encoding="utf-8")
            terms = mod.load_extra_terms(local_config_path=cfg)
            findings = mod.scan_text("rules/test.md", "Visita https://intranet-secreta/api", extra_terms=terms)
            self.assertTrue(len(findings) >= 1)


if __name__ == "__main__":
    unittest.main()
