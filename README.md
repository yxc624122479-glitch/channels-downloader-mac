# 视频号下载器 · macOS 桌面启动器

这是 [wx_channels_download](https://github.com/ltaoo/wx_channels_download) 的独立 macOS 启动器。它用一个原生窗口显示下载器的运行状态，并提供手动启动、正常停止和打开 macOS「下载」文件夹的按钮。

打开启动器时，应用只检查本地服务。你点「启动下载器」后，它才会运行你选定的程序。下载记录与配置由上游程序保存在原安装目录。

## 界面预览

### 桌面图标

<img src="docs/desktop-icon.jpg" alt="macOS 桌面上的视频号下载器 App 图标" width="145">

### 启动器窗口

<img src="docs/app-window.png" alt="视频号下载器的 macOS 窗口，显示下载器未运行，以及启动下载器和打开下载文件夹两个按钮" width="420">

### 视频号下载入口

图中右下角的「下载」按钮对应当前视频，右上角也有下载入口。

<img src="docs/channels-download-button.jpg" alt="微信视频号播放页，右下角是当前视频的下载按钮，右上角也有下载入口" width="900">

## 构建和使用

1. 准备 macOS 13 或更新版本，以及 Xcode 命令行工具。构建脚本默认编译为当前 Mac 的架构。
2. 下载或克隆本仓库，在仓库目录运行：

   ```sh
   ./scripts/build.sh
   ```

3. 双击 `dist/视频号下载器.app`。也可以把它拖到桌面或「应用程序」文件夹。
4. 从 [上游发行页](https://github.com/ltaoo/wx_channels_download/releases) 获取与 Mac 架构相符的版本并解压。首次打开启动器后，点击「选择程序…」，选中解压目录内的 `wx_video_download` 文件。以后可通过应用菜单更换路径。
5. 需要使用时点击「启动下载器」，结束时点击「停止下载器」。如果服务从这个应用启动，退出应用也会尝试正常停止服务。

启动器根据上游默认的本地端口 2022 和 2023 及实际进程路径判断状态。如果端口已被别的应用占用，窗口会提示。建议使用 v261123 或具有相同默认端口的兼容发行版。修改过上游端口的安装不在当前版本支持范围内。

## 许可证

本仓库的 Swift 代码、构建脚本和图标采用 [MIT 许可证](LICENSE)。上游程序须独立下载，适用其 [MIT + Commons Clause 许可证](https://github.com/ltaoo/wx_channels_download/blob/v261123/LICENSE)。上游工具运行时可能使用系统代理，请遵守平台规则。
