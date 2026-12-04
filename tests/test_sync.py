import json
import os
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent


class SyncIntegrationTests(unittest.TestCase):
    def _build_fixture(self, tmp: Path) -> tuple[Path, Path]:
        repo = tmp / "ai-config"
        home = tmp / "home"
        (home / ".gemini").mkdir(parents=True)
        (home / ".copilot").mkdir(parents=True)
        (home / ".android-studio").mkdir(parents=True)

        for d in ["rules", "skills", "agents", "hooks/gemini", "hooks/copilot", "plugins", "android-studio/skills", "git"]:
            (repo / d).mkdir(parents=True, exist_ok=True)

        shutil.copy2(REPO_ROOT / "sync.ps1", repo / "sync.ps1")
        shutil.copy2(REPO_ROOT / "sync.sh", repo / "sync.sh")
        if (REPO_ROOT / "git" / "gitignore_global").exists():
            shutil.copy2(REPO_ROOT / "git" / "gitignore_global", repo / "git" / "gitignore_global")

        (repo / "rules" / "comun.md").write_text(
            "---\ntrigger: always_on\n---\n\n# Comun\n\n"
            "<!-- target:gemini -->\nSolo Gemini\n<!-- /target:gemini -->\n"
            "<!-- target:copilot -->\nSolo Copilot\n<!-- /target:copilot -->\n",
            encoding="utf-8",
        )
        (repo / "rules" / "solo-gemini.md").write_text(
            "---\ntrigger: always_on\ntargets: [gemini]\n---\n\n# Solo Gemini\n",
            encoding="utf-8",
        )
        (repo / "rules" / "override.md").write_text(
            "---\ntrigger: always_on\n---\n\nBase\n",
            encoding="utf-8",
        )

        # Capa local/
        (repo / "local" / "rules").mkdir(parents=True)
        (repo / "local" / "rules" / "override.md").write_text(
            "---\ntrigger: always_on\n---\n\nLocalOverride\n",
            encoding="utf-8",
        )
        (repo / "local" / "knowledge").mkdir(parents=True)
        (repo / "local" / "knowledge" / "memory-index.md").write_text(
            "- [2026-12-04] Prueba: leccion de memoria.\n",
            encoding="utf-8",
        )

        # Capa work/
        (repo / "work" / "rules").mkdir(parents=True)
        (repo / "work" / "rules" / "override.md").write_text(
            "---\ntrigger: always_on\n---\n\nWorkOverride\n",
            encoding="utf-8",
        )

        # Archivo ajeno que no debe podarse
        unrelated = home / ".copilot" / "instructions"
        unrelated.mkdir(parents=True, exist_ok=True)
        (unrelated / "ajeno.instructions.md").write_text("# No tocar\n", encoding="utf-8")

        return repo, home

    def _run_sync(self, repo: Path, home: Path, extra_args: list[str] | None = None) -> subprocess.CompletedProcess[str]:
        env = os.environ.copy()
        env["HOME"] = str(home)
        env["USERPROFILE"] = str(home)
        args = extra_args or []
        if sys.platform.startswith("win"):
            cmd = ["powershell", "-NoProfile", "-ExecutionPolicy", "Bypass", "-File", str(repo / "sync.ps1"), *args]
        else:
            cmd = ["bash", str(repo / "sync.sh"), *args]
        return subprocess.run(cmd, env=env, cwd=str(repo), capture_output=True, text=True, check=False)

    def test_precedence_filtering_memory_and_prune(self):
        with tempfile.TemporaryDirectory() as tmpdir:
            repo, home = self._build_fixture(Path(tmpdir))

            res = self._run_sync(repo, home)
            self.assertEqual(res.returncode, 0, msg=res.stdout + "\n" + res.stderr)

            gem_rules = home / ".gemini" / "config" / "plugins" / "migrated-settings" / "rules"
            cop_instr = home / ".copilot" / "instructions"

            # Filtrado targets: y bloques <!-- target:X -->
            self.assertTrue((gem_rules / "solo-gemini.md").is_file())
            self.assertFalse((cop_instr / "solo-gemini.instructions.md").exists())
            gem_comun = (gem_rules / "comun.md").read_text(encoding="utf-8")
            cop_comun = (cop_instr / "comun.instructions.md").read_text(encoding="utf-8")
            self.assertIn("Solo Gemini", gem_comun)
            self.assertNotIn("Solo Copilot", gem_comun)
            self.assertIn("Solo Copilot", cop_comun)
            self.assertNotIn("Solo Gemini", cop_comun)

            # Precedencia comun < local < work
            self.assertIn("WorkOverride", (gem_rules / "override.md").read_text(encoding="utf-8"))

            # Memoria index desplegada
            self.assertTrue((gem_rules / "zz-memory-index.md").is_file())
            self.assertTrue((cop_instr / "zz-memory-index.instructions.md").is_file())

            # Con -NoWork / --no-work prevalece local/
            nowork_flag = "-NoWork" if sys.platform.startswith("win") else "--no-work"
            res2 = self._run_sync(repo, home, [nowork_flag])
            self.assertEqual(res2.returncode, 0, msg=res2.stdout + "\n" + res2.stderr)
            self.assertIn("LocalOverride", (gem_rules / "override.md").read_text(encoding="utf-8"))

            # Poda de obsoletos sin tocar archivos ajenos
            (repo / "rules" / "solo-gemini.md").unlink()
            res3 = self._run_sync(repo, home)
            self.assertEqual(res3.returncode, 0, msg=res3.stdout + "\n" + res3.stderr)
            self.assertFalse((gem_rules / "solo-gemini.md").exists())
            self.assertTrue((cop_instr / "ajeno.instructions.md").is_file())

    def test_pull_only_blocks_push(self):
        with tempfile.TemporaryDirectory() as tmpdir:
            repo, home = self._build_fixture(Path(tmpdir))
            (repo / ".ai-config.local.json").write_text(json.dumps({"gitMode": "pull-only"}), encoding="utf-8")
            push_flag = "-Push" if sys.platform.startswith("win") else "--push"
            res = self._run_sync(repo, home, [push_flag])
            self.assertEqual(res.returncode, 0, msg=res.stdout + "\n" + res.stderr)
            self.assertIn("pull-only", (res.stdout + res.stderr).lower())


if __name__ == "__main__":
    unittest.main()
