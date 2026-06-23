# GinkoMusic

GinkoMusic 是一款面向 iPhone（iOS 17+）和 Mac（macOS 14+）的个人原生音乐播放器。音乐库完全保存在本机，支持网易云搜索/音源/歌词、本地音频导入、手动下载、歌词、播放队列、备份和恢复。

## 已实现能力

- SwiftData 本地音乐库：歌曲、收藏、歌手、专辑、歌单、历史和下载任务关闭 App 后仍保留。
- 网易云歌曲/歌手/专辑搜索，在线音源与原文/翻译歌词解析，可选 `MUSIC_U` Keychain 存储。
- 本地文件优先播放，播放队列、上一首/下一首、顺序/列表循环/单曲循环/随机、进度跳转、系统媒体控制和睡眠定时器。
- 单曲、专辑和歌单手动下载，音质降级、后台任务、暂停/继续、MD5 校验与手动删除。
- MP3、M4A/AAC、FLAC、ALAC、WAV 导入，内容指纹去重，读取标题/歌手/专辑/封面/歌词。
- 标题、歌手、专辑、年份、曲号、封面和 LRC 歌词本地覆盖编辑。
- 本地备份、合并恢复和可选密码加密；凭据和音频不进入默认备份。
- iPhone 三标签导航、macOS 侧栏/歌词检查器、迷你播放器和基础快捷指令。

## 工程结构

- `MusicDomain`：歌曲、歌手、专辑、歌单和历史模型。
- `MusicSource`：网易云 EAPI、搜索、播放地址和歌词。
- `LibraryCore`：收藏、歌单和历史仓库协议。
- `PlayerCore`：队列、播放模式、歌词与睡眠定时器。
- `DownloadCore`：下载状态、断点数据和音质降级。
- `ImportCore`：本地音频格式与重复检测。
- `BackupCore`：版本化备份、合并恢复和密码加密。
- `GinkoMusicUI`：共享 SwiftUI 组件。
- `ApplePlatform`：Keychain、AVPlayer 和系统媒体控制。
- `Apps/`：独立的 iPhone 与 macOS 界面外壳。

## 验证共享核心

```sh
swift run CoreTests
swift build -c release
```

本机只有 Command Line Tools 时可以执行以上命令。测试采用纯 Swift 运行器，因为精简工具链未包含 XCTest/Swift Testing 模块。

## 生成 Xcode 工程

完整 App 构建需要安装 Xcode 和 [XcodeGen](https://github.com/yonaskolb/XcodeGen)：

```sh
xcodegen generate
open GinkoMusic.xcodeproj
```

工程包含 `GinkoMusiciOS` 和 `GinkoMusicMac` 两个 scheme。`MUSIC_U` 不应写入源码或配置文件，请在 App 设置中输入，它只会保存到 Keychain。

## 个人签名安装

1. 在 Xcode 中打开 `GinkoMusic.xcodeproj`。
2. 分别选择 `GinkoMusiciOS` 和 `GinkoMusicMac` target，在 Signing & Capabilities 中选择你的 Personal Team。
3. 如果 Bundle Identifier 与现有标识冲突，改成只属于你的反向域名。
4. iPhone 通过数据线或无线调试连接后，选择设备并运行；Mac 直接选择 My Mac 运行。

免费 Personal Team 的 iPhone 签名通常需要定期重新安装；加入 Apple Developer Program 后可使用更长期的开发/分发签名。

## 法律与稳定性

网易云接口是非官方实现，可能随时变化，也可能受到账号权限、地区、版权和服务条款限制。解析代码集中在 `MusicSource`，失效时可以单独替换，不影响本地音乐库和已下载文件。
