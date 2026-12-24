# FII 企业汇报

把整个 `fii-ppt` 文件夹放入 Agent 的技能目录，或让 AI 直接读取 [SKILL.md](SKILL.md)。只需要告诉 AI 受众、素材和页数。例如“给管理层做三页正文，分别讲现有能力、项目价值和经验。用公司简体模板，保留可编辑图表和讲稿。”

## 使用本地代码生成

Windows 在工作区运行下列命令。macOS 和 Linux 将每行的 `& $ppt` 换为 `bash /实际路径/fii-ppt/scripts/ppt`。只在可信来源的稿件目录运行，Slidev 会执行本地 Vue 代码。

```powershell
$ppt = (Resolve-Path ./.agents/skills/fii-ppt/scripts/ppt.ps1).Path
$deck = & $ppt init report --title "项目进展" --pages 3 --lang zh-CN
# 在输出目录编辑 slides.md。封面、目录、尾页均按需选用并计入总页数。
& $ppt export $deck --draft --qa-pptx
# 逐页检查 .build/fii/preview/，修改后重复试排。确认后在本地生成正式版。
& $ppt publish $deck
```

- `deck.yaml` 记录元数据、页数、语言和输出文件名。语言支持 `zh-CN`、`zh-TW`、`en`。同步修改第一页的语言和转场。模板从 `engine/templates` 选择，`--template` 可指定具有相同四个版式顺序、页码字段和画布的 FII 模板。
- 编辑页面时，按需查[排版规范](references/fii-design-system.md)、[组件](references/layouts-catalog.md)、[动画](references/animation-guide.md)。`init` 只写 `deck.yaml` 和 `slides.md`。组件、素材和大纲按需添加。
- `--draft` 只更新内部试排稿，严格检查版式。Windows PowerPoint 或 macOS Quick Look 可用时加 `--qa-pptx` 检查成品渲染。没有对应软件就去掉该参数，并说明未做视觉核对。只有需要交互时才运行 `preview <目录>`。
- 试排图片、日志、排版数据在 `.build/fii/` 循环使用，勿存个人文件。需要重查成品可运行 `qa <目录> --pptx <成品> --strict`。排版未变时可用 `repack <目录> --draft` 复用缓存，变更外部字体、组件或素材后重新 `export`。
- 普通备注放在页末 HTML 注释里。结构化备注首行写 `Notes`，每个讲稿要点独占一行，空两行后写 `Sources`，每个出处一行。事实不清时标明待验证，避免用测试数字推算节省工时。

## 同一份汇报持续改版

- 第一次交付得到 `dist/项目进展-V1.pptx`。后续沿用稿件目录和 `output` 基名，先核对最新 PPTX 中的手改再修改源码。可用 `list` 查看默认工作区各稿件的最新版本。源码只保留当前工作稿，历史 PPTX 仍可编辑，手改不会自动回写源码。
- `publish` 只在本地保存已试排的文件。试排后源码、试排文件或上版成品变化时需重新检查。与最新成品相同就沿用该版，内容有变化按现存最大编号加一，跳过缺号；旧式同名无编号成品按 V1 处理。
- 直接运行 `export <目录>` 会通过严格检查后立即编号。`--out <新文件.pptx>` 仍可用于指定路径，不能覆盖已有文件。已有旧目录无需清理，首次改稿重新 `export`。
- 默认只交付当前 PPTX。按需提供 PDF、提示词或源码；打包源码只选稿件文件、组件和引用的素材，排除依赖、缓存和历次成品。

## 环境和离线使用

`setup` 可以提前准备环境，普通使用无需先运行。优先复用本机或 AI 自带的兼容环境，缺失时下载到用户缓存 `~/.cache/fii-ppt`。不会修改全局软件、永久 PATH 或业务项目依赖。系统或组织限制下载时遵守限制，使用已有的可信离线包。

| 环境 | 检查与处理 |
|---|---|
| Python | 3.10 及以上。缺失时借助 uv 获取独立 3.12，缺库时按 requirements.txt 建独立环境。 |
| Node.js | 复用 22.18 及以上的 22.x 或 24.11 及以上的 24.x，缺失时按官方校验值获取便携版。Slidev 依赖按锁文件缓存。 |
| 排版 | 复用 Chrome、Edge 或已有 Chromium，支持的平台缺失时获取 Chrome Headless Shell。Linux 仍需系统运行库。 |
| 字体 | 采用官方模板字体。在投屏机器核对思源黑体的字重，缺少时可能替换。不会自动安装授权不明的字体。 |

可设置 `FII_PPT_PYTHON`、`FII_PPT_NODE`、`CHROME_BIN` 指向可信可执行文件，`FII_PPT_CACHE` 指向可写缓存。首次使用需要网络和相应权限。内网可在相同系统和架构上预热 `setup`，复制缓存中的 `slidev-*` 目录和必要的便携运行时，指定目标机解释器和浏览器路径。Python 虚拟环境不能直接跨机搬运，缺少 Python 库时，在相同平台和 Python 版本下用 `python -m pip download -r engine/requirements.txt -d <缓存>/wheels` 备好依赖。设置 `FII_PPT_OFFLINE=1` 后运行 `setup` 验证。离线模式约束依赖下载，稿件也应只使用本地图片、字体和组件。

维护引擎时，用已安装所需库的 Python 运行 `python -B -X utf8 tests/test_engine.py -v`，覆盖三套模板、页数、图表与表格、缓存失效和已有文件保护。每次改排版后再实际导出一份稿件，查看最终文件。
