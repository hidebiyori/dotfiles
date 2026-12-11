import subprocess
import sys
import tempfile
import unittest
from pathlib import Path


SCRIPT = Path(__file__).resolve().parents[1] / "bin/sync-codex-agents.py"
BEGIN = "<!-- BEGIN:dotfiles-codex-common -->"
END = "<!-- END:dotfiles-codex-common -->"


class SyncCodexAgentsTest(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        (self.root / ".git").mkdir()
        self.target = self.root / "AGENTS.md"

    def run_sync(self, *args):
        return subprocess.run(
            [sys.executable, str(SCRIPT), str(self.root), *args],
            capture_output=True, check=False,
        )

    def test_preview_write_and_check_preserve_project_bytes(self):
        original = b"<!-- BEGIN:nextjs-agent-rules -->\r\noriginal\r\n<!-- END:nextjs-agent-rules -->\r\n"
        self.target.write_bytes(original)
        self.assertEqual(self.run_sync().returncode, 0)
        self.assertEqual(self.target.read_bytes(), original)
        self.assertEqual(self.run_sync("--check").returncode, 1)
        self.assertEqual(self.run_sync("--write").returncode, 0)
        actual = self.target.read_bytes()
        self.assertTrue(actual.startswith(original))
        self.assertNotIn(b"\n", actual.replace(b"\r\n", b""))
        self.assertEqual(actual.count(BEGIN.encode()), 1)
        self.assertIn(b"/workspace/.codex-dotfiles/src/.codex/AGENTS.md", actual)
        self.assertIn(b"github.com/hidebiyori/dotfiles/blob/main/", actual)
        self.assertNotIn("必須 CI".encode(), actual)
        self.assertIn("読みやすい文章のルール".encode(), actual)
        self.assertIn("環境限定の手順は該当時のみ".encode(), actual)
        self.assertNotIn(b"CODEX_SESSION_ID", actual)
        self.assertNotIn(b"~/", actual)
        self.assertNotIn(b"wsl$", actual)
        self.assertEqual(self.run_sync("--write").returncode, 0)
        self.assertEqual(self.run_sync("--check").returncode, 0)
        self.assertEqual(self.target.read_bytes(), actual)

    def test_replace_only_managed_region(self):
        self.target.write_bytes(f"before\n{BEGIN}\nstale\n{END}\nafter\n".encode())
        self.assertEqual(self.run_sync("--write").returncode, 0)
        actual = self.target.read_bytes()
        self.assertTrue(actual.startswith(f"before\n{BEGIN}\n".encode()))
        self.assertTrue(actual.endswith(f"{END}\nafter\n".encode()))
        self.assertNotIn(b"stale", actual)

    def test_bad_marker_and_override_are_rejected(self):
        broken = (BEGIN + "\n").encode()
        self.target.write_bytes(broken)
        self.assertEqual(self.run_sync("--write").returncode, 2)
        self.assertEqual(self.target.read_bytes(), broken)
        self.target.unlink()
        (self.root / "AGENTS.override.md").write_bytes(b"# Override")
        self.assertEqual(self.run_sync("--write").returncode, 2)
        self.assertFalse(self.target.exists())

    def test_missing_agents_is_created(self):
        self.assertEqual(self.run_sync("--write").returncode, 0)
        self.assertTrue(self.target.read_bytes().startswith(BEGIN.encode()))
        self.assertEqual(self.run_sync("--check").returncode, 0)
