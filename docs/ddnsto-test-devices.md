# DDNSTO 固定回归设备

## OpenWrt 低闪存：WR3000K

- SSH：`root@192.168.3.174:22`，2026-12-10 由用户指定为长期低空间回归设备。
- 已核对 SSH ED25519 指纹：`SHA256:QTGzLsaNOeggDBopnZLaX4KvnxJX527GumIvJKQZ8i4`。
- 密码不写入仓库，使用会话提供的凭据或维护者本地凭据管理。
- ARM64 / mediatek/filogic，型号/固件标识 WR3000K，release 202604231132。
- 初始 Overlay 总量 2864 KiB，可用约 2 MiB；RAM 484 MiB，`/tmp` tmpfs 约 242 MiB。
- 实际包管理器 APK 3.0.5；另有 opkg 命令但无安装记录，不可仅按 command -v 选择。
- 目标：低空间新装、内存暂存、Zig lite APK、重复安装、停止后恢复；本地服务稳定启动为成功条件。
- 首次验收记录：[0.4.5 低空间候选](verification/2026-12-10-ddnsto-release-lowspace.md)。

测试前读取版本、服务状态和 `df -k / /tmp`，保存配置摘要、包记录、procd 实例 PID。
优先通过公开测试入口运行用户命令；保留原账号和配置，不为回归默认清空 Overlay、卸载或重启设备。
新装/升级/重复执行必须按实际初始状态记录；已安装成功后不能继续称为空白设备。
空间、文件系统或 SSH 身份变化时重新核实，不复用历史观测冒充当前结果。
其他架构、opkg、设备重启仍需各自验收，不能由此台 APK ARM64 设备推断。

```sh
curl -fsSL https://web.toany.net/ddnsto-test/install.sh | sh -s -- --token '用户令牌'
```

执行后检查 `apk list --installed ddnsto`、`/usr/sbin/ddnstod -v`、
`ubus call service list '{"name":"ddnsto"}'`、配置摘要和磁盘空间。
Zig 客户端可能具有父/子进程；以 procd 实例和进程父子关系确认运行，不把父子进程误判成两次安装。

2026-12-11 已验证保留 Zig 4.2.2 补齐新版 LuCI 4.2.8-r2，未安装 block-mount。
详见 [LuCI 低空间验收](verification/2026-12-11-ddnsto-release-lowspace-luci.md)。

2026-12-11 用户授权卸载重装后，该设备实际客户端已是 Zig 4.2.9，LuCI 4.2.8-r2，
配置保留；sync 后剩余约 952 KiB。见 [4.2.9 升级记录](verification/2026-12-11-ddnsto-release-zig429.md)。
