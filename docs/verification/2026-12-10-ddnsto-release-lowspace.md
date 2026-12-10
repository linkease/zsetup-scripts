# OpenWrt 约 2 MiB 闪存安装候选（0.4.5）

用户授权修复低空间一键安装并在 root@192.168.3.174 真机验收，此设备后续固定承担该回归。
不授权正式发布或修改 zsetup 核心。基线 f7b4ede；本轮修改未提交。

## 设备和复现

WR3000K，aarch64 / mediatek/filogic，release 202604231132，约 484 MiB RAM。
根 Overlay 2864 KiB，可用初始 2112 KiB；/tmp tmpfs 可用 241672 KiB。
实际包管理器为 apk-tools 3.0.5；同时存在 opkg 空数据库兼容命令，不按命令存在优先选 opkg。
初始无 ddnsto 包和进程。已有 LuCI，但未安装 block-mount。
凭据只用于本次连接，不存入文档或仓库。登录主机指纹按 SSH known_hosts 保存。

通过固定测试入口复现：E_SPACE，需要 24843060 字节，剩余 2154496 字节。
下载、引导工具本来已在 /tmp；阻塞是 lite 4.2.8 实为 Micro/Rust，加上旧统一预算。

## 候选方案

- 保留正常空间的 standard/lite 4.2.8。
- 已审核 CDN lite/lite-apk 4.2.2 为真正 Zig 包，支持四架构 ipk/apk；不重新打包或绕过包管理器。
- ARM64 IPK 795542 字节，APK 794329 字节；二者客户端摘要一致，设备 `-v` 返回 4.2.2，help 明确 Zig tunnel。
- 只有普通包预算不足、证实 /tmp 为 tmpfs、未强制 standard、没有更高版本被降级时才选择 Zig。
- root 闪存预算 = 包内文件按 4 KiB 取整及目录余量 + 当前包数据库重写/新记录预算 + 64 KiB 余量。
  apk 统计 installed、scripts.tar.gz、triggers、world；opkg 统计 status。未知/不安全数据库拒绝。
- 临时预算保留下载、解压、临时副本、元数据及原有内存余量。无 tmpfs 或内存不足仍明确失败。
- 低空间安装不追加 LuCI 包；客户端启动后明确报告管理页面因空间受限未安装，不误报客户端失败。
- 重复执行对实际安装二进制做精确 SHA 校验，已审核 Zig 使用其推荐版本，避免反复尝试换回大包。
- 产品版本、SHA、大小仍只由 platform-releases.json 维护。包审核数据见 2026-12-10-openwrt-zig-products.json。

## 验证

新增 2 MiB+tmpfs 用例先失败（原预算 24843060），修复后通过；同时验证无 tmpfs、内存不足、数据库过大、已装较高版本不降级。
- 普通权限顶层回归 328 项：290 通过、38 跳过；root 顶层回归 328 项：298 通过、30 跳过。新增锁内版本比较另跑 10 项通过。
- 内部回归 559 项：556 通过、3 跳过。Shell 兼容 4 项通过，包括 Bash 4.2。
- 使用发布的 zsetup 0.6.4，在 sudo 私有命名空间补跑 DDNSTO 服务/包管理器集成回归全部通过：opkg/apk 映射、tmpfs 暂存、缓存、失败清理及服务恢复。
- 标准 check.sh 的此前检查通过，在 privilege_bridge 遇到宿主无权限写 uid_map；用 sudo 隔离命名空间补跑该项通过，不记作整条标准检查全通过。

## 真机结果

- r1 从无 DDNSTO 包状态通过公开候选完成安装：APK ddnsto 4.2.2~aa64-r1，二进制 help 确认为 Zig，procd running=true。
- 下载和 APK 缓存在 /tmp tmpfs，安装前闪存可用约 2100 KiB，安装后 944 KiB。
- r2 重复运行成功，无重新安装软件包，剩余空间保持 944 KiB，配置 SHA-256 保持一致。现有 OpenWrt 启动逻辑会重启服务，不能据此承诺 PID 不变。
- r3 通过固定测试入口完成停止后恢复：命令退出 0，procd running=true，剩余 952 KiB，配置摘要不变。诊断记录 `/tmp/ddnsto-result.pneNnO/events.log`，exit_code=0。稍后再次检查服务仍运行，UBIFS 可用空间回升到 1088 KiB；因此记录实测范围，不将瞬时 df 值作为固定占用。
- Zig 存在父/子进程，按 procd 一个实例及父子关系核实，不是启动两个独立服务。
- 低空间不追加 LuCI 管理页；仅确认客户端本地启动，不检查云端在线。

## 测试发布

最终候选：20261210-0.4.5-lowspace-r3。
固定测试入口：https://web.toany.net/ddnsto-test/install.sh
公开入口 SHA-256：07fb0bb067a7b1613b8c17524d263fe13b68c82e54a778124056af2d36e67936。
生产入口未修改，当前改动未提交或推送。

## 边界

本次真机为 ARM64 / APK 3；其他架构及 IPK 做包内容、摘要审核和模拟测试，未声称全部真机通过。
使用 CDN 已有 Zig lite 4.2.2；4.2.8 lite 为 Micro，4.2.9 Zig OpenWrt 包未提供，不虚构新版本。
更大包数据库、非 tmpfs、RAM 不足或已装更高版本禁止自动降级时仍可能失败；约 2 MiB 不是所有机器的无条件最低值。
没有执行设备重启，也未卸载其他软件或清理用户数据。
