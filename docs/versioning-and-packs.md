# 框架版本、产品 Profile 与客户 Extension

## 总体模型

AI Dev Kit 是独立的中央框架仓库。业务产品和客户交付不在 Dev Kit 中建立长期分支，而是在各自工作区锁定一个框架版本，并组合一个产品 Profile 和零个或多个客户/项目 Extensions。

```text
AI Dev Kit Core 0.4.0
        +
CMS Standard Profile 2.3.0
        +
Customer A Extension 1.4.0
        ↓
客户 A 当前开发工作区
```

工作区的 `.devkit/devkit.lock.json` 保存精确版本和内容哈希，`.devkit/active-context.md` 是 Agent 每次任务必须读取的生效规则。新建任务时，`task.json.deliveryFramework` 会记录这套组合。

## 三层职责

| 层 | 保存内容 | 不应保存 |
|---|---|---|
| Core | 通用 SDLC、审批、安全、基础工程 Skills、同步和验证脚本 | 产品模块规则、客户字段和交付地址 |
| Product Profile | 标准产品架构、技术栈、公共模块、API/数据/质量约定 | 单一客户的私有差异 |
| Extension | 客户接口、字段、流程、部署和验收差异 | 对所有项目都适用的通用方法 |

Profile 和 Extension 都是独立 Pack：

```text
cms-standard-dev-pack/
├── devkit-pack.json
├── rules.md
└── skills/
    └── cms-module-development/
        ├── SKILL.md
        └── agents/openai.yaml
```

Pack 可以是独立 Git 仓库，也可以先放在产品工作区中试验。`skills` 下的 Skill 会以目录链接安装到工作区 `.agents/skills`，再由 Claude 适配链接到同一规范源，因此正文只维护一份。后端、前端子仓库自己的 AI 资源采用相同汇聚方式，但仍由相应业务仓库版本化。

## 创建 Pack

以下命令假设已经选择当前锁定的发布目录：

```powershell
$devKitPath = 'D:/ai-develop/ai-dev-kit-releases/0.4.0'
```
创建标准产品 Profile：

```powershell
pwsh "$devKitPath/scripts/New-DevKitPack.ps1" `
  -PackPath ../cms-standard-dev-pack `
  -Kind profile `
  -Name cms-standard `
  -Version 1.0.0
```

创建客户 Extension：

```powershell
pwsh "$devKitPath/scripts/New-DevKitPack.ps1" `
  -PackPath ../customer-a-dev-pack `
  -Kind extension `
  -Name customer-a `
  -Version 1.0.0
```

在工作区 `.devkit/devkit.config.json` 中组合：

```json
{
  "framework": {
    "version": "0.4.0",
    "profile": {
      "name": "cms-standard",
      "version": "1.0.0",
      "path": "../cms-standard-dev-pack"
    },
    "extensions": [
      {
        "name": "customer-a",
        "version": "1.0.0",
        "path": "../customer-a-dev-pack"
      }
    ]
  }
}
```

然后运行同步和校验：

```powershell
pwsh "$devKitPath/scripts/Sync-DevKitAdapters.ps1" -WorkspacePath .
pwsh "$devKitPath/scripts/Test-DevWorkspace.ps1" -WorkspacePath .
```

核心 Skill 名称是保留名称；Profile、Extension 和工作区本地 Skill 之间也不得重名。同步遇到冲突会停止，不会覆盖。

## Dev Kit 分支与发布

中央框架使用。正式工作区不直接链接这个可变源码目录，而是链接相应 Tag 的独立发布 checkout：

```text
main                         稳定、随时可发布
feature/<capability>         短期通用能力开发
fix/<problem>                短期修复
release/1.x                  只有确需长期维护旧大版本时建立
v1.2.0                       正式版本 Tag
```

不要建立 `customer-a`、`customer-b` 或具体产品版本的长期 Dev Kit 分支。产品与客户版本属于业务仓库或相应 Pack 仓库。

正式发布前更新 `devkit.manifest.json` 的版本并打 Tag。工作区升级时：

1. 从目标 Tag 准备独立的只读 checkout，并把 `devKitPath` 指向它；不要切换正在开发的中央源码工作树来影响所有项目。
2. 显式修改 `framework.version`。
3. 运行同步，审阅新的 `devkit.lock.json` 和 `active-context.md`。
4. 运行工作区校验和一个真实任务试验后再推广。

同一版本内容哈希发生变化时，同步默认拒绝。这通常说明有人修改了发布内容但没有升级版本。在 feature 分支本地开发时，审阅后可以显式使用：

```powershell
pwsh "$devKitPath/scripts/Sync-DevKitAdapters.ps1" `
  -WorkspacePath . `
  -AcceptSourceChanges
```

正式发布不能依赖这个开关，应提升 Core 或 Pack 版本。

## 能力回馈到 Core

客户或产品中的做法只有满足以下条件才进入 Core：

1. 至少可能被两个独立项目复用。
2. 已移除客户名称、私有数据和产品专属假设。
3. 属于交付方法或通用工程能力，而不是业务规则。
4. 有可验证示例、自动测试或明确退出条件。

候选能力先保存在 Profile 或 Extension，通过真实交付验证；再建立 Dev Kit `feature/*` 分支提炼，完成框架自检和跨项目试验后合并 `main` 并随新版本发布。
