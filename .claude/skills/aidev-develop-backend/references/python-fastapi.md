# Python / FastAPI 后端参考

仅适用于采用 Python + FastAPI（及常见 Pydantic / SQLAlchemy 组合）的后端项目。通用后端规则见 [SKILL.md](../SKILL.md)。

## 类型护栏与静态检查

- 核心业务模型、Service、Repository 与接口边界使用显式类型注解，避免在业务主路径用裸 `dict` 或 `Any` 绕过契约校验。
- 将项目已配置的静态类型检查（如 `pyright` / `mypy`）和 Lint/格式化（如 `ruff`）作为常规交付检查，不通过大面积 `# type: ignore` 掩盖真实类型问题。
- 金额、比例等精确计算使用 `decimal.Decimal` 并明确量化与舍入规则，不经 `float` 中转。

## FastAPI 与 Pydantic 边界

- 请求/响应 Schema（Pydantic）与持久化 ORM 模型分离；禁止把不可信输入直接解包写入 ORM 对象，防止租户、权限、状态或审计字段被覆盖。
- 局部更新（如 `PATCH`）或清空字段场景，显式区分“字段未传入”（`model_fields_set` / `exclude_unset=True`）和“显式传入 `None`”，与批准契约保持一致。
- 使用 `Depends` 显式注入认证上下文、授权检查、数据库 Session 和业务 Service；Router 只做协议转换与边界校验，不编排多步业务和事务。
- 按批准契约显式控制序列化：`int64` 超安全整数范围以字符串传输、`Decimal` 不默认转成有损 `float`、绝对时刻使用带时区的 `datetime`（UTC）。核对 FastAPI 自动生成的 OpenAPI 与实际运行响应一致。

## 异步与阻塞边界

- `async def` 路由与协程内禁止直接调用同步阻塞 IO（同步数据库驱动、同步 `requests`、大文件解析或重 CPU 计算），以免阻塞事件循环；按项目既定模型保持同步或异步一致，不半同步混用。
- 耗时解析、批量导入导出、模型长任务走项目既定的后台任务/队列边界，不把长耗时调用塞进普通同步 HTTP 请求里。

## 持久化与迁移

- 遵循项目 SQLAlchemy（优先 2.0 强类型 `Mapped` 写法）或既有数据访问层的 Session 与事务生命周期，在明确业务边界提交或回滚。
- 异步 ORM 环境下注意显式预加载（`selectinload` / `joinedload`）或批量查询，防止隐式懒加载触发 `MissingGreenlet` 或 N+1 查询。
- 表结构与索引变化统一通过版本化迁移工具（如 Alembic）演进，不手改数据库结构；配置项集中由类型化配置模型（如 `pydantic-settings`）加载并写明默认值、单位与约束，不记录凭证。

## AI / Agent 能力集成（适用时）

- 系统同时提供前端界面与 AI Tool / MCP 调用时，两者复用同一套业务 Service、参数校验、对象级授权、事务与审计，不让 Agent 绕过业务边界直写数据库。
- 外部模型调用设置显式超时、重试边界和结构化输出校验；记录脱敏后的关联标识与关键耗时，不把 Prompt 中的敏感数据或凭证写入普通日志。
- 用 `pytest` 验证核心业务规则、空值/清空语义、权限隔离、事务回滚与契约序列化，不以仅 Mock 路由层的测试代替真实校验与数据行为验证。
