# PPT-NDI Mac

> 当前版本：**v0.2.0**（见 [VERSION](VERSION) / [CHANGELOG.md](CHANGELOG.md)）

把 macOS 上的 PPTX / PNG 页面渲染成带 Alpha 通道的 RGBA 帧，通过 **NDI High Bandwidth** 推送给 OBS（DistroAV）、vMix、Wirecast 等视频软件。支持 Apple Silicon 与老款 Intel Mac（universal 二进制），输出画面可选透明 / 白色 / 黑色背景，方便叠加在直播画面上。

## 界面预览

主界面（上排：当前页 / 下一页；下排：可点击的缩略图条）：

![主界面](docs/screenshot_main.png)

10 页测试文稿的实际渲染效果（透明通道模式导出）：

![10 页渲染总览](docs/screenshot_render_10slides.png)

## 功能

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

打开后点「打开 PPTX」选择文稿（或「打开 PNG」导入带透明通道的图片），再点「启动 NDI 发送」，到 OBS / vMix 的 NDI 源列表中选择设置的源名（默认 `PPT-NDI Mac`）。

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
| `Sources/App/SlideRenderer.h/.m` | PPTX 解析（`ditto` + `NSXMLParser`）与 CoreGraphics RGBA 渲染、PNG 导入 |
| `Sources/App/NDISender.h/.m` | 30 fps 定时发送 RGBA 帧 |
| `Sources/CNDI/ndi_bridge.c` | `dlopen` / `dlsym` 动态加载 `libndi.dylib`，封装 NDIlib C ABI |
| `Sources/CNDI/include/ndi_min.h` | 最小 NDIlib 结构体定义 |
| `setup_ndi.sh` | 从官方 NDI Runtime pkg 提取 universal `libndi.dylib` |
| `build_app.sh` | 分别编译 arm64 / x86_64 并 `lipo` 合并，生成 `build/PPTNDI-Mac.app` |
| `tools/` | 测试工具：渲染测试、NDI 发现冒烟测试、10 帧预览导出、测试稿生成 |
| `docs/` | 界面与渲染截图 |
| `VERSION` / `CHANGELOG.md` | 版本信息与变更记录 |

## 已知限制

- **仅支持静态页**：当前渲染器解析 PPTX 中的形状与文字，不支持动画时间轴、页面切换特效、嵌入视频、图表、SmartArt、母版/主题继承与精细字体排版
- **Alpha 为预乘格式**：CoreGraphics 输出 `kCGImageAlphaPremultipliedLast`，个别接收端若出现边缘发暗，可在发帧前做 unpremultiply
- **NDI 许可**：`vendor/libndi.dylib` 不随仓库分发（NDI SDK 许可协议 2.d 条），请按 `setup_ndi.sh` 从官方获取；`vendor/libndi_licenses.txt` 为随附的许可声明，分发应用时需一并保留

## 版本

| 版本 | 主要内容 |
|---|---|
| **0.2.0** | 上下两排界面（当前页/下一页 + 缩略图条）、中文标签与预览下方翻页按钮；修复输出背景语义与文字渲染/坐标问题；版本号写入 Info.plist 与窗口标题 |
| 0.1.0 | 初始原型：universal App、PPTX/PNG 静态渲染、NDI RGBA 30 fps 发送与自动发现 |

详见 [CHANGELOG.md](CHANGELOG.md)。
