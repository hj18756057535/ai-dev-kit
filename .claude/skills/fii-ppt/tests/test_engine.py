"""无需网络或浏览器，用当前 Python 运行本文件。"""
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

ENGINE = Path(__file__).resolve().parents[1] / "engine"
sys.path[:0] = [str(ENGINE), str(ENGINE / "export")]
import build
import cli
import qa
import runtime


class WorkflowTest(unittest.TestCase):
    def test_versions(self):
        for version in ((22, 18, 0), (24, 11, 0), (24, 19, 0)):
            self.assertTrue(runtime.compatible(version))
        for version in ((22, 17, 0), (23, 1, 0), (24, 10, 0)):
            self.assertFalse(runtime.compatible(version))

    def test_layout(self):
        item = dict(t="text", role="body", fs=16, lines=[
            dict(text="说明", x=120, x1=170, top=400, bottom=420)])
        errors, warnings = qa.inspect_slides([dict(n=1, layout="content", items=[item])])
        self.assertTrue(warnings and not errors)
        for extra in (item, dict(t="table", x=120, y=395, w=220, h=80),
                      dict(t="rect", x=0, y=980, w=200, h=120)):
            self.assertTrue(qa.inspect_slides([dict(n=1, layout="content", items=[item, extra])])[0])

    def test_legacy_names_and_gaps(self):
        with tempfile.TemporaryDirectory() as temp:
            deck = Path(temp)
            (deck / "deck.yaml").write_text('output: "报告(A).pptx"', encoding="utf-8")
            dist = deck / "dist"
            dist.mkdir()
            (dist / "报告(A).pptx").touch()
            self.assertEqual(cli.latest_version(deck)[1].name, "报告(A)-V2.pptx")
            for name in ("报告(A)-V9", "报告(A)-V12", "报告(A)-V3", "其他-V42", "~$报告(A)-V21"):
                (dist / (name + ".pptx")).touch()
            self.assertEqual(cli.latest_version(deck), (dist / "报告(A)-V12.pptx", dist / "报告(A)-V13.pptx"))

    def test_templates_and_repack(self):
        with tempfile.TemporaryDirectory() as temp:
            def run(*args, ok=True):
                r = subprocess.run([sys.executable, "-B", "-X", "utf8", ENGINE / "cli.py", *args],
                                   cwd=temp, capture_output=True, encoding="utf-8")
                self.assertEqual(r.returncode == 0, ok, r.stdout + r.stderr)
                return r.stdout.strip()

            for lang in ("zh-CN", "zh-TW", "en"):
                deck = Path(run("init", lang, "--title", 'Test "A"', "--pages", "3", "--lang", lang))
                md = deck / "slides.md"
                self.assertEqual(len(build.parse_notes(md)), 3)
                self.assertEqual(cli.parse_deck_yaml(deck)["title"], 'Test "A"')
                self.assertEqual(sorted(f.name for f in deck.iterdir()), ["deck.yaml", "slides.md"])
                data = deck / ".build/fii/slides.json"
                data.parent.mkdir(parents=True)
                chart = dict(t="chart", x=80, y=300, w=800, h=400, chart=dict(
                    labels=["A", "B"], values=[1, 2], series="Count", source="Test"))
                cell = dict(text="A", width=400, fill=None, align="left", padding=8, fs=26, fw=400)
                table = dict(t="table", x=1000, y=300, w=400, h=100, rows=[dict(height=100, cells=[cell])])
                items = [dict(n=i, layout="content", lang=lang, items=[chart, table]) for i in range(1, 4)]
                data.write_text(json.dumps(items), encoding="utf-8")
                stamp = data.parent / ".layout.sha256"
                stamp.write_text(cli.source_id(deck) + runtime.digest(data), encoding="ascii")
                if lang == "zh-CN":
                    run("repack", deck, "--draft")
                    self.assertFalse((deck / "dist").exists())
                    run("publish", deck)
                    first, second = cli.latest_version(deck)
                    self.assertTrue(first.name.endswith("-V1.pptx"))
                    self.assertFalse((data.parent / "draft.pptx").exists())
                    run("publish", deck, ok=False)
                    run("repack", deck, "--strict")
                    self.assertEqual(list((deck / "dist").iterdir()), [first])
                    run("repack", deck, "--draft")
                    with first.open("ab") as user:
                        user.write(b"manual edit")
                    run("publish", deck, ok=False)
                    self.assertFalse(second.exists())
                    old = first.read_bytes()
                    md.write_text(md.read_text(encoding="utf-8").replace("讲稿与来源","已修改"), encoding="utf-8")
                    stamp.write_text(cli.source_id(deck) + runtime.digest(data), encoding="ascii")
                    run("repack", deck, "--draft")
                    user_file = deck / "style.css"
                    user_file.write_text("body {}", encoding="utf-8")
                    run("publish", deck, ok=False)
                    self.assertFalse(second.exists())
                    stamp.write_text(cli.source_id(deck) + runtime.digest(data), encoding="ascii")
                    run("repack", deck, "--draft")
                    run("publish", deck)
                    self.assertEqual(first.read_bytes(), old)
                    self.assertTrue(second.is_file())
                    self.assertIn(second.name, run("list"))
                out = deck / "dist/result.pptx"
                run("repack", deck, "--strict", "--out", out)
                original = out.read_bytes()
                run("repack", deck, "--strict", "--out", out, ok=False)
                self.assertEqual(out.read_bytes(), original)
                (deck / "style.css").write_text("body {color: black}", encoding="utf-8")
                run("repack", deck, "--strict", "--out", deck / "dist/other.pptx", ok=False)
                run("qa", deck, "--strict", ok=False)


if __name__ == "__main__":
    unittest.main()
