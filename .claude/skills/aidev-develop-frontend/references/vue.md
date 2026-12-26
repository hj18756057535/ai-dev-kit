# Vue 前端参考

仅适用于采用 Vue 3 + TypeScript 的前端项目。通用前端规则见 [SKILL.md](../SKILL.md)。

## 组件与响应式边界

- 优先使用 `<script setup lang="ts">` 与项目既定 TypeScript 严格模式，避免隐式 `any` 或用类型强转绕过校验。
- 明确 `defineProps`、`defineEmits`、`defineModel` 与默认值契约；不直接修改只读 prop，单向数据流与受控边界保持清晰。
- 解构响应式对象或 Pinia Store 时注意保留响应性（按需使用 `storeToRefs` / `toRefs`）；派生展示优先使用 `computed`，不把可派生值重复存回状态并用 `watch` 同步。
- 谨慎使用 `watch` / `watchEffect` 触发副作用，防止重复请求、循环更新或筛选条件切换时的过期响应覆盖新结果。

## 中后台复用与可维护性

- 表单、表格、树形权限和弹窗等中后台页面优先复用项目既有组件库和轻量业务封装；不引入黑盒式的多层配置驱动魔法，保持组件与 `composables` 职责直白可追踪。
- 组件卸载或路由切换时清理定时器、事件监听、流式连接并取消过期请求。

## 验证

- 按项目配置运行 `vue-tsc`（或等价类型检查）、Lint、Vitest/单元测试与构建命令，不以构建通过替代类型检查。
