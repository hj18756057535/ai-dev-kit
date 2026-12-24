# FII Slidev Layouts & Components Catalog

All layouts and `Fii*` components are auto-registered by `engine/theme/` (injected automatically by `scripts/ppt`). No imports or `theme:` path needed in `slides.md`.

## 1. Slide Frontmatter Layouts

### `layout: cover`
```yaml
---
lang: zh-CN
layout: cover
brand: AI Agent
coverTitle: "技术能力建设与\n项目落地规划"
subtitle: 2026 年总结与 2027 年建设规划
tags: 现状与问题 / 总体技术架构 / 平台搭建 / 落地与计划
meta: 规划汇报　2026年11月
transition: fade
---
```

### `layout: toc`
```yaml
---
layout: toc
title: 目录
items:
  - { num: "01", title: "现状与问题", desc: "已有能力盘点与核心瓶颈" }
  - { num: "02", title: "总体架构", desc: "六层公共底座与四个边界" }
---
```

### `layout: default` (Standard Content Slide)
```yaml
---
title: 单行主标题（建议 ≤20 字）
subtitle: 一句话副标题，自动附带 FII 红色强调线
takeaway: 底部核心结论条（可选；省略时正文自动增高 70px）
panel: false      # true 时正文外层套淡蓝灰圆角底板
fill: false       # true 时正文为纵向 flex-column，子块自动撑满
transition: fade  # fade | push | morph | none
---
```

### `layout: section` & `layout: end`
```yaml
---
layout: section
num: "01"
title: 总体技术架构
subtitle: 六层公共底座与安全治理边界
---
```
```yaml
---
layout: end
title: 谢谢
subtitle: THANK YOU
---
```

---

## 2. Reusable Body Components

按组件声明传参。自定义块或图表可用 `FiiStep` 包裹以添加动画。

| Component | Best For | Key Props |
|---|---|---|
| `<FiiCols :cols="3">` + `<FiiCard>` | 2/3/4 列要点卡片、对比、后续规划 | `title`, `desc` (`\n` wraps), `meta`, `color` (`blue\|teal\|purple\|navy\|amber\|green\|red`) |
| `<FiiAppMap>` + `<FiiAppRow>` | 左业务应用 `→` 右技术标签映射 | `left-title`, `right-title`; row: `title`, `desc`, `:techs="[...]"`, `color` |
| `<FiiGroups>` + `<FiiGroup>` + `<FiiProblemCard>` | 3 组“现状问题 → 平台解法” | group: `title`, `color`; card: `title`, `desc`, `solve` |
| `<FiiArch>` | 分层技术架构图 + 右侧贯穿治理栏 + 底部基础设施 | `:layers="[{label, tone, chips, step?}]"`, `:bottom-layers="[...]"`, `side-title`, `side-sub`, `:side-items="[...]"` |
| `<FiiMatrix>` + `<FiiPanel>` + `<FiiCapRow>` | 左右双面板能力清单（每项：名称 + 做什么 + `→` 怎么做） | panel: `title`, `subtitle`, `color`; row: `title`, `what`, `how` |
| `<FiiAgentLane>` | 上下双横带产品功能卡（左品牌铭牌 + 右 3 张编号功能卡，最适合一页介绍两个并列产品/Agent） | `name`, `tag`, `summary`, `owners`, `color`, `:cards="[{num?, title, what, how?}]"` |
| `<FiiPillars>` | 单域深度产品展示（顶部深蓝定位条 + 3 根带顶色带的能力支柱卡，避免与分组卡撞脸） | `banner-title`, `:banner-chips="[...]"`, `:items="[{num?, title, sub?, color, blocks:[{label, text}], outcome?}]"` |
| `<FiiKnowledgeGrid>` | 知识库 + 知识图谱双层全景（上 4 列知识库卡 + 下 2×2 单行关联链路图谱卡） | `kb-title`, `kb-sub`, `:repos="[...]"`, `kg-title`, `kg-sub`, `:graphs="[...]"` |
| `<FiiFlow>` | 3–6 步横向端到端流程图 | `heading`, `sub`, `:steps="[{num?, title, desc, tag, step?}]"` |
| `<FiiGantt>` | 月度/季度甘特排程 + 菱形里程碑行 | `:columns="[...]"`, `:rows="[{label, bars:[{start, end, label, tone}], step?}]"`, `:milestones="[{col, label}]"` |
| `<FiiKpis>` | 3–4 个大号核心指标数据卡 | `:items="[{value, unit?, label, desc?, color?, step?}]"` |
| `<FiiSplit ratio="60-40">` + `<FiiFigure>` | 图文混排、架构图/流程图 PNG 嵌入 | `ratio` (`50-50\|60-40\|40-60`); figure: `src`, `caption` |
| `<FiiTable>` | 原生可编辑表格，各行等长 | `:headers="[...]"`, `:rows="[[...]]"`, `:col-widths="[...]"` |
| `<FiiChart>` | 单系列非负柱状图，内嵌 Excel 数据 | `:labels`、`:values`、`series`、`source` 必填，`color` 为六位十六进制色 |
| `<FiiBand>` | 底部共用基础条 / 资源支持条 / 关键边界条 | `label`, `text` or `:chips="[...]"`, `tone` (`purple\|blue\|teal`) |
| `<FiiStep>` | 给任意自定义块包裹声明式点击入场或 Morph 标识 | `step`, `anim`, `morph`, `tag` |

## 3. Embedding Images & Diagrams

Put deck-specific PNG/SVG diagrams in `decks/<folder>/assets/` and reference them with `<FiiFigure src="./assets/diagram.png" caption="..." />`. `extract.js` embeds them as crisp native PowerPoint pictures at exact rendered aspect ratio (`object-fit: contain`).

## 4. 按稿件定制

```vue
<FiiChart :labels="['一月','二月']" :values="[8,12]" series="数量（项）" source="示例数据，仅用于演示" />
```

把专用组件放在本稿 `components/Summary.vue`，在 `slides.md` 的独立行写 `<Summary />`。组件内可用 `<style scoped>` 或本稿 `style.css`。图表值、标签和引用它们的结论尽可能由同一组数据计算。标题和可编辑内容使用真实文字，标准 HTML 文字、背景、边框会按实际布局映射为 PPT 对象。表格用 `FiiTable`，柱状图用 `FiiChart`。任意 SVG 会嵌入为图片，复杂 CSS、特效、合并单元格等不保证完整还原。导出后按成品检查，未支持的效果改为等效的常规布局。
