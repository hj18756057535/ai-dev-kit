#!/usr/bin/env python3
"""Compile Slidev extracted DOM geometry (slides.json) onto official FII PPTX templates.

Supports:
- zh-CN / zh-TW / en official FII templates & layouts (cover, toc, content, section, end)
- Native editable shapes, rounded/clipped boxes, gradients, shadows, lines, triangles
- Native embedded PNG images (from <img> and <svg>)
- Multi-run inline rich text & exact browser line-break preservation
- Dynamic page numbers (N/Total) and Slidev <!-- ... --> speaker notes
- Native PowerPoint transitions (fade, push, morph with !!key object matching)
- Native PowerPoint step-grouped entrance animations (<p:timing>: fade, fly-up, wipe)
"""
import argparse
import base64
import copy
import io
import json
import os
import re
from collections import defaultdict

from lxml import etree
from pptx import Presentation
from pptx.enum.shapes import MSO_CONNECTOR, MSO_SHAPE
from pptx.oxml.ns import qn

PX = 6350  # 1920 px = 12192000 EMU (13.333 in)

NS_P = "http://schemas.openxmlformats.org/presentationml/2006/main"
NS_A = "http://schemas.openxmlformats.org/drawingml/2006/main"
NS_MC = "http://schemas.openxmlformats.org/markup-compatibility/2006"
NS_P14 = "http://schemas.microsoft.com/office/powerpoint/2010/main"
NS_P159 = "http://schemas.microsoft.com/office/powerpoint/2015/09/main"

TEMPLATE_MAP = {
    "zh-CN": ("fii-template-zh-CN.pptx", "FII_PPT_Template_简体中文.pptx"),
    "zh-TW": ("fii-template-zh-TW.pptx", "FII_PPT_Template_繁體中文.pptx"),
    "en": ("fii-template-en.pptx", "FII_PPT_Template_English.pptx"),
}

DASH = {"dashed": "dash", "dotted": "sysDot"}


def E(v):
    return int(round(v * PX))


def sub(parent, tag, **attrs):
    e = etree.SubElement(parent, qn(tag))
    for k, v in attrs.items():
        e.set(k, str(v))
    return e


def parse_simple_yaml(path):
    """Minimal stdlib YAML reader for deck.yaml (key: value scalar fields)."""
    if not path or not os.path.exists(path):
        return {}
    out = {}
    with open(path, encoding="utf-8") as f:
        for raw in f:
            line = raw.strip()
            if not line or line.startswith("#") or ":" not in line:
                continue
            k, v = line.split(":", 1)
            k = k.strip()
            v = v.strip()
            if v.startswith('"') and v.endswith('"'):
                v = json.loads(v)
            elif v.startswith("'") and v.endswith("'"):
                v = v[1:-1]
            out[k] = v
    return out


def resolve_font(fw, lang, override=None):
    if override:
        return override
    if lang == "en":
        return "Arial"
    if lang == "zh-TW":
        if fw >= 800:
            return "思源黑體 TW Heavy"
        if fw >= 600:
            return "思源黑體 TW Bold"
        if fw >= 500:
            return "思源黑體 TW Medium"
        return "思源黑體 TW Normal"
    # FII zh-CN corporate font standard (Slide 3 of template)
    if fw >= 800:
        return "思源黑体 CN Heavy"
    if fw >= 600:
        return "思源黑体 CN Bold"
    if fw >= 500:
        return "思源黑体 CN Medium"
    return "思源黑体 CN Normal"


def clr(parent, c):
    e = sub(parent, "a:srgbClr", val=c["hex"].upper())
    if c.get("a", 1) < 0.999:
        sub(e, "a:alpha", val=int(round(c["a"] * 100000)))
    return e


def solid(parent, c):
    f = sub(parent, "a:solidFill")
    clr(f, c)
    return f


def grad_fill(parent, grad):
    gf = sub(parent, "a:gradFill")
    gs_lst = sub(gf, "a:gsLst")
    for st in grad["stops"]:
        gs = sub(gs_lst, "a:gs", pos=int(round(st["pos"] * 100000)))
        clr(gs, st["c"])
    # CSS angle: 0deg=bottom->top, 90deg=left->right; OOXML ang: 0=left->right clockwise in 60000ths deg
    ooxml_deg = (grad.get("angle", 180) - 90) % 360
    sub(gf, "a:lin", ang=int(round(ooxml_deg * 60000)), scaled="1")
    return gf


# ---------- Text ----------
def rpr(tag, style, parent, lang, font_override):
    fw = style.get("fw", 400)
    r = sub(
        parent,
        tag,
        lang="en-US" if lang == "en" else ("zh-TW" if lang == "zh-TW" else "zh-CN"),
        altLang="en-US",
        sz=int(round(style["fs"]) * 50),
        b="1" if fw >= 600 else "0",
        spc=int(round((style.get("ls") or 0) * 50)),
        dirty="0",
    )
    if style.get("color"):
        solid(r, style["color"])
    fam = resolve_font(fw, lang, font_override)
    sub(r, "a:latin", typeface=fam)
    sub(r, "a:ea", typeface=fam)
    sub(r, "a:cs", typeface=fam)
    return r


def add_text(slide, it, lang, font_override, shape=None):
    lines = [l for l in it["lines"] if l.get("text")]
    if not lines:
        return None
    n = len(lines)
    fs = it["fs"]
    centers = [(l["top"] + l["bottom"]) / 2 for l in lines]
    pitch = (centers[-1] - centers[0]) / (n - 1) if n > 1 else None
    cx0, cx1 = it.get("cx0", lines[0]["x"]), it.get("cx1", max(l["x1"] for l in lines))
    container_w = max(0, cx1 - cx0)

    if it["align"] == "center":
        x0, x1, algn, indent = cx0, cx1, "ctr", 0
        need = max(l["x1"] - l["x"] for l in lines) + 8
        if x1 - x0 < need:
            mid = (x0 + x1) / 2
            x0, x1 = mid - need / 2, mid + need / 2
        width = x1 - x0
    elif it["align"] == "right":
        x0, x1, algn, indent = cx0, cx1, "r", 0
        need = max(l["x1"] - l["x"] for l in lines) + 10
        width = max(container_w, need)
        x0 = x1 - width
    else:
        base = min(l["x"] for l in lines[1:]) if n > 1 else lines[0]["x"]
        indent = lines[0]["x"] - base if (n > 1 and lines[0]["x"] - base > 2) else 0
        x0, algn = base, "l"
        measured_w = max(l["x1"] for l in lines) - x0
        # Give safe horizontal margin without spilling far past container box
        buffered_w = measured_w * 1.10 + 14
        if it.get("title"):
            # Title placeholder safely spans up to logo clearance (x=1510) so fallback fonts never wrap
            width = max(buffered_w, 1510 - x0)
        else:
            width = max(buffered_w, min(container_w - (x0 - cx0), buffered_w + 8)) if container_w > 0 else buffered_w

    S = pitch if pitch else fs * 1.42
    cy = (centers[0] + centers[-1]) / 2
    height = (n - 1) * S + fs * 1.65
    y0 = cy - height / 2

    if shape is None:
        shape = slide.shapes.add_textbox(E(x0), E(y0), E(width), E(height))
    else:
        shape.left, shape.top, shape.width, shape.height = E(x0), E(y0), E(width), E(height)

    tx = shape._element.find(qn("p:txBody"))
    for ch in list(tx):
        tx.remove(ch)
    bp = sub(tx, "a:bodyPr", wrap="none", lIns=0, tIns=0, rIns=0, bIns=0, anchor="ctr", rtlCol=0)
    sub(bp, "a:noAutofit")
    sub(tx, "a:lstStyle")
    p = sub(tx, "a:p")
    ppr = sub(p, "a:pPr", marL=0, indent=E(indent), algn=algn)
    ls = sub(ppr, "a:lnSpc")
    if pitch:
        sub(ls, "a:spcPts", val=int(round(S * 50)))
    else:
        sub(ls, "a:spcPct", val=100000)
    sub(sub(ppr, "a:spcBef"), "a:spcPts", val=0)
    sub(sub(ppr, "a:spcAft"), "a:spcPts", val=0)
    sub(ppr, "a:buNone")

    for i, l in enumerate(lines):
        if i:
            rpr("a:rPr", it, sub(p, "a:br"), lang, font_override)
        runs = l.get("runs") or [{"text": l["text"], "fs": it["fs"], "fw": it["fw"], "ls": it.get("ls", 0), "color": it.get("color")}]
        for rn in runs:
            r = sub(p, "a:r")
            rpr("a:rPr", rn, r, lang, font_override)
            sub(r, "a:t").text = rn["text"]

    rpr("a:endParaRPr", it, p, lang, font_override)
    return shape


# ---------- Shapes ----------
def strip_style(shape):
    st = shape._element.find(qn("p:style"))
    if st is not None:
        shape._element.remove(st)


def set_sppr(shape, fill=None, grad=None, line=None, shadow=None):
    spPr = shape._element.spPr
    for tag in ("a:noFill", "a:solidFill", "a:gradFill", "a:ln", "a:effectLst"):
        for e in spPr.findall(qn(tag)):
            spPr.remove(e)
    if grad:
        grad_fill(spPr, grad)
    elif fill:
        solid(spPr, fill)
    else:
        sub(spPr, "a:noFill")
    ln = sub(spPr, "a:ln")
    if line:
        ln.set("w", str(E(line["w"])))
        solid(ln, line["c"])
        sub(ln, "a:prstDash", val=DASH.get(line.get("dash"), "solid"))
    else:
        sub(ln, "a:noFill")
    if shadow and shadow.get("c"):
        eff = sub(spPr, "a:effectLst")
        sh = sub(
            eff,
            "a:outerShdw",
            blurRad=E(shadow["blur"]),
            dist=E(abs(shadow["dy"])),
            dir=5400000,
            algn="t",
            rotWithShape=0,
        )
        c = dict(shadow["c"])
        c["a"] = min(1, c.get("a", 1) * 1.5)
        clr(sh, c)


def corner_geom(shp, W, H, radii):
    tl, tr, br, bl = radii
    spPr = shp._element.spPr
    old = spPr.find(qn("a:prstGeom"))
    geom = etree.Element(qn("a:custGeom"))
    for tag in ("a:avLst", "a:gdLst", "a:ahLst", "a:cxnLst"):
        sub(geom, tag)
    sub(geom, "a:rect", l="l", t="t", r="r", b="b")
    path = sub(sub(geom, "a:pathLst"), "a:path", w=W, h=H)

    def pt(tag, x, y):
        sub(sub(path, tag), "a:pt", x=int(x), y=int(y))

    K = 0.5523

    def bez(c1, c2, end):
        bz = sub(path, "a:cubicBezTo")
        for x, y in (c1, c2, end):
            sub(bz, "a:pt", x=int(x), y=int(y))

    pt("a:moveTo", tl, 0)
    pt("a:lnTo", W - tr, 0)
    if tr:
        bez((W - tr + K * tr, 0), (W, tr - K * tr), (W, tr))
    pt("a:lnTo", W, H - br)
    if br:
        bez((W, H - br + K * br), (W - br + K * br, H), (W - br, H))
    pt("a:lnTo", bl, H)
    if bl:
        bez((bl - K * bl, H), (0, H - bl + K * bl), (0, H - bl))
    pt("a:lnTo", 0, tl)
    if tl:
        bez((0, tl - K * tl), (tl - K * tl, 0), (tl, 0))
    sub(path, "a:close")
    old.addprevious(geom)
    spPr.remove(old)


def add_rect(slide, it):
    x, y, w, h = it["x"], it["y"], it["w"], it["h"]
    line = it.get("line")
    rad = it.get("rad") or 0
    if line:
        lw = line["w"]
        x, y, w, h = x + lw / 2, y + lw / 2, w - lw, h - lw
        rad = max(0, rad - lw / 2)
    if w <= 0.2 or h <= 0.2:
        return None
    clip = it.get("clip")
    kind, adj, squares = MSO_SHAPE.RECTANGLE, [], []
    if it.get("shadow") and not line:
        line = {"w": 1, "c": {"hex": "e3e8f1", "a": 1}, "dash": "solid"}
    if rad > 0.5:
        if abs(w - h) < 1 and rad >= w / 2 - 0.5:
            kind = MSO_SHAPE.OVAL
        else:
            kind, adj = MSO_SHAPE.ROUNDED_RECTANGLE, [min(0.5, rad / min(w, h))]
    elif clip and any(clip["corners"]):
        r = min(clip["rad"], w / 2, h / 2)
        squares = [r if on else 0 for on in clip["corners"]]
    shp = slide.shapes.add_shape(kind, E(x), E(y), E(w), E(h))
    for i, a in enumerate(adj):
        shp.adjustments[i] = a
    strip_style(shp)
    if squares:
        corner_geom(shp, E(w), E(h), [E(v) for v in squares])
    set_sppr(shp, it.get("fill"), it.get("grad"), line, it.get("shadow"))
    return shp


def add_line(slide, it):
    x1, y1, x2, y2 = it["seg"]
    c = slide.shapes.add_connector(MSO_CONNECTOR.STRAIGHT, E(x1), E(y1), E(x2), E(y2))
    strip_style(c)
    spPr = c._element.spPr
    for e in spPr.findall(qn("a:ln")):
        spPr.remove(e)
    ln = sub(spPr, "a:ln", w=E(it["w"]))
    solid(ln, it["c"])
    sub(ln, "a:prstDash", val=DASH.get(it.get("dash"), "solid"))
    return c


def add_tri(slide, it):
    x, y, w, h = it["x"], it["y"], it["w"], it["h"]
    cx, cy = x + w / 2, y + h / 2
    shp = slide.shapes.add_shape(MSO_SHAPE.ISOSCELES_TRIANGLE, E(cx - h / 2), E(cy - w / 2), E(h), E(w))
    shp.rotation = 90
    strip_style(shp)
    set_sppr(shp, it.get("fill"))
    return shp


def add_img(slide, it):
    data_url = it.get("dataUrl") or ""
    if "," not in data_url:
        return None
    raw = base64.b64decode(data_url.split(",", 1)[1])
    return slide.shapes.add_picture(io.BytesIO(raw), E(it["x"]), E(it["y"]), E(it["w"]), E(it["h"]))


# ---------- Transitions & Animations (OOXML) ----------
def add_table(slide, item, lang, font):
    from pptx.dml.color import RGBColor
    from pptx.enum.text import MSO_ANCHOR, PP_ALIGN
    rows = item["rows"]
    n = len(rows[0]["cells"])
    if not n or any(len(row["cells"]) != n for row in rows):
        raise ValueError("表格每行须有相同列数")
    shape = slide.shapes.add_table(len(rows), n, *(E(item[k]) for k in "xywh"))
    table = shape.table
    table.first_row = table.horz_banding = False
    for j, spec in enumerate(rows[0]["cells"]):
        table.columns[j].width = E(spec["width"])
    for i, row in enumerate(rows):
        table.rows[i].height = E(row["height"])
        for j, spec in enumerate(row["cells"]):
            cell = table.cell(i, j)
            cell.vertical_anchor = MSO_ANCHOR.MIDDLE
            cell.margin_top = cell.margin_bottom = 0
            cell.margin_left = cell.margin_right = E(spec["padding"])
            cell.fill.solid()
            cell.fill.fore_color.rgb = RGBColor.from_string((spec["fill"] or {"hex": "ffffff"})["hex"])
            tc = cell._tc.get_or_add_tcPr()
            for side in reversed(("L", "R", "T", "B")):
                ln = etree.Element(qn("a:ln" + side), w="10000")
                if side in ("T", "B") and i > 0:
                    solid(ln, {"hex": "D7E0F0"})
                else:
                    sub(ln, "a:noFill")
                tc.insert(0, ln)
            cell.text = spec["text"]
            for p in cell.text_frame.paragraphs:
                p.alignment = {"center": PP_ALIGN.CENTER, "right": PP_ALIGN.RIGHT}.get(spec["align"], PP_ALIGN.LEFT)
                p.space_before = p.space_after = 0
                p.line_spacing = 1.15
                for run in p.runs:
                    node = rpr("a:rPr", spec, run._r, lang, font)
                    run._r.insert(0, node)
    return shape


def add_chart(slide, item, lang, font):
    from pptx.chart.data import CategoryChartData
    from pptx.dml.color import RGBColor
    from pptx.enum.chart import XL_CHART_TYPE, XL_LABEL_POSITION, XL_TICK_MARK
    from pptx.util import Pt
    import math
    import xlsxwriter
    spec = item["chart"]
    labels, values = spec["labels"], spec["values"]
    if (not labels or len(labels) != len(values) or not spec.get("source")
            or not all(isinstance(v, (float, int)) and math.isfinite(v) and v >= 0 for v in values)):
        raise ValueError("FiiChart 需要等长的类别和非负数值，并注明来源")
    data = CategoryChartData()
    data.categories = labels
    data.add_series(spec["series"], values)
    shape = slide.shapes.add_chart(XL_CHART_TYPE.COLUMN_CLUSTERED, *(E(item[k]) for k in "xywh"), data)
    chart = shape.chart
    # Axis references are unsigned. Some python-pptx templates use negative IDs,
    # which PowerPoint tolerates but strict OOXML readers reject.
    identifiers = {}
    for key in ("c:axId", "c:crossAx"):
        for axis_id in chart._chartSpace.iter(qn(key)):
            axis_id.set("val", identifiers.setdefault(axis_id.get("val"), str(len(identifiers) + 1)))
    chart.has_title = chart.has_legend = False
    chart.value_axis.minimum_scale = 0
    chart.value_axis.maximum_scale = max(1, max(values) * 1.22)
    chart.value_axis.has_major_gridlines = False
    chart.value_axis.visible = False
    chart.category_axis.major_tick_mark = XL_TICK_MARK.NONE
    plot = chart.plots[0]
    plot.gap_width = 75
    plot.has_data_labels = True
    dl = plot.data_labels
    dl.position = XL_LABEL_POSITION.OUTSIDE_END
    dl.show_value = True
    dl.show_category_name = dl.show_series_name = dl.show_legend_key = False
    family = resolve_font(400, lang, font)
    for text, size in ((chart.font, 13), (chart.category_axis.tick_labels.font, 13), (dl.font, 17)):
        text.name = family
        text.size = Pt(size)
        text.bold = size == 17
        text.color.rgb = RGBColor.from_string("173466")
    fill = chart.series[0].format.fill
    fill.solid()
    fill.fore_color.rgb = RGBColor.from_string(spec.get("color", "#2a5bd3").lstrip("#"))
    buf = io.BytesIO()
    with xlsxwriter.Workbook(buf, {"in_memory": True, "strings_to_formulas": False, "strings_to_urls": False}) as book:
        sheet = book.add_worksheet("Sheet1")
        sheet.set_column("A:B", 32)
        style = book.add_format({"font_name": family})
        sheet.write_row(0, 0, ["类别" if lang != "en" else "Category", spec["series"]], style)
        for index, pair in enumerate(zip(labels, values), 1):
            sheet.write_row(index, 0, pair, style)
        sheet.write_string(len(values) + 2, 0, "Source: " + spec["source"], style)
    chart.part.chart_workbook.update_from_xlsx_blob(buf.getvalue())
    return shape


def write_notes(slide, body):
    frame = slide.notes_slide.notes_text_frame
    if not body.startswith("Notes\n"):
        frame.text = body
        return
    frame.clear()
    for i, line in enumerate(body.splitlines()):
        p = frame.add_paragraph() if i else frame.paragraphs[0]
        heading = line in ("Notes", "Sources")
        props = p._p.get_or_add_pPr()
        if heading or not line:
            sub(props, "a:buNone")
        else:
            sub(props, "a:buChar", char="•")
        if line:
            run = p.add_run()
            run.text = line
            run.font.bold = heading


def insert_slide_child(sld_el, child_el, kind):
    """Insert transition / timing in strict OOXML p:sld child order:
    cSld -> clrMapOvr -> transition -> timing -> extLst
    """
    order = [
        f"{{{NS_P}}}cSld",
        f"{{{NS_P}}}clrMapOvr",
        f"{{{NS_P}}}transition",
        f"{{{NS_MC}}}AlternateContent",
        f"{{{NS_P}}}timing",
        f"{{{NS_P}}}extLst",
    ]
    # Remove any existing element of the same kind first
    if kind == "transition":
        for existing in list(sld_el):
            if existing.tag == f"{{{NS_P}}}transition" or (
                existing.tag == f"{{{NS_MC}}}AlternateContent" and existing.find(f".//{{{NS_P}}}transition") is not None
            ):
                sld_el.remove(existing)
        stop_tags = {f"{{{NS_P}}}timing", f"{{{NS_P}}}extLst"}
    else:
        for existing in sld_el.findall(f"{{{NS_P}}}timing"):
            sld_el.remove(existing)
        stop_tags = {f"{{{NS_P}}}extLst"}

    for idx, ch in enumerate(list(sld_el)):
        if ch.tag in stop_tags:
            sld_el.insert(idx, child_el)
            return
    sld_el.append(child_el)


def apply_transition(slide, transition_name):
    t = (transition_name or "none").strip().lower()
    if t in ("none", "false", ""):
        return
    sld = slide._element
    if t == "morph":
        ac = etree.Element(f"{{{NS_MC}}}AlternateContent", nsmap={"mc": NS_MC})
        choice = etree.SubElement(ac, f"{{{NS_MC}}}Choice", nsmap={"p159": NS_P159}, Requires="p159")
        tr1 = etree.SubElement(choice, f"{{{NS_P}}}transition", spd="med")
        etree.SubElement(tr1, f"{{{NS_P159}}}morph", option="byObject")
        fb = etree.SubElement(ac, f"{{{NS_MC}}}Fallback")
        tr2 = etree.SubElement(fb, f"{{{NS_P}}}transition", spd="med")
        etree.SubElement(tr2, f"{{{NS_P}}}fade")
        insert_slide_child(sld, ac, "transition")
    elif t in ("push", "slide-left", "slide"):
        tr = etree.Element(f"{{{NS_P}}}transition", spd="med")
        etree.SubElement(tr, f"{{{NS_P}}}push", dir="l")
        insert_slide_child(sld, tr, "transition")
    else:
        # Default subtle fade (matches fade / fade-out / view-transition fallback)
        tr = etree.Element(f"{{{NS_P}}}transition", spd="med")
        etree.SubElement(tr, f"{{{NS_P}}}fade")
        insert_slide_child(sld, tr, "transition")


def apply_step_animations(slide, step_shapes):
    """Create valid OOXML <p:timing> click groups from {step_num: [(spid, anim), ...]}."""
    if not step_shapes:
        return
    counter = [1]

    def nid():
        v = counter[0]
        counter[0] += 1
        return str(v)

    def make_effect_par(spid, anim, is_first):
        anim = (anim or "fade").lower()
        if anim == "fly-up":
            preset_id, preset_sub, dur = "2", "4", "380"
        elif anim == "wipe":
            preset_id, preset_sub, dur = "22", "8", "400"
        else:
            preset_id, preset_sub, dur = "10", "0", "340"

        par = etree.Element(f"{{{NS_P}}}par")
        ctn = etree.SubElement(
            par,
            f"{{{NS_P}}}cTn",
            id=nid(),
            presetID=preset_id,
            presetClass="entr",
            presetSubtype=preset_sub,
            fill="hold",
            nodeType="clickEffect" if is_first else "withEffect",
        )
        st = etree.SubElement(ctn, f"{{{NS_P}}}stCondLst")
        etree.SubElement(st, f"{{{NS_P}}}cond", delay="0")
        children = etree.SubElement(ctn, f"{{{NS_P}}}childTnLst")

        # 1. Make shape visible at effect start
        s_el = etree.SubElement(children, f"{{{NS_P}}}set")
        c_bhvr = etree.SubElement(s_el, f"{{{NS_P}}}cBhvr")
        sc = etree.SubElement(c_bhvr, f"{{{NS_P}}}cTn", id=nid(), dur="1", fill="hold")
        sst = etree.SubElement(sc, f"{{{NS_P}}}stCondLst")
        etree.SubElement(sst, f"{{{NS_P}}}cond", delay="0")
        tgt = etree.SubElement(c_bhvr, f"{{{NS_P}}}tgtEl")
        etree.SubElement(tgt, f"{{{NS_P}}}spTgt", spid=str(spid))
        al = etree.SubElement(c_bhvr, f"{{{NS_P}}}attrNameLst")
        etree.SubElement(al, f"{{{NS_P}}}attrName").text = "style.visibility"
        to_el = etree.SubElement(s_el, f"{{{NS_P}}}to")
        etree.SubElement(to_el, f"{{{NS_P}}}strVal", val="visible")

        # 2. Visual entrance effect
        filter_val = "wipe(right)" if anim == "wipe" else "fade"
        ae = etree.SubElement(children, f"{{{NS_P}}}animEffect", transition="in", filter=filter_val)
        eb = etree.SubElement(ae, f"{{{NS_P}}}cBhvr")
        etree.SubElement(eb, f"{{{NS_P}}}cTn", id=nid(), dur=dur)
        etgt = etree.SubElement(eb, f"{{{NS_P}}}tgtEl")
        etree.SubElement(etgt, f"{{{NS_P}}}spTgt", spid=str(spid))

        # 3. Subtle upward float for fly-up (3% slide height ~ 32px)
        if anim == "fly-up":
            an = etree.SubElement(children, f"{{{NS_P}}}anim", calcmode="lin", valueType="num")
            ab = etree.SubElement(an, f"{{{NS_P}}}cBhvr", additive="base")
            etree.SubElement(ab, f"{{{NS_P}}}cTn", id=nid(), dur=dur, decel="100000")
            atgt = etree.SubElement(ab, f"{{{NS_P}}}tgtEl")
            etree.SubElement(atgt, f"{{{NS_P}}}spTgt", spid=str(spid))
            aal = etree.SubElement(ab, f"{{{NS_P}}}attrNameLst")
            etree.SubElement(aal, f"{{{NS_P}}}attrName").text = "ppt_y"
            tav_lst = etree.SubElement(an, f"{{{NS_P}}}tavLst")
            t0 = etree.SubElement(tav_lst, f"{{{NS_P}}}tav", tm="0")
            etree.SubElement(etree.SubElement(t0, f"{{{NS_P}}}val"), f"{{{NS_P}}}strVal", val="#ppt_y+0.025")
            t1 = etree.SubElement(tav_lst, f"{{{NS_P}}}tav", tm="100000")
            etree.SubElement(etree.SubElement(t1, f"{{{NS_P}}}val"), f"{{{NS_P}}}strVal", val="#ppt_y")

        return par

    timing = etree.Element(f"{{{NS_P}}}timing")
    tn_lst = etree.SubElement(timing, f"{{{NS_P}}}tnLst")
    root_par = etree.SubElement(tn_lst, f"{{{NS_P}}}par")
    root_ctn = etree.SubElement(root_par, f"{{{NS_P}}}cTn", id=nid(), dur="indefinite", restart="never", nodeType="tmRoot")
    root_ch = etree.SubElement(root_ctn, f"{{{NS_P}}}childTnLst")
    seq = etree.SubElement(root_ch, f"{{{NS_P}}}seq", concurrent="1", nextAc="seek")
    seq_ctn = etree.SubElement(seq, f"{{{NS_P}}}cTn", id=nid(), dur="indefinite", nodeType="mainSeq")
    seq_ch = etree.SubElement(seq_ctn, f"{{{NS_P}}}childTnLst")

    for step_num in sorted(step_shapes.keys()):
        group = step_shapes[step_num]
        if not group:
            continue
        click_par = etree.SubElement(seq_ch, f"{{{NS_P}}}par")
        click_ctn = etree.SubElement(click_par, f"{{{NS_P}}}cTn", id=nid(), fill="hold")
        st1 = etree.SubElement(click_ctn, f"{{{NS_P}}}stCondLst")
        etree.SubElement(st1, f"{{{NS_P}}}cond", delay="indefinite")
        c1 = etree.SubElement(click_ctn, f"{{{NS_P}}}childTnLst")

        grp_par = etree.SubElement(c1, f"{{{NS_P}}}par")
        grp_ctn = etree.SubElement(grp_par, f"{{{NS_P}}}cTn", id=nid(), fill="hold")
        st2 = etree.SubElement(grp_ctn, f"{{{NS_P}}}stCondLst")
        etree.SubElement(st2, f"{{{NS_P}}}cond", delay="0")
        c2 = etree.SubElement(grp_ctn, f"{{{NS_P}}}childTnLst")

        for idx, (spid, anim) in enumerate(group):
            c2.append(make_effect_par(spid, anim, idx == 0))

    prev_lst = etree.SubElement(seq, f"{{{NS_P}}}prevCondLst")
    pc = etree.SubElement(prev_lst, f"{{{NS_P}}}cond", evt="onPrev", delay="0")
    etree.SubElement(etree.SubElement(pc, f"{{{NS_P}}}tgtEl"), f"{{{NS_P}}}sldTgt")

    next_lst = etree.SubElement(seq, f"{{{NS_P}}}nextCondLst")
    nc = etree.SubElement(next_lst, f"{{{NS_P}}}cond", evt="onNext", delay="0")
    etree.SubElement(etree.SubElement(nc, f"{{{NS_P}}}tgtEl"), f"{{{NS_P}}}sldTgt")

    insert_slide_child(slide._element, timing, "timing")


# ---------- Speaker Notes ----------
def parse_notes(md_path):
    with open(md_path, encoding="utf-8-sig") as document:
        lines = document.read().splitlines()
    j = 0
    if lines and lines[0].strip() == "---":
        j = lines.index("---", 1) + 1
    slides = [[]]
    in_fence = False
    while j < len(lines):
        s = lines[j].strip()
        if s.startswith("```"):
            in_fence = not in_fence
            slides[-1].append(lines[j])
            j += 1
            continue
        if not in_fence and s == "---":
            # Skip optional per-slide frontmatter block right after ---
            k = j + 1
            has_fm = False
            while k < len(lines) and (
                re.match(r"^[A-Za-z_][\w-]*\s*:", lines[k])
                or lines[k].startswith("  ")
                or lines[k].startswith("- ")
                or lines[k].strip() == ""
            ):
                if re.match(r"^[A-Za-z_][\w-]*\s*:", lines[k]):
                    has_fm = True
                if lines[k].strip() == "---":
                    break
                k += 1
            if has_fm and k < len(lines) and lines[k].strip() == "---":
                j = k + 1
            else:
                j += 1
            slides.append([])
            continue
        slides[-1].append(lines[j])
        j += 1
    notes = []
    for s in slides:
        found = re.findall(r"<!--(.*?)-->", "\n".join(s), re.S)
        notes.append(found[-1].strip() if found else "")
    return notes


def main():
    ap = argparse.ArgumentParser(description="Compile Slidev DOM geometry into native FII PPTX.")
    ap.add_argument("--data", required=True, help="Path to slides.json")
    ap.add_argument("--md", required=True, help="Path to slides.md")
    ap.add_argument("--out", required=True, help="Output .pptx path")
    ap.add_argument("--template", default=None, help="Explicit .pptx template path (auto-detected by lang if omitted)")
    ap.add_argument("--template-dir", default=None, help="Directory containing FII_PPT_Template_*.pptx")
    ap.add_argument("--deck-yaml", default=None, help="Optional deck.yaml metadata file")
    ap.add_argument("--font", default=None, help="Override font family (e.g. 'PingFang SC' for Quick Look preview)")
    ap.add_argument("--no-animations", action="store_true", help="Disable transitions and step entrance animations")
    args = ap.parse_args()

    with open(args.data, encoding="utf-8") as source:
        data = json.load(source)
    meta = parse_simple_yaml(args.deck_yaml)
    lang = meta.get("lang") or (data[0].get("lang") if data else "zh-CN") or "zh-CN"

    tpl_path = args.template
    if not tpl_path:
        engine_dir = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
        repo_root = os.path.abspath(os.path.join(engine_dir, ".."))
        default_tpl_dir = (
            os.path.join(engine_dir, "templates")
            if os.path.isdir(os.path.join(engine_dir, "templates"))
            else os.path.join(repo_root, "template")
        )
        tpl_dir = args.template_dir or default_tpl_dir
        candidates = TEMPLATE_MAP.get(lang, TEMPLATE_MAP["zh-CN"])
        tpl_path = next(
            (os.path.join(tpl_dir, name) for name in candidates if os.path.exists(os.path.join(tpl_dir, name))),
            os.path.join(tpl_dir, candidates[0]),
        )
    if not os.path.exists(tpl_path):
        raise FileNotFoundError(f"Template not found: {tpl_path}")

    prs = Presentation(tpl_path)
    if (prs.slide_width, prs.slide_height) != (E(1920), E(1080)) or len(prs.slide_layouts) < 4:
        raise ValueError("请选择与内置 FII 版式顺序和尺寸相同的模板")
    lst = prs.slides._sldIdLst
    for sldId in list(lst):
        prs.part.drop_rel(sldId.rId)
        lst.remove(sldId)

    notes = parse_notes(args.md)
    if len(notes) != len(data):
        raise ValueError("讲稿与页面数量不一致")

    lay_cover = prs.slide_layouts[0]
    lay_toc = prs.slide_layouts[1]
    lay_content = prs.slide_layouts[2]
    lay_end = prs.slide_layouts[3]

    page_num_tpl = next(
        (sp._element for sp in lay_content.shapes if sp._element.xpath(".//a:fld[@type='slidenum']")),
        None,
    )
    if page_num_tpl is not None:
        page_num_tpl.getparent().remove(page_num_tpl)

    def add_page_number(slide, num, total):
        if page_num_tpl is None:
            return
        el = copy.deepcopy(page_num_tpl)
        cnv = el.find(".//" + qn("p:cNvPr"))
        for ext in cnv.findall(qn("a:extLst")):
            cnv.remove(ext)
        max_id = max((int(e.get("id")) for e in slide._element.iter(qn("p:cNvPr"))), default=1)
        cnv.set("id", str(max_id + 1))
        cnv.set("name", "页码")
        for fld in el.iter(qn("a:fld")):
            t_el = fld.find(qn("a:t"))
            if t_el is not None:
                t_el.text = str(num)
        for t_el in el.iter(qn("a:t")):
            if t_el.text and t_el.text.startswith("/"):
                t_el.text = f"/{total}"
        slide.shapes._spTree.append(el)

    layout_map = {
        "cover": lay_cover,
        "toc": lay_toc,
        "content": lay_content,
        "section": lay_end,
        "end": lay_end,
    }

    default_transition = meta.get("transition", "fade")
    anim_preset = meta.get("animations", "standard").lower()
    enable_anim = (not args.no_animations) and (anim_preset not in ("none", "off", "false"))

    total_anim_steps = 0
    for d in data:
        lay_name = d.get("layout") or "content"
        lay = layout_map.get(lay_name, lay_content)
        slide = prs.slides.add_slide(lay)
        slide_lang = d.get("lang") or lang
        title_ph = slide.shapes.title if lay is lay_content else None
        used_title = False
        step_shapes = defaultdict(list)
        morph_counters = defaultdict(int)

        for it in d["items"]:
            t = it["t"]
            shp = None
            if t == "text":
                if it.get("title") and title_ph is not None and not used_title:
                    shp = add_text(slide, it, slide_lang, args.font, shape=title_ph)
                    used_title = True
                else:
                    shp = add_text(slide, it, slide_lang, args.font)
                if shp is not None and it.get("role") == "subtitle":
                    shp.name = "Subtitle"
            elif t == "table":
                shp = add_table(slide, it, slide_lang, args.font)
            elif t == "chart":
                shp = add_chart(slide, it, slide_lang, args.font)
            elif t == "rect":
                shp = add_rect(slide, it)
            elif t == "line":
                shp = add_line(slide, it)
            elif t == "tri":
                shp = add_tri(slide, it)
            elif t == "img":
                shp = add_img(slide, it)

            if shp is None:
                continue

            if it.get("morph"):
                key = it["morph"]
                morph_counters[key] += 1
                shp.name = f"!!{key}-{morph_counters[key]}"

            if enable_anim and it.get("step"):
                step_shapes[int(it["step"])].append((shp.shape_id, it.get("anim", "fade")))

        if title_ph is not None and not used_title:
            title_ph._element.getparent().remove(title_ph._element)

        for placeholder in list(slide.placeholders):
            if not placeholder.has_text_frame or not placeholder.text.strip():
                placeholder._element.getparent().remove(placeholder._element)
        if lay is lay_content:
            add_page_number(slide, d["n"], len(data))

        if enable_anim:
            tr = d.get("transition") or default_transition
            if d["n"] > 1:
                apply_transition(slide, tr)
            if step_shapes:
                apply_step_animations(slide, step_shapes)
                total_anim_steps += len(step_shapes)

        note_text = notes[d["n"] - 1]
        if note_text:
            write_notes(slide, note_text)

    if meta.get("title"):
        prs.core_properties.title = meta["title"]
    if meta.get("subtitle"):
        prs.core_properties.subject = meta["subtitle"]
    if meta.get("author"):
        prs.core_properties.author = meta["author"]

    os.makedirs(os.path.dirname(os.path.abspath(args.out)), exist_ok=True)
    prs.save(args.out)
    print(f"saved {args.out} | slides={len(prs.slides)} | lang={lang} | anim_steps={total_anim_steps}")


if __name__ == "__main__":
    main()
