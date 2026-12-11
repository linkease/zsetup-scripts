# 0.4.8 OpenWrt 低空间卸载重装升级

状态：开发候选，尚未正式发布。用户授权加入一键脚本并在固定设备验证。

仅在普通升级空间不足、ARM64 / APK 3 / UBIFS / 私有 tmpfs staging、
已知 Zig 4.2.2 二进制升级至 4.2.9 时启用。其他平台保持正常升级策略。
旧 APK SHA 及新产品包证据见 zig429 发布记录和 platform-releases.json。

停止服务前下载并校验新旧包，备份原配置、APK world；已安装的 LuCI 和中文包
仅支持已审核版本，并预先下载同版本恢复包。卸载模拟结果必须恰好包含选定包，
不递归移除依赖。内存预算增加 8 MiB，下载预算增加 1 MiB；闪存准备阶段保留数据库预算和64 KiB余量。
复用原有安装锁、原生命令等待和退出清理事务。安装失败或可处理的 TERM 会恢复旧包、
配置、world 和服务状态；恢复失败保留备份和锁并报告原因。

RAM 备份不能在断电、重启或 SIGKILL 后保证恢复；不宣称断电安全升级。

验证：模块 5 项测试通过（成功、卸载/安装/健康检查失败、TERM、恢复失败、额外依赖等子场景）。
预算19项、版本配置10项通过。真机及完整回归结果待补。

## 本轮验证结果

- HTTPS 候选：`https://web.toany.net/ddnsto-candidates/20261211-0.4.8-reinstall-r1/ddnsto/install.sh`。
- 固定设备先恢复 Zig 4.2.2，LuCI 4.2.8-r2 和中文包保留，剩余闪存1080 KiB。
- 候选完整命令返回安装成功、启动成功、LuCI 页面文件就绪；诊断目录 `/tmp/ddnsto-result.ciodDO`。
- 后续 SSH 两次超时，尚未独立读回 reinstall 事件、新版二进制版本及配置摘要；此缺口未作为通过处理。
- 因此固定 `/ddnsto-test/install.sh` 尚未提升到0.4.8，正式入口未修改。
- 顶层回归331项：300通过、31跳过；内部532项：528通过、4跳过。
- 单独预算20项、卸载恢复5项、版本配置10项、Bash4.2兼容4项通过。
- root 隔离原生 service/package 回归通过；标准检查因非root uid_map EPERM中断，同一 privilege bridge root隔离补测通过。
- 构建一致性与 git diff --check 通过；未提交、未推送。

提交前复核：新低空间测试独立命名为 `ddnsto_openwrt_lowspace_upgrade_test.py`，
保留原有 `ddnsto_openwrt_reinstall_test.py` 的全部历史配置重装用例。
新增5项及原有root模式8项均通过。以上331项汇总为分离前执行记录。
