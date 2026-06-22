# GinkoMusic

GinkoMusic 是一款面向 iPhone（iOS 17+）和 Mac（macOS 14+）的个人原生音乐播放器。音乐库完全保存在本机，支持网易云搜索/音源/歌词、本地音频导入、手动下载、歌词、播放队列、备份和恢复。

## 当前结构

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

## 法律与稳定性

网易云接口是非官方实现，可能随时变化，也可能受到账号权限、地区、版权和服务条款限制。解析代码集中在 `MusicSource`，失效时可以单独替换，不影响本地音乐库和已下载文件。
