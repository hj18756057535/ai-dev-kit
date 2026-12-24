#!/usr/bin/env python3
"""Unified self-contained CLI for FII PPT skill: init / preview / export / qa / list."""
import argparse
import datetime as dt
import os
import hashlib
import io
import json
from pathlib import Path
import re
import tempfile
import runtime
import signal
import socket
import subprocess
import sys
import time
import urllib.request
import zipfile

ENGINE_DIR = os.path.realpath(os.path.dirname(__file__))
THEME_DIR = os.path.join(ENGINE_DIR, "theme")
EXPORT_DIR = os.path.join(ENGINE_DIR, "export")
TEMPLATE_DIR = os.path.join(ENGINE_DIR, "templates")
WORKSPACE_DIR = os.path.realpath(os.environ.get("FII_PPT_WORKSPACE") or os.getcwd())
DECKS_DIR = os.path.join(WORKSPACE_DIR, "decks")


def parse_deck_yaml(deck_dir):
    p = os.path.join(deck_dir, "deck.yaml")
    out = {}
    if not os.path.exists(p):
        return out
    with open(p, encoding="utf-8") as f:
        for raw in f:
            line = raw.strip()
            if not line or line.startswith("#") or ":" not in line:
                continue
            k, v = line.split(":", 1)
            k, v = k.strip(), v.strip()
            if v.startswith('"') and v.endswith('"'):
                v = json.loads(v)
            elif v.startswith("'") and v.endswith("'"):
                v = v[1:-1]
            out[k] = v
    return out


def resolve_deck_dir(target):
    if os.path.isdir(target):
        return os.path.realpath(target)
    cand = os.path.join(DECKS_DIR, target)
    if os.path.isdir(cand):
        return os.path.realpath(cand)
    raise FileNotFoundError(f"Deck directory not found: {target} (also checked {cand})")


def free_port():
    with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as s:
        s.bind(("127.0.0.1", 0))
        return s.getsockname()[1]


def wait_http(port, server, timeout=120):
    deadline = time.monotonic() + timeout
    candidates = [f"http://localhost:{port}", f"http://127.0.0.1:{port}"]
    local = urllib.request.build_opener(urllib.request.ProxyHandler({}))
    while time.monotonic() < deadline and server.poll() is None:
        for base in candidates:
            try:
                with local.open(base + "/", timeout=3) as r:
                    if r.status < 500:
                        return base
            except Exception:
                pass
        time.sleep(0.3)
    return None


def terminate_process_tree(proc):
    if proc is None:
        return
    if hasattr(os, "killpg"):
        try:
            os.killpg(os.getpgid(proc.pid), signal.SIGTERM)
        except Exception:
            pass
        try:
            proc.wait(timeout=3)
            return
        except Exception:
            try:
                os.killpg(os.getpgid(proc.pid), signal.SIGKILL)
            except Exception:
                pass
    else:
        try:
            proc.terminate()
            proc.wait(timeout=3)
        except Exception:
            try:
                proc.kill()
            except Exception:
                pass


def cmd_init(args):
    today = dt.date.today()
    slug = args.slug.strip().lower().replace(" ", "-")
    if not re.fullmatch(r"[\w-]+", slug) or not 1 <= args.pages <= 999:
        raise ValueError("请使用中文、字母、数字、下划线或短横线作为目录名，指定正整数页数")
    folder = slug if slug[:4].isdigit() and "-" in slug else f"{today:%Y-%m}-{slug}"
    deck = Path(args.dir or DECKS_DIR).resolve() / folder
    deck.mkdir(parents=True, exist_ok=args.force)
    if any((deck / name).exists() for name in ("deck.yaml", "slides.md")):
        raise FileExistsError("已有稿件请直接编辑，不要再次初始化")
    title = args.title or slug
    filename = re.sub(r'[\\/:*?"<>|\x00-\x1f]', "_", title).strip(" .") or slug
    meta = dict(title=title, subtitle=args.subtitle, author=args.author, date=today.isoformat(),
                lang=args.lang, transition=args.transition, pages=args.pages, output=filename + ".pptx")
    def block(fields):
        return "".join(f"{key}: {json.dumps(value, ensure_ascii=False)}\n" for key, value in fields.items())
    (deck / "deck.yaml").write_text(block(meta), encoding="utf-8")
    pages = []
    for n in range(1, args.pages + 1):
        caption = title if n == 1 else f"第 {n} 页标题"
        fm = dict(layout="default", title=caption)
        if n == 1:
            fm.update(lang=args.lang, transition=args.transition, subtitle=args.subtitle)
        pages.append("---\n" + block(fm) + "---\n\n填写本页内容\n\n<!-- 讲稿与来源 -->")
    (deck / "slides.md").write_text("\n\n".join(pages) + "\n", encoding="utf-8")
    print(deck)


def cmd_preview(args):
    cli, theme = runtime.prepare("preview")
    deck_dir = resolve_deck_dir(args.deck)
    slides_md = os.path.join(deck_dir, "slides.md")
    if not os.path.exists(slides_md):
        raise FileNotFoundError(f"slides.md not found in {deck_dir}")
    cmd = [*cli, slides_md, "--theme", theme, "--port", str(args.port)]
    if args.open:
        cmd.append("--open")
    print(f"Starting Slidev preview on http://127.0.0.1:{args.port} ...")
    os.chdir(deck_dir)
    if os.name == "nt":
        sys.exit(subprocess.run(cmd, check=False).returncode)
    os.execv(cli[0], cmd)


def source_id(deck):
    key = hashlib.sha256()
    key.update((Path(ENGINE_DIR) / "package-lock.json").read_bytes())
    for root in (deck, Path(THEME_DIR), Path(EXPORT_DIR)):
        for base, dirs, files in os.walk(root):
            dirs[:] = sorted(x for x in dirs if x not in {"dist", ".git", "node_modules", "__pycache__"}
                             and not (Path(base) == deck and x == ".build"))
            for name in sorted(files):
                f = Path(base) / name
                if f.parent == deck and f.suffix.lower() in (".pptx", ".pdf"):
                    continue
                key.update(f.relative_to(root).as_posix().encode())
                with f.open("rb") as stream:
                    for chunk in iter(lambda: stream.read(1048576), b""):
                        key.update(chunk)
    return key.hexdigest()


def latest_version(deck):
    output = Path(parse_deck_yaml(deck).get("output") or deck.name + ".pptx")
    if output.name != str(output) or output.suffix.lower() != ".pptx":
        raise ValueError("deck.yaml 中 output 只能是 .pptx 文件名")
    dist = deck / "dist"
    # 旧版未编号成品算作第一版。只认本稿的完整文件名，按数字取最大值。
    number, latest = (1, dist / output) if (dist / output).is_file() else (0, None)
    pattern = re.compile(re.escape(output.stem) + r"-V([1-9][0-9]*)\.pptx", re.I)
    for path in dist.iterdir() if dist.is_dir() else ():
        match = pattern.fullmatch(path.name)
        if match and path.is_file() and int(match[1]) >= number:
            number, latest = int(match[1]), path
    return latest, dist / f"{output.stem}-V{number + 1}.pptx"


def package_id(path, workbook=False):
    # 忽略 ZIP 封装时间，保留正文、备注、图片和图表内嵌工作簿的实际差异。
    result = hashlib.sha256()
    with zipfile.ZipFile(path) as package:
        for name in sorted(package.namelist()):
            data = package.read(name)
            if name == "docProps/core.xml":
                data = re.sub(rb"<dcterms:(created|modified)\b[^>]*>[^<]*</dcterms:\1>", b"", data)
            elif not workbook and name.endswith(".xlsx"):
                data = package_id(io.BytesIO(data), workbook=True)
            result.update(hashlib.sha256(name.encode()).digest())
            result.update(hashlib.sha256(data).digest())
    return result.digest()


def deliver(deck, candidate, out=None):
    if out is None:
        previous, out = latest_version(deck)
        if previous and package_id(previous) == package_id(candidate):
            return previous
    out.parent.mkdir(parents=True, exist_ok=True)
    content = candidate.read_bytes()
    with out.open("xb") as f:
        f.write(content)
    return out


def draft_base(deck):
    latest, _ = latest_version(deck)
    base = latest.name + runtime.digest(latest) if latest else ""
    return source_id(deck) + base


def cmd_publish(args):
    deck = Path(resolve_deck_dir(args.deck))
    cache = deck / ".build/fii"
    candidate, stamp = cache / "draft.pptx", cache / "draft.id"
    if not stamp.is_file() or not candidate.is_file():
        raise RuntimeError("没有待交付的试排稿，请先 export --draft")
    if stamp.read_text(encoding="utf-8") != draft_base(deck) + runtime.digest(candidate):
        raise RuntimeError("源码、试排稿或上一版已变化，请核对后重新试排")
    out = deliver(deck, candidate)
    candidate.unlink()
    stamp.unlink()
    print(f"PPTX: {out}")


def cmd_export(args):
    deck = Path(resolve_deck_dir(args.deck))
    md = deck / "slides.md"
    config = deck / "deck.yaml"
    meta = parse_deck_yaml(deck)
    cache = deck / ".build/fii"
    cache.mkdir(parents=True, exist_ok=True)
    if args.draft:
        (cache / "draft.id").unlink(missing_ok=True)
        base = draft_base(deck)
    out = Path(args.out).absolute() if args.out else None
    if out and (out.suffix.lower() != ".pptx" or out.exists() or out.resolve().is_relative_to(cache.resolve())):
        raise FileExistsError(f"请指定缓存目录之外的新 .pptx 文件：{out}")
    reuse = args.cmd == "repack"
    if reuse:
        if args.font or args.screenshots or args.url:
            raise ValueError("更换字体、指定网址或获取网页截图需要使用 export")
        python = runtime.python_packages()
        if python != Path(sys.executable):
            raise SystemExit(subprocess.call([python, "-X", "utf8", "-B", *sys.argv]))
    else:
        cli, theme = runtime.prepare("export")
    sys.path.insert(0, EXPORT_DIR)
    import build
    pages = len(build.parse_notes(md))
    if any(n and int(n) != pages for n in (args.pages, meta.get("pages"))):
        raise ValueError(f"要求的页数和 slides.md 的 {pages} 页不一致")
    saved = cache / "slides.json"
    stamp = cache / ".layout.sha256"
    with tempfile.TemporaryDirectory(dir=cache) as tmp:
        data = Path(tmp) / "slides.json"
        candidate = Path(tmp) / "candidate.pptx"
        if reuse:
            if not saved.is_file() or not stamp.is_file() or stamp.read_text() != source_id(deck) + runtime.digest(saved):
                raise RuntimeError("排版缓存缺失或来源已变化，请重新 export")
            data = saved
        else:
            server = None
            url = args.url
            with (cache / ".slidev.log").open("w", encoding="utf-8") as log:
                try:
                    if not url:
                        port = free_port()
                        server = subprocess.Popen([*cli, md, "--theme", theme, "--port", str(port), "--log", "error"],
                                                  cwd=deck, stdout=log, stderr=subprocess.STDOUT,
                                                  start_new_session=os.name != "nt")
                        url = wait_http(port, server)
                        if not url:
                            reason = "等待 120 秒超时" if server.poll() is None else f"退出码 {server.returncode}"
                            raise RuntimeError(f"Slidev 未启动（{reason}），见 {log.name}")
                    cap = [cli[0], Path(EXPORT_DIR) / "capture.mjs", "--url", url, "--out", data, "--pages", str(pages)]
                    if args.font:
                        cap.extend(["--font", args.font])
                    if args.screenshots:
                        cap += ["--screenshots", cache / "preview-slidev"]
                    subprocess.run(cap, check=True, timeout=75 + pages * 25)
                finally:
                    terminate_process_tree(server)
        cmd = [sys.executable, Path(EXPORT_DIR) / "build.py", "--data", data, "--md", md,
               "--out", candidate, "--template-dir", TEMPLATE_DIR, "--deck-yaml", config]
        if args.no_animations:
            cmd.append("--no-animations")
        for opt in ("font", "template"):
            if getattr(args, opt):
                cmd.extend(["--" + opt, getattr(args, opt)])
        subprocess.run(cmd, check=True)
        qa = [sys.executable, Path(EXPORT_DIR) / "qa.py", "--data", data, "--pptx", candidate, "--md", md]
        if args.strict or not out:
            qa.append("--strict")
        if args.qa_pptx:
            qa += ["--png-dir", Path(tmp) / "preview"]
        subprocess.run(qa, check=True)
        if args.draft and base != draft_base(deck):
            raise RuntimeError("试排期间稿件或上一版发生变化，请核对后重试")
        preview = cache / "preview"
        if preview.exists():
            preview.rename(Path(tmp) / "old-preview")
        if args.qa_pptx:
            (Path(tmp) / "preview").rename(preview)
            print(f"Preview: {preview}")
        if not reuse:
            data.replace(saved)
            # Never reuse a web preview or custom font as a default local layout.
            prefix = "preview:" if args.url or args.font else ""
            stamp.write_text(prefix + source_id(deck) + runtime.digest(saved), encoding="ascii")
        if args.draft:
            key = base + runtime.digest(candidate)
            candidate.replace(cache / "draft.pptx")
            (cache / "draft.id").write_text(key, encoding="utf-8")
            print(f"Draft: {cache / 'draft.pptx'}")
            return
        out = deliver(deck, candidate, out)
    print(f"PPTX: {out}")


def cmd_qa(args):
    deck = Path(resolve_deck_dir(args.deck))
    data = deck / ".build/fii/slides.json"
    if not data.exists():
        data = deck / "dist/slides.json"
    if not data.is_file():
        raise FileNotFoundError("请先执行 export")
    stamp = data.parent / ".layout.sha256"
    if stamp.exists() and stamp.read_text().removeprefix("preview:") != source_id(deck) + runtime.digest(data):
        raise RuntimeError("素材、代码或排版结果已变化，不能沿用旧报告，请重新 export")
    cmd = [sys.executable, Path(EXPORT_DIR) / "qa.py", "--data", data]
    if args.pptx:
        cmd[0] = runtime.python_packages()
        cmd.extend(["--pptx", args.pptx, "--md", deck / "slides.md"])
    if args.strict:
        cmd.append("--strict")
    raise SystemExit(subprocess.call(cmd))


def cmd_list(_args):
    if not os.path.isdir(DECKS_DIR):
        print(f"No decks directory found in {WORKSPACE_DIR}.")
        return
    entries = sorted(d for d in os.listdir(DECKS_DIR) if os.path.isdir(os.path.join(DECKS_DIR, d)))
    if not entries:
        print(f"No decks created yet in {DECKS_DIR}.")
        return
    for name in entries:
        d = os.path.join(DECKS_DIR, name)
        latest, _ = latest_version(Path(d))
        print(f"- {name} | {latest.name if latest else '尚未交付'}")


def main():
    ap = argparse.ArgumentParser(prog="ppt", description="FII PPT self-contained Slidev -> native PPTX toolchain")
    sub = ap.add_subparsers(dest="cmd", required=True)

    sub.add_parser("setup", help="按需补齐依赖").set_defaults(func=lambda _: runtime.prepare("setup"))
    p_init = sub.add_parser("init", help="Create a new isolated deck directory under ./decks/ (or --dir)")
    p_init.add_argument("slug", help="Deck topic slug (e.g. q1-review or 2026-12-q1-review)")
    p_init.add_argument("--pages", type=int, default=1, help="总页数，默认全部为正文")
    p_init.add_argument("--title", default="", help="Deck title")
    p_init.add_argument("--subtitle", default="", help="Deck subtitle")
    p_init.add_argument("--author", default="", help="Author / department")
    p_init.add_argument("--lang", default="zh-CN", choices=["zh-CN", "zh-TW", "en"])
    p_init.add_argument("--transition", default="fade", choices=["fade", "push", "morph", "none"])
    p_init.add_argument("--dir", default="", help="Custom parent directory for decks (defaults to ./decks)")
    p_init.add_argument("--force", action="store_true")
    p_init.set_defaults(func=cmd_init)

    p_prev = sub.add_parser("preview", help="Start live Slidev preview server for a deck")
    p_prev.add_argument("deck", help="Deck folder name or path")
    p_prev.add_argument("--port", type=int, default=3030)
    p_prev.add_argument("--open", action="store_true")
    p_prev.set_defaults(func=cmd_preview)

    p_exp = sub.add_parser("export", aliases=["repack"], help="Capture Slidev deck, run QA, and compile native FII PPTX")
    p_exp.add_argument("deck", help="Deck folder name or path")
    destination = p_exp.add_mutually_exclusive_group()
    destination.add_argument("--out", default="", help="指定新文件，跳过自动编号")
    destination.add_argument("--draft", action="store_true", help="试排并严格检查，不增加版本号")
    p_exp.add_argument("--url", default="", help="Reuse an already running Slidev URL")
    p_exp.add_argument("--pages", type=int, default=0, help="Explicit slide count override")
    p_exp.add_argument("--template", help="兼容的 FII 母版路径")
    p_exp.add_argument("--font", default="", help="Override font family")
    p_exp.add_argument("--no-animations", action="store_true")
    p_exp.add_argument("--screenshots", action="store_true", help="保存 Slidev 参考图到 .build/fii/preview-slidev/")
    p_exp.add_argument("--qa-pptx", action="store_true", help="渲染成品到 .build/fii/preview/")
    p_exp.add_argument("--strict", action="store_true", help="Fail export if QA finds layout errors")
    p_exp.set_defaults(func=cmd_export)

    publish = sub.add_parser("publish", help="将已检查的试排稿保存为本地版本")
    publish.add_argument("deck")
    publish.set_defaults(func=cmd_publish)

    p_qa = sub.add_parser("qa", help="Run automated layout QA on latest slides.json")
    p_qa.add_argument("deck", help="Deck folder name or path")
    p_qa.add_argument("--pptx", help="同时校验此成品与源文件的一致性")
    p_qa.add_argument("--strict", action="store_true")
    p_qa.set_defaults(func=cmd_qa)

    p_ls = sub.add_parser("list", help="List all decks in ./decks/")
    p_ls.set_defaults(func=cmd_list)

    args = ap.parse_args()
    try:
        args.func(args)
    except (OSError, ValueError, RuntimeError, subprocess.SubprocessError, zipfile.BadZipFile) as exc:
        ap.exit(1, f"{exc}\n")


if __name__ == "__main__":
    main()
