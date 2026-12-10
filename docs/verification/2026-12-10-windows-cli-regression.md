# Windows CLI 0.4.3 真机补充回归

## 设备和授权

用户确认原 Windows 测试机 IP 和 SSH 指纹变化，新地址为 192.168.9.214，
授权重新回归；沿用此前测试账号与必要的短暂启停授权。
新 ED25519 指纹：`SHA256:4PnrrUFJQaX4iAAKyCo+RkDuGesqJ3qiJk+tYiSY4Ow`。
使用本次独立 known_hosts 文件并开启 StrictHostKeyChecking，没有绕过验证或删除旧主机记录。

设备 RETRO，用户 admin；Windows 10.0.26300.0、PowerShell 5.1.26100.9818，
执行策略 Restricted。测试前 CLI 4.2.8，计划任务 DDNSTO=Running，
单进程 PID 3692，路径 `C:\ProgramData\DDNSTO\ddnsto_cli.x86_64.exe`。
这是已有安装的验收，不是新装、跨版本升级、系统重启或 Windows GUI 验收。

## 测试入口和保全

安装器源码基线：0d1badb；实际公网入口为
`https://web.toany.net/ddnsto-candidates/20261209-0.4.3-asus-r2/ddnsto/install.ps1`。
先下载并核对入口 SHA-256，再在 PowerShell 5.1 中以 ScriptBlock 执行；
未设置 ExecutionPolicy Bypass，未改变机器执行策略。
入口摘要：`1f386578141659f2b98706a80d2a37c124d62ac7a2981ac11c48fbeea6ed1e89`。
公网执行器为 0.4.3，Windows 推荐客户端仍为 4.2.8。

原配置、设备身份、安装标记和任务 XML 备份在设备
`C:\Users\admin\ddnsto-validation-20261210`，不提交任何备份内容或凭据。
对 ddnsto.yaml、.ddnsto_boot.cfg、.installer-windows-v1 保存 SHA-256 并复查。

## 已完成结果

- 公网 doctor：退出 0，阻塞 0；日志记录 installer=0.4.3，未改变原运行进程。
- 第一次公网 ensure：退出 0，稳定运行；PID 3692 未变，三个配置/身份摘要均一致。
- 真实 status → stop → status → start → status：停止后进程数 0，
  启动后单进程 PID 5372，任务 Running。生命周期调用使用本次源码生成的
  Windows 安装器内存执行，未替换系统 API；没有将它描述为每个动作都经过公网引导。
- Windows 原生诊断日志 ACL、目录碰撞保护、文件读写测试通过。
  首次测试误用 ReadAllText 在写入句柄打开时读取日志，在 Windows 引发共享冲突。
  修正测试读取句柄的 FileShare.ReadWrite，使其与既有写句柄兼容；
  安装器仍使用 FileShare.Read，未放宽日志权限或允许第二个写入者。

- 第二次公网 ensure：退出 0，PID 5372 未变，没有重复启动客户端。
- 最终状态：CLI 4.2.8，单进程，计划任务 Running；三个配置/身份摘要及
  计划任务 XML 均与测试前一致，执行策略仍为 Restricted。
- 最终诊断目录：`C:\Users\admin\AppData\Local\DDNSTO-install-e737a8c75c6d4cd9944458a7c3a8ea1d`，
  events.jsonl 最后事件为 succeeded，code=0。不验证云端在线。

## 边界

SSH 的 EncodedCommand 输出可能附带 CLIXML 信息流；验收同时以进程、任务、
配置摘要和 JSONL 最终 succeeded 事件核实，不仅依据终端字符串。
此前 192.168.9.199 的指纹阻塞不再代表当前设备无法验收；本轮补齐真实 Windows
5.1 和日志 ACL 证据，不能据此抹去其他平台的历史失败或未验收场景。
