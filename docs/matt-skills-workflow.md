# 在 AI Dev Kit 中手动使用 Matt Pocock Skills

`aidev-manage-development` 负责衔接需求、设计、实现与验证。开发者按当下的问题选择下表的一项。上游目前使用 `/grill-with-docs` 和 `/to-tickets`，本机以客户端列出的入口为准。 [上游 Skill 目录](https://github.com/mattpocock/skills#engineering)

## 按改动选择步骤

- **规则清楚的小改或 Bug**。查看原文档和代码，定向修改并跑相关测试。遇到影响结果的业务疑问时，只澄清该疑问。
- **需要分轮开发的功能**。澄清关键问题 → 将已确认的规格写回需求与设计 → 在计划中拆切片 → 每次实现并验证一片。已有清晰需求可从计划继续。新会话带上需求、设计、计划的路径和当前切片标题即可。
- **同一个模块反复难改或难测**。手动做一次架构诊断。选定值得处理的候选后，再把它纳入对应设计和计划。 [上游流程说明](https://github.com/mattpocock/skills/blob/main/skills/engineering/ask-matt/SKILL.md)

## 上游能力与 Kit 的落点

| 手动入口 | 上游做法 | 在 Kit 中怎么用 |
| --- | --- | --- |
| `/grill-with-docs` | 分轮追问，核对代码和文档，随讨论维护术语表与架构决策记录。 [原文](https://github.com/mattpocock/skills/blob/main/skills/engineering/grill-with-docs/SKILL.md) | 先查可查的事实，每轮只问能决定且影响业务或验收的问题，给出建议。已确认的术语和决策写回现有需求、设计或已有术语表。 |
| `/to-spec` | 汇总已有讨论，确认从哪些接口观察测试结果，将规格写入配置的任务追踪器。 [原文](https://github.com/mattpocock/skills/blob/main/skills/engineering/to-spec/SKILL.md) | 范围、规则和验收落在 `-需求.md`，已决定的实现方案落在 `-设计.md`，测试入口及验证方法由计划引用。 |
| `/to-tickets` | 拆出可独立验证、标明依赖的端到端切片，在追踪器中分别建票。本地模式也会分别写文件。 [原文](https://github.com/mattpocock/skills/blob/main/skills/engineering/to-tickets/SKILL.md) | 切片直接写进 `-计划.md` 的任务清单。每片按一个用户可观察的行为组织数据、API、UI 和测试，只列真正阻塞的前置项。 |
| `/implement` | 根据规格或票据实现，在约定的入口做 TDD，检查并审查，最后提交 Git。 [原文](https://github.com/mattpocock/skills/blob/main/skills/engineering/implement/SKILL.md) | 一次实现当前选中的切片。复用现有代码和测试入口，用相关代码测试验证行为并更新原计划。审查按需使用 `aidev-review-changes`，页面由人验收。 |
| `/improve-codebase-architecture` | 从近期改动或指定模块找结构上的摩擦，生成并打开临时 HTML 报告，再讨论选中的候选。 [原文](https://github.com/mattpocock/skills/blob/main/skills/engineering/improve-codebase-architecture/SKILL.md) | 用反复出现的修改成本或测试困难选定范围。先看候选证据和验证办法，选中后再单独进入设计与实现。 |

例如“支持部分退款”可拆成“客服提交申请并在订单详情看到待审核”和“审核人处理该申请并看到审核结果”。后一片依赖前一片，分别为提交和审核写可观察的完成条件。

三份文档沿用 `docs/<功能名>/` 和同一个任务简称。未实现的行为更新本轮原档，已实现行为有新需求时在同目录建立关联前序的变更文档，Bug 修复沿用正确的需求。 [文档维护规则](usage.md#按功能保存文档保留需求变化的前后对照)

## 手动触发

下方提示词可直接在应用项目的聊天里使用，由 Kit 完成对应步骤。已装好外部 Skill 时，也可手动调用客户端显示的入口，带上本次任务、现有文档和允许的动作。上游原版使用自己的追踪器、术语与决策文档约定，部分步骤还会派子 Agent、打开浏览器或提交 Git。遇到原版预设动作超出本轮范围时，用下方提示词获取本地结果。发布、提交和浏览器操作以明确授权为前提。 [上游项目配置](https://github.com/mattpocock/skills/blob/main/skills/engineering/setup-matt-pocock-skills/SKILL.md)

### 澄清

```text
使用 $aidev-manage-development。先读【现有需求/设计】和相关实现，澄清【目标】。
每轮只问眼下能决定、且会改变业务行为或验收的问题，给出建议并等我回答。
最后整理已确认的术语、规则和待决定项，供更新本轮主档。
```

### 写回规格

```text
使用 $aidev-manage-development。把【已确认讨论】写回【任务简称】的现有功能文档。
需求记录范围、规则和验收，设计记录已确定的实现和可测试入口。单列未决项。
本轮交付本地文档，按 Kit 的文档规则处理变更和前序链接。
```

### 拆切片

```text
使用 $aidev-manage-development。按【需求/设计路径】把开发任务放进【计划路径】。
每片写清用户能观察到的结果、完成条件、验证方式和真正阻塞它的依赖。
优先选能独立验证的最小行为，只更新这份计划。
```

### 实现当前切片

```text
使用 $aidev-manage-development。读【需求、设计、计划路径】，实现【切片标题】。
复用现有实现和测试入口，能复现的 Bug 先留失败用例。跑相关代码测试。
把实际进度和验证结果写回本切片，给出人工页面验收的操作与预期。交付到当前工作区。
```

### 诊断架构摩擦

```text
只读检查【模块】里反复出现的【改动或测试困难】。从代码、相关测试和已有记录找证据。
列少量候选，说明位置、当前修改成本、可简化的边界和验证办法。
在回复中给出优先项，等我选中后再讨论是否纳入设计和计划。
```
