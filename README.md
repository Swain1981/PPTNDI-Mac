# PPT-NDI Mac

> 当前版本：**v0.5.0**（见 [VERSION](VERSION) / [CHANGELOG.md](CHANGELOG.md)）

把 macOS 上的 PPTX / PNG 页面渲染成带 Alpha 通道的 RGBA 帧，通过 **NDI High Bandwidth** 推送给 OBS（DistroAV）、vMix、Wirecast 等视频软件。支持 Apple Silicon 与老款 Intel Mac（universal 二进制），输出画面可选透明 / 白色 / 黑色背景，方便叠加在直播画面上。

## 界面预览

主界面（左侧：文件列表；右侧上排：当前页 / 下一页；下排：可点击的缩略图条）：

![主界面](docs/screenshot_main.png)

10 页测试文稿的实际渲染效果（透明通道模式导出）：

![10 页渲染总览](docs/screenshot_render_10slides.png)

## 功能

- **侧边文件列表**：列表的「+」新建一个可命名的空白列表项（默认预览空白页）；顶部「添加文件」可多选 PPTX 与图片（PNG/JPG/GIF/TIFF/BMP 等），按顺序导入到当前选中的列表项内成为该项的多页内容；双击或右键列表项可重命名，右键还可上移、下移、清空该项内容或删除列表项；每个列表项各自记住翻页位置
- **拖放导入**：可直接把文件或文件夹拖入窗口；拖入文件导入当前列表项，拖入文件夹则以文件夹名新建列表项并自动展开其中的 PPTX 与图片
- **过渡效果**：预览窗底部中央提供 11 种 macOS 原生 Core Image 过渡（柔和叠化、滑动/条纹擦除、复印机扫描、闪光、圆形收缩、翻页、水波纹、手风琴折叠、遮罩瓦解等），可设方向（0°/90°/180°/270°）与淡入时间（0.1–5.0 秒），采用 smoothstep 缓动，翻页或切换列表时 NDI 输出与预览同步播放
- **输出分辨率**：顶部工具栏可选 640×360、960×540、1280×720、1600×900、1920×1080、2560×1440、3840×2160，发送中也可实时切换
- **退出确认**：点击窗口左上角关闭按钮会先弹出确认框，确认后完全退出应用并停止 NDI 发送，不残留后台进程
- **NDI 发送**：30 fps 持续发送 RGBA 帧，NDI Finder / OBS / vMix 自动发现源；源名可在工具栏自定义
- **输出背景**：透明 / 白色 / 黑色，只改变画布底层填充，不修改幻灯片自身颜色
- **上下两排布局**：上排左侧「当前页」带 `◀ 当前页 ▶` 翻页控制，右侧「下一页」；下排是可横向滚动的缩略图条，当前页高亮并自动滚动到可见位置
- **快捷键**：`←` / `→` / `↑` / `↓` / `空格` 翻页，点击缩略图直接跳转
- **兼容老 Intel Mac**：App 二进制与 `libndi.dylib` 均为 `x86_64 + arm64` universal，最低 macOS 12.0

## 快速开始

```bash
# 1. 获取官方 NDI Runtime for Mac（universal libndi.dylib）
./setup_ndi.sh

# 2. 编译并打包 universal App
./build_app.sh

# 3. 打开
open build/PPTNDI-Mac.app
```

打开后点左侧「+」新建空白列表项，再点「添加文件」或直接把文件/文件夹拖入窗口（文件夹会以名称新建列表项并展开内部文件）；点击列表项切换预览与发送内容，双击或右键列表项可重命名，顶部可选择 NDI 输出分辨率，底部中央可选择过渡效果、方向与淡入时间，再点「启动 NDI 发送」，到 OBS / vMix 的 NDI 源列表中选择设置的源名（默认 `PPT-NDI Mac`）。

仓库内 `tools/generate_test_pptx.py` 可生成 10 页标准测试稿：

```bash
python3 tools/generate_test_pptx.py ~/Downloads/PPTNDI_Test_10Slides.pptx
```

## 环境要求

- macOS 12.0+（Intel 或 Apple Silicon）
- Xcode Command Line Tools（`clang`、`lipo`、`codesign`）
- 网络可访问 `downloads.ndi.tv` 以下载 NDI Runtime for Mac

无需 Node.js、Python 运行时或第三方包管理器；运行时只依赖系统 AppKit / CoreGraphics 与 `libndi.dylib`。

## 项目结构

| 路径 | 说明 |
|---|---|
| `Sources/App/AppDelegate.h/.m` | 主窗口、两排界面布局、翻页与状态管理 |
| `Sources/App/SlideTileView.h/.m` | 预览/缩略图切片视图（棋盘格、蓝框、角标、点击） |
| `Sources/App/PlaylistItem.h/.m` | 侧边栏列表项模型（可重命名、页集合与翻页位置） |
| `Sources/App/PlaylistPage.h/.m` | 列表项内的单页模型（PPTX 单页或图片页） |
| `Sources/App/PlaylistCellView.h/.m` | 侧边栏列表行视图（可编辑名称、页数、当前项高亮） |
| `Sources/App/PlaylistTableView.h/.m` | 侧边栏列表视图（右键弹出上下文菜单） |
| `Sources/App/FrameTransition.h/.m` | Core Image 过渡滤镜集、smoothstep 缓动与预乘 RGBA 帧合成 |
| `Sources/App/SlideRenderer.h/.m` | PPTX 解析（`ditto` + `NSXMLParser`）与 CoreGraphics RGBA 渲染、PNG 导入 |
| `Sources/App/NDISender.h/.m` | 30 fps 定时发送 RGBA 帧 |
| `Sources/CNDI/ndi_bridge.c` | `dlopen` / `dlsym` 动态加载 `libndi.dylib`，封装 NDIlib C ABI |
| `Sources/CNDI/include/ndi_min.h` | 最小 NDIlib 结构体定义 |
| `setup_ndi.sh` | 从官方 NDI Runtime pkg 提取 universal `libndi.dylib` |
| `build_app.sh` | 分别编译 arm64 / x86_64 并 `lipo` 合并，生成 `build/PPTNDI-Mac.app`（含应用图标） |
| `resources/AppIcon.icns` | 应用图标（由 `tools/make_icns.sh` 从 PNG 生成） |
| `tools/` | 测试工具与图标生成脚本：渲染测试、NDI 发现冒烟测试、10 帧预览导出、测试稿生成、`make_icns.sh` |
| `docs/` | 界面与渲染截图 |
| `VERSION` / `CHANGELOG.md` | 版本信息与变更记录 |

## 已知限制

- **仅支持静态页**：当前渲染器解析 PPTX 中的形状与文字，不支持动画时间轴、页面切换特效、嵌入视频、图表、SmartArt、母版/主题继承与精细字体排版
- **Alpha 为预乘格式**：CoreGraphics 输出 `kCGImageAlphaPremultipliedLast`，个别接收端若出现边缘发暗，可在发帧前做 unpremultiply
- **NDI 许可**：`vendor/libndi.dylib` 不随仓库分发（NDI SDK 许可协议 2.d 条），请按 `setup_ndi.sh` 从官方获取；`vendor/libndi_licenses.txt` 为随附的许可声明，分发应用时需一并保留

## 版本

| 版本 | 主要内容 |
|---|---|
| **0.5.0** | 改接 Core Image 11 种过渡滤镜 + smoothstep 缓动与方向设置；顶部新增 NDI 输出分辨率选择；窗口关闭弹确认框后完全退出 |
| 0.4.0 | 窗口拖放导入文件与文件夹（文件夹以名称建列表并展开内部文件）；预览窗底部新增淡入淡出 / 交叉溶解效果与淡入时间设置 |
| 0.3.0 | 左侧文件列表：「+」新建空白列表项、「添加文件」导入到当前列表项、双击/右键重命名与右键菜单（上移/下移/清空/删除）；修复列表双击与右键无响应 |
| 0.2.0 | 上下两排界面（当前页/下一页 + 缩略图条）、中文标签与预览下方翻页按钮；修复输出背景语义与文字渲染/坐标问题；版本号写入 Info.plist 与窗口标题 |
| 0.1.0 | 初始原型：universal App、PPTX/PNG 静态渲染、NDI RGBA 30 fps 发送与自动发现 |

详见 [CHANGELOG.md](CHANGELOG.md)。
