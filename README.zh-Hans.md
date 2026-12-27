![Cedarflake Shizuku](docs/images/shizuku.png)

<p align="center"><a href="./README.md">English</a> | 简体中文 | <a href="./README.ja.md">日本語</a></p>

Shizuku 是一款适用于 Windows、Linux 和 macOS 的本地音乐播放器。进度条上的波浪会跟着音乐变化。旋律舒缓时，波浪慢慢拉长。鼓点一响，波形随之收紧，向前推进得更快。

![鼓点响起时，Shizuku 播放条上的波浪随节奏变化](docs/images/shizuku-wave.gif)

*Ophidian《The Stars》片段。动图固定了进度点，方便看清波浪如何跟着鼓点变化。*

![Shizuku 的首页、同步歌词、专辑、收藏与播放队列、歌单和播放与音效设置](docs/images/shizuku-showcase.zh-Hans.webp)

## 下载

**[前往 GitHub Releases 下载 Shizuku](https://github.com/Cedarflake/Cedarflake-Shizuku/releases)**

在发布页的「Assets」里选择适合自己电脑的安装包。

| 系统 | 安装包 | 安装与启动 |
| --- | --- | --- |
| Windows x64 | MSI 或便携版 ZIP | 提供 MSI 时可直接运行安装包。使用 ZIP 时，完整解压到新目录，打开 `Cedarflake Shizuku.exe`，旧版入口为 `cedarflake_shizuku.exe`。 |
| Windows 11 x64 | 未签名 MSIX（测试） | 请按发行说明中的步骤，以管理员身份使用 PowerShell 安装。 |
| Ubuntu x64 | DEB 软件包 | 用软件安装器打开，安装后从应用列表启动 Shizuku。 |
| Mac（Apple 芯片） | DMG 磁盘映像 | 打开磁盘映像，把 Shizuku 拖进「应用程序」。 |

各版本的系统要求、安装提示和已知问题见发布页的发行说明。

## 开始听歌

点击左侧的「导入文件夹」，选择存放音乐的目录。歌曲会留在原来的位置。在「音乐库」里可以按歌曲、专辑、艺人、流派或文件夹浏览，也可以直接搜索。Shizuku 支持 MP3、FLAC、WAV、AAC、M4A、Opus 和 Ogg。

在「专辑」里，拖动唱片封套就能翻看相邻的专辑，不会打乱播放队列。点击封面可以查看曲目。

Shizuku 默认跟随系统语言。打开「设置 → 外观与歌词 → 界面语言」，可以切换到简体中文、English 或日本語，也可以选回「跟随系统」。歌曲信息和歌词保留原文。

### 看歌词，跟上节拍

点击底部播放条里的歌名，打开「正在播放」。页面会随着专辑封面变换颜色。想再听一句，点那行同步歌词就能从那里播放。在「歌词样式」里可以调整字号和行距。如果歌词出现得太早或太晚，用「歌词偏移」调整时间。切到「迷你播放器」，边做别的事也能看见波浪。

戴蓝牙耳机时，如果波浪比鼓点先动，打开「设置 → 输出与同步 → 波浪同步」，选择「跟拍校准」，听到鼓点就按一下空格键。微调延迟后点「保存」，下次用这副耳机时会沿用这次的校准结果。

### 接着上次听

重新打开 Shizuku，队列和进度会恢复，点播放就能继续。可以在歌曲菜单里选择「下一首播放」，也可以拖动歌曲调整顺序。想把整个队列存成歌单，点击「播放队列」顶部的「添加到歌单」，再选「新建歌单」。

在「收藏」里可以找到喜欢的歌曲和专辑。歌单支持以 M3U、M3U8 格式导入和导出。

### 调整听感

Shizuku 默认无缝播放。在「设置 → 播放与音效」里可以开启「交叉淡化」，也可以打开「均衡器」调节十个频段。点击播放条上的倍速按钮，可在 0.5 到 2 倍速之间选择，默认保持原调。

在「设置 → 输出与同步 → 输出设备」里可以切换耳机和扬声器。

[如果让进度条跟着音乐动起来呢？](docs/blog/shizuku-wave/README.md)

<sub>截图使用示例曲库和模拟播放状态。月夜封面为本次展示制作，其余画作来自[大都会艺术博物馆开放馆藏](https://www.metmuseum.org/policies/frequently-asked-questions-image-and-data-resources)。下载包不含示例音乐。第三方软件致谢见「设置」中的「开源许可」。</sub>

## 许可与安全

版权所有 © 2026 Cedarflake Shizuku 贡献者。

Shizuku 的原创代码和文档采用 [Apache 许可证 2.0](LICENSE)。

Shizuku 的标志、应用图标和字标归各自的权利人所有。介绍或评测 Shizuku、编写教程时，可按[展示条款](EULA.md#third-party-display)（英文）使用这些标识、[清单中的截图和波浪演示](docs/images/README.md)以及自己的截图或录屏。批评性评论同样适用。为其他产品投放广告需另行授权。

第三方组件沿用各自的许可。安装包内含用于节拍分析的 BASS，将 BASS 用于商业产品需另行取得 [BASS 许可](https://www.un4seen.com/bass.html)。

使用条款见[最终用户许可协议](EULA.md)（英文）。如发现安全漏洞，请按照[安全政策](SECURITY.md)（英文）私下报告。
