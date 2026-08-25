# 架构说明

AI Dev Kit 分成四层：

```text
人工控制面
  需求 / 审批 / 调试 / 验收 / 合并
                         │
工作流面                 │
  Skills + AGENTS.md + CLAUDE.md
                         │
执行面                   │
  主写入者 + 只读专职 Agent
                         │
证据面                   │
  .agent-work + 质量日志 + Git diff
```

框架分发采用组合锁定模型：

```text
中央 Core 版本
  + 标准产品 Profile 版本
  + 客户/项目 Extension 版本
              ↓
  devkit.lock.json + active-context.md
              ↓
       task.json.deliveryFramework
```

Core、Profile 和 Extension 分别拥有独立版本。产品与客户差异不通过 Dev Kit 长期分支表达；工作区本地 Skill 使用独立名称，框架同步不会删除或覆盖它。


## 安装与发现层

框架采用“源码、发布、工作区”三段式分发，不把中央仓库铺进业务项目：

```text
ai-dev-kit 源码 Git
        ↓ Tag / Release
版本化只读 checkout
        ↓ 目录链接 / 文件适配器
工作区标准发现入口
        ↓
根会话 + 独立需求/后端/前端 Git
```

工作区 `.agents/skills` 是跨工具规范发现入口，但不再是 Core 正文副本。Core、Profile/Extension 和子仓库跨工具 Skill 都从各自所有者目录链接进来；Claude 再从 `.claude/skills` 指向同一正文。Codex 和 Claude 的专属 Agent 分别汇聚到 `.codex/agents`、`.claude/agents`。

子仓库仍拥有自己的规则和 AI 资源。根汇聚解决“从多仓工作区启动时工具能否发现”的问题，子仓库 `AGENTS.md` / `CLAUDE.md` 继续决定这些能力在什么模块和技术边界内适用。

## 控制面

开发者拥有四类不可委托的最终权力：确认需求边界、批准设计和计划、接受风险、完成最终验收与合并。Agent 可以提出建议和准备记录，但不能伪造审批。

## 工作流面

`.agents/skills` 是规范源：

- `analyze-cross-repo-requirement`：把需求 Git 中的文档转成跨仓、可测试的规格。
- `deliver-new-project`：新项目或新模块的阶段式交付。
- `modernize-legacy-project`：从老项目独立副本提炼知识、重构建议和新项目转化包。
- `review-and-verify-change`：独立 Review、质量门和验收证据。
- `design-api-contract`：把 API、前后端和服务调用边界变成可验证契约。
- `consume-openapi-contract`：查询并消费版本化 Swagger/OpenAPI 契约，治理生成代码和差异证据。
- `evolve-database-schema`：管理初始 Schema、增量迁移、兼容窗口和回滚证据。
- `develop-java-spring-mybatis`：在审批后按项目约定交付 Java 后端纵向切片。
- `optimize-data-access`：以证据消除 N+1、循环查库、错误分页和批量访问风险。
- `develop-vue-typescript-frontend`：按批准契约交付现代 Vue/TypeScript 前端纵向切片。
- `implement-ui-from-figma`：把 Figma 结构、变量、组件映射、资源和截图转成可验证前端实现。
- `manage-frontend-i18n`：管理多语言资源、本地化交互和结构一致性验证。

前四个 Skill 管理交付生命周期，其余 Skill 是可组合工程能力。工具专用配置只是适配层，不重复定义核心方法。工作区中的 Core、Pack 和子仓库 Skill 都通过链接进入 `.agents/skills/<name>`；Claude Code 的 `.claude/skills/<name>` 再链接到同一规范源。修改来源仓库正文后，两个工具会读取同一内容。

## 执行面

主 Agent 默认是唯一写入者。专职 Agent 默认只读：

- `repo_explorer`：代码、依赖和运行链路盘点。
- `legacy_analyst`：隐式行为、耦合点和迁移风险分析。
- `quality_reviewer`：正确性、安全性、兼容性和测试缺口 Review。
- `test_analyst`：测试策略、失败归因和证据检查。

这套模型可以映射到 Codex Subagents，也可以映射到 Claude Code Subagents / Agent Teams。并行能力是加速器，不是状态存储；共享事实必须写入任务产物。

## 证据面

每个任务一个目录。对话可以丢失，任务产物不能丢失。核心事实至少包括需求来源和 commit、决策、变更范围、测试命令、退出码、日志、已知风险、回滚方案和人工验收结果。

业务代码仍保存在前后端各自 Git 中；`.agent-work` 保存跨仓协作记录。生产代码变更以各业务仓库的 Git diff 为准，任务目录中的 `CHANGES.md` 只做索引。
