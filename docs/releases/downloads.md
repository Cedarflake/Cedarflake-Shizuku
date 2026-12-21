# Shizuku 下载附件说明

安装播放器只需在[发行说明](https://github.com/Cedarflake/Cedarflake-Shizuku/releases)中选择适合自己电脑的一个安装包。Windows 用户日常使用推荐 MSI，免安装可选 ZIP。

## 其他附件有什么用？

| 文件 | 用途 |
| --- | --- |
| `SHA256SUMS.txt` | 列出本次发布各个附件的 SHA-256 校验值，方便核对下载的文件。 |
| `shizuku-update-windows-x64.json` | 供 Windows 安装版和便携版检查更新，记录版本、源码提交、构建批次和文件校验值。 |
| `CedarflakeShizuku-*-full.nupkg` | 便携版的完整更新包。点击下载更新后，播放器会自动获取。 |
| `shizuku-msix-test-windows-x64.json` | 记录未签名 MSIX 测试包的来源、包标识和校验值。 |
| `libmpv-*-source.zip` | 与本次发布配套的 libmpv 源码和构建脚本。 |
| `Source code` | GitHub 按版本标签生成的 Shizuku 项目源码。 |

## Windows 安装提示

如果启动时提示缺少运行库，请安装 [Visual C++ x64 运行库](https://learn.microsoft.com/zh-cn/cpp/windows/latest-supported-vc-redist)。

未签名 MSIX 仅供 Windows 11 x64 测试。请按对应版本发行说明中的命令安装。该测试包与签名版使用不同的包标识，详见[微软的未签名包说明](https://learn.microsoft.com/zh-cn/windows/msix/package/unsigned-package)。

组件许可与致谢见「设置 → 关于 → 开源许可」。
