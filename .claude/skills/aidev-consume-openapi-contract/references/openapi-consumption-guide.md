# OpenAPI 契约消费指南

## 查询脚本

脚本需要 Node.js 18 或更高版本，支持 Swagger 2.0 和 OpenAPI 3.x JSON 文档；YAML 文档需要目标工作区已经安装 `yaml` 包。

```text
node <skill-dir>/scripts/inspect-openapi.mjs summary --input <file-or-url>
node <skill-dir>/scripts/inspect-openapi.mjs operations --input <file-or-url> --tag users --path /users
node <skill-dir>/scripts/inspect-openapi.mjs operation --input <file-or-url> --method get --path /users/{id}
node <skill-dir>/scripts/inspect-openapi.mjs schemas --input <file-or-url> --name User
node <skill-dir>/scripts/inspect-openapi.mjs fingerprint --input <file-or-url>
node <skill-dir>/scripts/inspect-openapi.mjs diff --before <old-file-or-url> --after <new-file-or-url>
```

通用选项：

- `--timeout-ms <毫秒>`：远程读取超时，默认 30000。
- `--bearer-env <变量名>`：从环境变量读取 Bearer Token。
- `--basic-user-env` 与 `--basic-password-env`：从环境变量读取 Basic Auth。
- `--output <文件>`：写入新证据文件；目标已存在时拒绝覆盖。

脚本的 `diff` 报告操作和 Schema 的增加、删除与结构变化。它不会断言兼容性；参数语义、默认值、授权、错误、业务枚举和服务端行为仍需人工/Agent Review。

## 生成器选择记录

仅采用生成器时，在既有技术设计或生成配置说明中记录所需信息；不用生成器则跳过此表：

| 项目 | 选择 |
|---|---|
| 契约来源、服务和环境 | |
| Swagger/OpenAPI 版本与内容指纹 | |
| Lint/解析工具及版本 | |
| 类型/客户端生成器及版本 | |
| 已验证支持的规范特性 | |
| 生成配置、输出目录和再生成命令 | |
| 生成目录所有权 | |
| 手写适配层职责 | |

OpenAPI 最新规范不等于目标生态已经支持的最佳输入版本。选择提供方能稳定发布、Lint/生成/Mock/测试链路都能正确处理的版本，并记录兼容证据。

## 完成检查

- 来源与目标后端版本可追溯，内容指纹已记录。
- 当前切片的操作、参数、请求体、响应、错误、认证和引用 Schema 已检查。
- 生成代码可由锁定命令重建，生成目录没有混入手改逻辑。
- `int64`、精度、日期时间、nullable、联合类型、枚举和二进制语义经过验证。
- 契约变化已经过结构 diff 和语义 Review。
- 日志、样例和任务证据不含 Token、密码、客户数据或内部基础设施详情。

