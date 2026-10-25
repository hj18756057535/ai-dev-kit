# 项目协作入口

读取 [AGENTS.md](AGENTS.md) 中的项目规则。`.claude/skills` 使用 `.agents/skills` 的同一份技能。

主流程是 `aidev-deliver-new-project`。优先复用已有实现，只完成当前需求，小改同步原文档，大需求逐步设计、开发和单元测试。默认页面由人工验证，不把代码检查写成人工验收通过。
