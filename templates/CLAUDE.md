# 项目协作入口

读取 [AGENTS.md](AGENTS.md) 中的项目规则。`.claude/skills` 使用 `.agents/skills` 的同一份技能。

主流程是 `aidev-deliver-new-project`。优先复用已有实现；开发中的内容修订本轮文档，已实现功能的新需求用关联前序的变更文档记录差异。大需求逐步设计、开发和单元测试。默认页面由人工验证，不把代码检查写成人工验收通过。
