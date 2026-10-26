# AI Dev Kit

面向**单个新项目**的 AI 协作开发包：产品沟通与设计 → 开发计划 → 全栈实现与单元测试 → 人工页面验收。

日常只需看 **[使用指南与提示词](docs/usage.md)**。AI 根据实际工作选用 Skill，你不需要记住所有名称。

- 大需求按流程逐步推进；小改、调试定向修改与验证，文档按受影响行为是否已实现来处理。
- 先查已有实现，只做当前需要的功能；不预建通用层、兼容层或扩展平台。
- 按功能维护 `docs/<功能名>/`，以任务简称命名需求、设计和计划，完成后不移动目录。未实现内容修订原档，已实现功能的新需求建关联变更文档，保留历史对照。
- 默认做代码检查和单元测试，页面体验由人工验证。

## 开始使用

在 PowerShell 7 中，对已存在的新项目目录执行：

```powershell
pwsh D:/ai-develop/ai-dev-kit/scripts/Initialize-Project.ps1 -ProjectPath D:/projects/my-app
```

然后在该项目里告诉 AI：

```text
使用 $aidev-deliver-new-project。我准备做【产品】，用户是【谁】，要解决【问题】。
先沟通需求和设计，梳理本次范围、关键规则和验收条件；暂不编码。
优先复用已有内容，不做过度设计。
```

初始化只安装技能、简短项目规则和本机环境示例，不生成业务代码、任务目录或空业务文档。可用 `AGENTS.local.md` 保存本机环境，避免重复查找；初始化不生成或覆盖实际本地文件。默认安装 Codex 与 Claude 入口，已有文件冲突时停止且不覆盖。详细安装及更新说明见 [项目接入](docs/adoption.md)。

## 保留的能力

| 用途 | Skill |
|---|---|
| 唯一流程入口 | `aidev-deliver-new-project` |
| 简化实现与自检 | `aidev-keep-changes-simple` |
| 产品需求、交互设计 | `aidev-define-product-requirements`、`aidev-design-product-experience` |
| 全栈开发 | `aidev-develop-java-spring-mybatis`、`aidev-develop-vue-typescript-frontend` |
| 接口、数据与性能 | `aidev-design-api-contract`、`aidev-consume-openapi-contract`、`aidev-evolve-database-schema`、`aidev-optimize-data-access` |
| 按需前端能力 | `aidev-implement-ui-from-figma`、`aidev-manage-frontend-i18n` |
| 审查与验证 | `aidev-review-and-verify-change` |

`.agents/skills` 是规范源，`.claude/skills` 是同源适配。流程规则由 [交付 Skill](.agents/skills/aidev-deliver-new-project/SKILL.md) 维护。Skill 中的工程约束按实际需要使用，不要求逐个执行。

Kit 不维护版本号、版本锁或升级清单。所有技能统一使用 `aidev-` 前缀，便于识别和替换；项目专属技能使用自己的前缀。后续变动让 AI 重新阅读当前 Kit，按需吸收即可。

## 维护 Kit

```powershell
pwsh ./scripts/Test-DevKit.ps1
pwsh ./tests/smoke.ps1
```

前者检查文件、链接和脚本结构；后者验证初始化行为和 OpenAPI 工具。它们不代表实际业务项目或页面验收通过。
