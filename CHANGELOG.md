# 变更记录

## 0.2.0

- 重构为主界面上下两排：上排「当前页」（下方 `◀ 当前页 ▶` 翻页控制）与「下一页」，下排为可滚动缩略图条，当前页高亮并自动滚动到可见位置
- 移除预览画面中的英文角标，改用中文标签；深色主题 + 棋盘格透明底
- 修复「输出背景」语义：透明/白色/黑色只填充画布底层，不再改变幻灯片文字颜色
- 修复文字不可见（缺少 `NSGraphicsContext`、EMU→pt 换算）与文字 Y 轴翻转问题
- 新增 `VERSION` 文件，版本号注入 `Info.plist` 并显示在窗口标题
- 新增 `README.md` 与 `docs/` 截图

## 0.1.0

- 初始最小原型：Objective-C + C（AppKit），`dlopen` 动态加载 universal `libndi.dylib`
- PPTX 静态解析与 CoreGraphics RGBA 渲染、PNG 导入、透明演示帧
- 30 fps NDI High Bandwidth 发送与 Finder 自动发现
- `build_app.sh` 双架构编译与 `lipo` 合并，兼容 Intel 与 Apple Silicon Mac
