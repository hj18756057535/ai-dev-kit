---
name: consume-openapi-contract
description: 查询、验证和消费 Swagger 2.0 或 OpenAPI 3.x 服务契约，并把选定操作转成可追溯的类型、客户端和集成证据。用于前后端联调、外部 API 接入、契约差异检查或生成代码治理；设计或修改提供方契约使用 design-api-contract。
---

# OpenAPI 契约消费

把服务契约视为版本化输入。查询可以只读执行；生成类型、修改客户端或接入业务代码前，要求相关 Spec、Design 和 Plan 已批准。

## 锁定契约来源

1. 记录来源 URL/文件、服务/分组、环境、规范版本、获取时间和内容指纹。优先使用发布制品或与目标后端 commit 对应的文档，不从 Swagger UI 页面截图猜契约。
2. 凭证只从批准的环境变量或连接器读取，不写入注册表、命令日志、缓存、任务文档或代码。远程访问失败时报告权限/网络阻塞，不反复尝试或改用不可信镜像。
3. 识别 Swagger 2.0 或 OpenAPI 3.x 的实际版本。规范版本与解析、Lint、生成工具的支持范围必须分别验证；“能解析”不代表“能正确生成”。
4. 对大文档先按 tag、path、method 或 operationId 缩小到当前纵向切片，不把整份契约无选择地塞入上下文。

可使用 [scripts/inspect-openapi.mjs](scripts/inspect-openapi.mjs) 对 JSON 文档执行摘要、操作/Schema 查询、指纹和结构差异检查。YAML 输入需要目标工作区已有 `yaml` 包；脚本不会隐式安装依赖。命令和限制见 [references/openapi-consumption-guide.md](references/openapi-consumption-guide.md)。

## 类型和客户端

1. 在 Design 中选择项目已有或经批准的生成器，记录工具、精确版本、配置、输入指纹、输出目录和再生成命令。新生产依赖仍需开发者批准。
2. 明确生成代码所有权：完全生成的目录不手改；手写适配层负责认证、错误映射、重试、取消、观测和面向业务的模型转换。
3. 只生成/维护当前切片需要的操作。保留字段描述、枚举、format、required、nullable、readOnly/writeOnly、deprecated、discriminator、分页、错误和媒体类型语义。
4. JavaScript/TypeScript 必须显式处理 `int64`、decimal、日期时间、二进制、联合类型和未知枚举；不得因旧项目惯例全局改写所有 ID 类型。
5. 真实载荷与契约不一致时保存脱敏证据并回到 `$design-api-contract` 或提供方修复流程，不静默让调用方类型偏离契约。

## 差异和验证

1. 生成前刷新来源并比对指纹。输入变化时先检查已选操作和引用 Schema 的差异，再决定是否重新生成。
2. 删除操作/字段、收紧 required、类型/format/枚举变化、响应码/媒体类型变化、认证变化和语义变化都按潜在破坏性变更审查；通用结构 diff 不能替代语义 Review。
3. 使用契约样例和脱敏真实样例验证序列化、反序列化、错误、空值、分页、认证和超时；条件允许时运行 mock/contract test 和目标环境联调。
4. 在 `DESIGN.md`、`CHANGES.md` 和 `TEST-REPORT.md` 记录来源指纹、选定操作、生成命令、手写适配、差异结论、测试证据和未验证项。
5. 前端调用方实现同时使用 `$develop-vue-typescript-frontend`；完成后交给 `$review-and-verify-change`。

