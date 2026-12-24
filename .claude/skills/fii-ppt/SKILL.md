---
name: fii-ppt
description: 用工业富联 FII 官方模板制作或改版可编辑 PowerPoint。用于中文、繁体、英文汇报、领导简报、Slidev 演示、按指定页数生成 PPT 或检查成品。用户说“按公司模板做汇报”即可使用。
---

# FII 演示文稿

按用户给的用途、页数与顺序写。通过本地代码生成，保留可重新构建的页面源文件。

1. **核实内容**。每页回答一个问题。对领导讲具体变化和业务价值，区分试验、开发、上线、验收。数据核对日期、单位、范围和出处，证据与讲稿写进每页末尾的 HTML 注释。需求明确就直接做，只有影响结论的缺口或用户要求先看大纲时才暂停。
2. **确定版式**。保留官方母版、标志、页脚、字体和安全区，详见[设计规范](references/fii-design-system.md)。指定总页数包含所有页面，逐页指定正文就不另加封面。按内容设计，可在本稿 `components/` 和 `style.css` 自定义，按需查[组件](references/layouts-catalog.md)或[动画](references/animation-guide.md)。编辑旧稿时先核对用户手改，以最新版为准，保留原件。
3. **试排**。调用本 Skill 的 `scripts/ppt.ps1`（Windows）或 `bash scripts/ppt`，下称 `ppt`。[环境按需准备](README.md)。首次用 `ppt init <名称> --title "<主题>" --pages <总页数>`，改稿沿用同一目录、同一输出名。编辑 `slides.md`、`deck.yaml` 及必要组件。
   - `ppt export <目录> --draft --qa-pptx`。逐页核对成品渲染、数据和可编辑性；修正后重复试排。缺少渲染环境时去掉 `--qa-pptx` 并说明验证范围。
4. **交付**。检查完成后 `ppt publish <目录>`，只交付返回的最新版 PPTX。历史版保留在 `dist/`。PDF、提示词、源码包、预览图只在用户要求时另交。
