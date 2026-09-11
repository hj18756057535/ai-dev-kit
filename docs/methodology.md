# 方法来源与本地化设计

本框架没有直接复制某个项目的代码，而是组合了四类已经被实践过的思想：

| 来源 | 借鉴点 | 在 AI Dev Kit 中的落点 |
|---|---|---|
| [obra/superpowers](https://github.com/obra/superpowers) | 先澄清和设计、人工确认后计划、按任务开发、Review、完成前验证 | 阶段化可组合 Skills、spec/design/plan 人工门、独立 Review 和可复现证据 |
| [github/spec-kit](https://github.com/github/spec-kit) | Spec-Driven Development，把意图逐步收敛成规格、计划和任务 | `REQUIREMENT.md` → `SPEC.md` → `DESIGN.md` → `PLAN.md` → `TASKS.md` |
| [bmad-code-org/BMAD-METHOD](https://github.com/bmad-code-org/BMAD-METHOD) | 完整 SDLC 角色和阶段化产物 | 需求、架构、实现、测试、Review 的职责分离，以及统一任务目录 |
| [garrytan/gstack](https://github.com/garrytan/gstack) | 把工程师日常工作固化成可直接调用的实用 Skills | 项目级 Skills、工具适配器、短命令脚本和面向开发者的证据输出 |

针对当前团队场景，AI Dev Kit 额外增加了以下约束：

- 产品需求、后端、前端多 Git 仓的来源和 revision 追踪；
- 人工审批由独立脚本记录，Agent 不得自行通过阶段门；
- 主 Agent 单写者、专职 Agent 默认只读，降低并发写冲突；
- 质量门使用可执行文件和参数数组，日志与退出码统一归档；
- 遗留系统使用基线、特征测试、接缝、双轨对比和可回滚切片，不采用大爆炸式重写；
- 框架同时提供 Codex 与 Claude Code 项目级适配器，但核心流程保持工具无关。
