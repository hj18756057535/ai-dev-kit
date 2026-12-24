#!/usr/bin/env python3
"""Automated low-token layout QA for Slidev slides.json + optional PPTX Quick Look PNG render."""
import argparse
import json
import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path
import zipfile


def text_bbox(it, width_safety=1.05):
    lines = [l for l in it.get("lines", []) if l.get("text")]
    if not lines:
        return None
    x0 = min(l["x"] for l in lines)
    x1 = max(l["x1"] for l in lines)
    y0 = min(l["top"] for l in lines)
    y1 = max(l["bottom"] for l in lines)
    # Apply slight width safety factor to catch cross-platform font metric drift early
    w = x1 - x0
    if it.get("align") == "center":
        pad = w * (width_safety - 1.0) / 2
        x0 -= pad
        x1 += pad
    else:
        x1 = x0 + w * width_safety
    return (x0, y0, x1, y1)


def snippet(it, limit=26):
    txt = " ".join(l["text"] for l in it.get("lines", []) if l.get("text")).strip()
    return txt if len(txt) <= limit else txt[:limit] + "…"


def inspect_slides(data):
    errors = []
    warnings = []

    if not data:
        errors.append("No slides to export")
    for slide in data:
        n = slide["n"]
        layout = slide.get("layout", "content")
        texts = [it for it in slide.get("items", []) if it.get("t") == "text" and it.get("lines")]

        if not slide.get("items"):
            errors.append(f"Slide {n}: empty page")
        if any(snippet(it) == "填写本页内容" for it in texts):
            errors.append(f"Slide {n}: unfinished content placeholder")
        for item in slide.get("items", []):
            if item["t"] in ("table", "chart", "img", "rect"):
                bottom = 1018 if layout == "content" else 1081
                if (item["x"] < -1 or item["y"] < -1 or item["x"] + item["w"] > 1921
                        or item["y"] + item["h"] > bottom):
                    errors.append(f"Slide {n}: {item['t']} exceeds usable area")
        # 1. Title checks on content slides
        if layout == "content":
            for it in texts:
                if it.get("role") == "subtitle" and len(it["lines"]) > 1:
                    warnings.append(f"Slide {n}: subtitle wraps, check last line")
                if it.get("role") == "title" or it.get("title"):
                    lines = it["lines"]
                    if len(lines) > 1:
                        errors.append(f"Slide {n}: title wrapped into {len(lines)} lines ({snippet(it, 36)!r})")
                    bb = text_bbox(it, 1.03)
                    if bb and bb[2] > 1530:
                        errors.append(f"Slide {n}: title right edge x={bb[2]:.0f} approaches logo (x=1561): {snippet(it, 32)!r}")

        # 2. Bounds, overflow & minimum font size checks
        boxes = [((it["x"], it["y"], it["x"]+it["w"], it["y"]+it["h"]), it)
                 for it in slide.get("items", []) if it["t"] in ("chart", "table")]
        for it in texts:
            safety = 1.12 if it.get("fw", 400) >= 700 else 1.05
            bb = text_bbox(it, safety)
            if not bb:
                continue
            x0, y0, x1, y1 = bb
            boxes.append((bb, it))

            if x0 < 15 or y0 < 15 or x1 > 1895 or y1 > 1055:
                errors.append(f"Slide {n}: text outside canvas ({x0:.0f},{y0:.0f})-({x1:.0f},{y1:.0f}) {snippet(it)!r}")
            elif layout == "content" and y1 > 1018:
                errors.append(f"Slide {n}: text enters footer zone y={y1:.0f} {snippet(it)!r}")

            cx1 = it.get("cx1")
            if cx1 and it.get("align") == "left" and it.get("role") == "body":
                raw_x1 = max(l["x1"] for l in it["lines"])
                if raw_x1 > cx1 + 10:
                    errors.append(f"Slide {n}: text overflows container by {raw_x1 - cx1:.0f}px ({snippet(it)!r})")

            if it.get("fs", 20) < 18 and it.get("cls") != "pseudo":
                warnings.append(f"Slide {n}: small font {it['fs']:.0f}px ({snippet(it)!r})")

        # 3. Pairwise text-to-text collision detection
        for i in range(len(boxes)):
            ax0, ay0, ax1, ay1 = boxes[i][0]
            it_a = boxes[i][1]
            for j in range(i + 1, len(boxes)):
                bx0, by0, bx1, by1 = boxes[j][0]
                it_b = boxes[j][1]
                ox = min(ax1, bx1) - max(ax0, bx0)
                oy = min(ay1, by1) - max(ay0, by0)
                if ox > 6 and oy > 5:
                    errors.append(
                        f"Slide {n}: text overlap ({ox:.0f}x{oy:.0f}px) between {snippet(it_a)!r} and {snippet(it_b)!r}"
                    )

    return errors, warnings


def inspect_pptx(path, data, md):
    from pptx import Presentation
    from pptx.oxml.ns import qn
    import build
    errors = []
    with zipfile.ZipFile(path) as z:
        if z.testzip():
            return ["PPTX archive integrity failure"]
    prs = Presentation(path)
    if len(prs.slides) != len(data) or not data:
        return ["PPTX page count mismatch"]
    if (prs.slide_width, prs.slide_height) != (12192000, 6858000):
        errors.append("Template dimensions changed")
    notes = build.parse_notes(md) if md else None
    if notes is not None and len(notes) != len(data):
        return ["Note count mismatch"]
    def clean(text):
        return "".join(text.split())
    for i, (page, spec) in enumerate(zip(prs.slides, data), 1):
        items = spec["items"]
        shapes = list(page.shapes)
        ids = [sp.shape_id for sp in shapes]
        if len(ids) != len(set(ids)):
            errors.append(f"Slide {i}: duplicate shape ID")
        if notes and notes[i-1] and (not page.has_notes_slide or
                page.notes_slide.notes_text_frame.text.strip() != notes[i-1].strip()):
            errors.append(f"Slide {i}: notes lost or changed")
        text = [clean(s.text) for s in shapes if s.has_text_frame]
        if spec["layout"] == "content":
            page_fields = [s for s in shapes if s._element.xpath(".//a:fld[@type='slidenum']")]
            if len(page_fields) != 1 or clean(page_fields[0].text) != f"{i}/{len(data)}":
                errors.append(f"Slide {i}: page number mismatch")
        for it in items:
            if it["t"] == "text":
                expected = clean("".join(line["text"] for line in it["lines"]))
                if expected not in text:
                    errors.append(f"Slide {i}: missing editable text ({expected[:22]})")
                else:
                    text.remove(expected)
        for shape in shapes:
            if shape.rotation == 0 and (shape.left < -12700 or shape.top < -12700 or
                    shape.left + shape.width > prs.slide_width + 12700 or
                    shape.top + shape.height > prs.slide_height + 12700):
                errors.append(f"Slide {i}: shape {shape.shape_id} outside canvas")
        tables = [sp.table for sp in shapes if sp.has_table]
        expected = [it["rows"] for it in items if it["t"] == "table"]
        if len(tables) != len(expected):
            errors.append(f"Slide {i}: native table count mismatch")
        for table, rows in zip(tables, expected):
            actual = [[c.text for c in row.cells] for row in table.rows]
            if actual != [[cell["text"] for cell in row["cells"]] for row in rows]:
                errors.append(f"Slide {i}: table data mismatch")
        charts = [sp.chart for sp in shapes if sp.has_chart]
        expected = [it["chart"] for it in items if it["t"] == "chart"]
        if len(charts) != len(expected):
            errors.append(f"Slide {i}: native chart count mismatch")
        for chart, spec_chart in zip(charts, expected):
            axes = {a.get("val") for a in chart._chartSpace.iter(qn("c:axId"))}
            if len(axes) != 2 or any(not 0 < int(axis) < 2 ** 31 for axis in axes) or any(
                    ref.get("val") not in axes for ref in chart._chartSpace.iter(qn("c:crossAx"))):
                errors.append(f"Slide {i}: invalid chart axis reference")
            if (list(chart.series[0].values) != spec_chart["values"] or
                    [c.label for c in chart.plots[0].categories] != spec_chart["labels"] or
                    chart.part.chart_workbook.xlsx_part is None):
                errors.append(f"Slide {i}: chart data mismatch")
        expected_images = sum(it["t"] == "img" for it in items)
        if len(list(page._element.iter(qn("p:pic")))) != expected_images:
            errors.append(f"Slide {i}: missing image")
    return errors


def render_pptx_pngs(pptx_path, out_dir, errors, warnings):
    from pptx import Presentation

    os.makedirs(out_dir, exist_ok=True)
    if os.name == "nt":
        exe = shutil.which("powershell.exe") or shutil.which("pwsh")
        result = subprocess.run([exe, "-NoProfile", "-File", Path(__file__).with_name("render.ps1"),
                                 Path(pptx_path).resolve(), Path(out_dir).resolve()],
                                capture_output=True, text=True, errors="replace", timeout=180)
        if result.returncode:
            raise RuntimeError("PowerPoint render failed: " + result.stderr)
        for line in result.stdout.splitlines():
            if line.startswith("ERROR"):
                errors.append(line)
            elif line.startswith("WARN"):
                warnings.append(line)
        return list(Path(out_dir).glob("page-*.png"))
    with tempfile.TemporaryDirectory(prefix="fii-qa-split-") as tmp:
        total = len(Presentation(pptx_path).slides)
        for i in range(1, total + 1):
            prs = Presentation(pptx_path)
            lst = prs.slides._sldIdLst
            for j, sldId in enumerate(list(lst), 1):
                if j != i:
                    prs.part.drop_rel(sldId.rId)
                    lst.remove(sldId)
            prs.save(os.path.join(tmp, f"slide-{i:02d}.pptx"))

        ql = shutil.which("qlmanage")
        if not ql:
            print("warning: qlmanage not found; skipping PPTX PNG render")
            return []
        single_files = [os.path.join(tmp, f"slide-{i:02d}.pptx") for i in range(1, total + 1)]
        try:
            subprocess.run(
                [ql, "-t", "-s", "1920", "-o", out_dir, *single_files],
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                timeout=25,
                check=False,
            )
        except subprocess.TimeoutExpired:
            print("warning: qlmanage timed out after 25s; skipping Quick Look PNG render")
        rendered = [p for i in range(1, total + 1)
                    if (p := Path(out_dir) / f"slide-{i:02d}.pptx.png").is_file()]
        return rendered


def main():
    ap = argparse.ArgumentParser(description="Automated layout QA for FII Slidev/PPTX slides.")
    ap.add_argument("--data", required=True, help="Path to slides.json")
    ap.add_argument("--md", help="Compare speaker notes against slides.md")
    ap.add_argument("--pptx", default=None, help="PPTX file to verify")
    ap.add_argument("--png-dir", default=None, help="Output directory for Quick Look PNGs")
    ap.add_argument("--strict", action="store_true", help="Exit with code 1 if any layout error is found")
    args = ap.parse_args()

    data = json.load(open(args.data, encoding="utf-8"))
    errors, warnings = inspect_slides(data)

    if args.pptx:
        errors += inspect_pptx(args.pptx, data, args.md)
    if args.pptx and args.png_dir and not errors:
        pngs = render_pptx_pngs(args.pptx, args.png_dir, errors, warnings)
        if len(pngs) != len(data):
            errors.append("Requested PPTX preview is incomplete")
        print(f"QA PPTX PNGs: {len(pngs)} files in {args.png_dir}")
    print(f"QA Summary: slides={len(data)} | errors={len(errors)} | warnings={len(warnings)}")
    for e in errors:
        print(f"  [ERROR] {e}")
    for w in warnings:
        print(f"  [WARN]  {w}")

    if args.strict and errors:
        sys.exit(1)


if __name__ == "__main__":
    main()
