# 安装器 0.4.15：衔接 MyGO GUI 安装

状态：0.4.15安装器，按用户授权在main提交；尚未推送GitHub或发布公网。用户已删除168旧Windows GUI、独立Windows CLI和macOS CLI，随后明确选择“自动下载并校验对应架构安装包，打开安装程序，继续引导启动和登录”。此前只提示官网并退出2的候选已被本实现替代。

## 最终行为

1. Windows PowerShell识别x64/ARM64（包括WOW进程）；Mac识别Intel/Apple Silicon及Rosetta。读取正式GUI `latest.json`，严格匹配平台、架构、稳定版本及文件名，不使用旧CLI包或把核心版本当GUI版本。
2. 从现有HTTPS发布目录下载该版本SHA256SUMS和EXE/DMG。下载限制重定向次数、HTTPS协议、文件大小和超时；当前使用fw.koolcenter.com正式源。摘要必须唯一匹配，任何失败均不运行文件。
3. Windows使用Get-AuthenticodeSignature检查Valid、时间戳及已审核发布者证书指纹CEAAFD77B7F5AC9A1091A860975A1F07140ABBD4；证书轮换需要审核后更新安装器。Mac验证DMG、应用、内置核心的Developer ID团队D2MQN93RPN及严格签名，并用Gatekeeper验证DMG和应用公证状态；不依赖签名服务或开发者工具下载。
4. 有图形会话时打开EXE安装向导或DMG并输出GUI_INSTALLER_OPENED，继续引导完成安装、启动DDNSTO、登录/扫码。无可用图形会话时输出GUI_DOWNLOADED和已校验本地路径，供用户在目标电脑登录后继续。退出0表示交接完成，不等于已安装/登录。
5. CLI Token不发送、不打印；不停止、卸载或迁移旧服务及配置。CLI测试环境、核心版本或服务管理动作不能被静默套到GUI稳定版，明确拒绝并提示正确通道。--plan/-Plan不下载。

Windows使用现有Windows PowerShell 5.1环境，下载目录创建时即设置当前用户、SYSTEM、Administrators的受保护DACL。Mac使用私有mktemp目录及系统工具；临时只读挂载在验证后退出。校验失败清理本次目录；打开安装程序后保留已验证包，防止安装器尚在读取时文件被删除，用户完成后可删除该次目录。Windows POSIX shell仍提示使用PowerShell入口；不在Linux shell模拟Windows安装。

## 维护边界

- 当前app.json/原生目录/兼容索引不再推荐桌面CLI；Windows兼容索引为空，不能保留旧推荐。标准install.ps1是GUI安装引导，不再依赖zsetup CLI。
- 60份历史不可变脚本（含0.4.14）保持字节不变；旧脚本里的已删除产品地址不保证可用。当前脚本无旧桌面CLI归档引用。
- Linux/OpenWrt/NAS/华硕产品pin和其他应用记录保持。历史桌面CLI维护模板、摘要仅供追溯，不进入0.4.15执行路径。
- 指南1.2.5明确两个交接状态和后续安装/登录步骤，不把脚本退出0当作已安装；没有GUI自动登录或静默修改账号。

## 验证与限制

- 新GUI续接测试先失败，再实现：macOS两个架构、标准及版本入口下载/校验/打开顺序；下载失败、错误或重复摘要、签名、发布者、公证、打开失败均不能宣称成功；无图形会话保留交接步骤；计划模式不下载；测试环境和CLI版本拒绝静默转成稳定版。最终8项本地测试通过。
- 原生Windows PowerShell运行23个隔离场景，覆盖两个架构、WOW检测、真实目录ACL、SHA256、坏路径、重复摘要、错误签名/发布者/时间戳、启动失败、无桌面及计划/环境参数。下载、签名和启动在此测试中使用fixture，未执行真实安装包。
- 实际Windows x64稳定0.2.2完整HTTPS下载、SHA256和Authenticode/时间戳验签通过；测试强制无桌面并拦截Start-Process，未执行安装包，临时文件已清理。
- 实际Mac ARM64稳定0.2.2完整HTTPS下载、SHA256、DMG/内部应用/核心Developer ID和Gatekeeper校验通过；open被测试包装拦截，未打开或安装GUI，临时目录及挂载已清理。首次实机检查暴露Mac旧shell将中文标点接入变量名的问题，已用${变量}明确边界，修复后复验通过。
- 以上实际下载针对已发布的0.2.2，不说明Windows新包签名服务已恢复，也不意味着生成了新GUI版本。Windows ARM64/Mac Intel下载选择有fixture覆盖，本轮未做其硬件实测；安装向导、GUI首次登录仍由用户操作验收。
- 最终DDNSTO回归350项：293通过、57因环境条件跳过。生成、公开目录、完整apps协调器prepare检查通过。原标准检查中权限桥接的容器用户命名空间限制仍存在，不宣称全量服务隔离测试通过。

正式发布由运维从最终GitHub提交重新prepare。本轮没有更新公网入口、GUI版本/feed或168产物，旧0.4.14交接包不能代表本候选。


## 后续真实安装与GUI交付复核

随后已在Windows214和Mac197执行标准0.4.15入口，实际下载验签并打开稳定0.2.2安装器/DMG，隔离安装后实际显示GUI窗口；旧CLI进程及配置保持，Windows原注册表/快捷方式恢复。此处补充取代上节仅拦截启动阶段的验收边界，不把GUI启动当作登录或连接通过。

签名服务恢复后，GUI仓库另行完成稳定0.2.3（内置核心4.2.10）六平台构建，Windows代码签名与macOS应用/DMG签名、公证通过，指定两机隔离安装通过，已交付168 `gui/0.2.3/`及latest/feed。此为GUI独立交付，不是安装器公网发布；CDN未同步前一键安装仍获取公网当前稳定版。

运维须从本安装器最终GitHub main提交重新prepare并发布。GUI产物、私钥、签名工具和测试机数据均不纳入安装器仓库。主工作区`docs/releases/installation/`保存两机和GUI交付回执。
