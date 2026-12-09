# 0.4.0 分环境自检回归

## 范围

默认 ensure 接入聚合自检，新增无 Token 的 doctor；保留现有安装、升级、回滚事务。
系统根目录、系统依赖及软件源只提供人工处理指引，不自动修改。
账号、版本、空间预算和服务归属仍由实际事务复核，doctor 明确标记 pending。
规则和维护约束见 [设计说明](../ddnsto-self-check.md)。

本轮没有修改 zsetup 核心，没有部署正式入口，也没有操作客户端云端在线状态。

## 实机

以下是直接执行候选安装器的 `--action doctor`，不是公网入口完整安装验收：

| 环境 | 结果 | 边界 |
| --- | --- | --- |
| 本机 Linux | 通过 | 非 systemd 用户进程模式，不安装或启停服务 |
| macOS 192.168.9.197 | 通过 | 用户 GUI 域、plist、工具和路径检查 |
| OpenWrt 192.168.30.244 | 通过 | 包管理器、工具、根目录和路径检查 |
| Synology 192.168.9.121 | 通过 | 普通用户只读检查，无 sudo |
| ASUS 192.168.3.247 | 通过 | 适配无 mktemp、无 command 内建的固件；仅写私有诊断记录 |
| Windows 192.168.9.199 | 未执行 | SSH 主机密钥变化，未绕过验证 |

## 自动回归

- DDNSTO 顶层测试：319 项，285 通过、31 跳过、3 失败。
  三个 Linux legacy 事务测试在未修改的 e7c831e 基线上同样失败：
  夹具缺少 `installer_valid_directory`。不是本次新增失败。
- 新自检测试 8 项通过：聚合、日志字段约束、系统依赖不自动安装、
  阻塞不进入执行器、命令路径转义、华硕无 mktemp/command 兼容。
- OpenWrt root 8 项、LuCI 16 项、生命周期 29 项、运行中升级 11 项通过。
- PowerShell 7.4 Linux 隔离容器：新 doctor/parser/JSONL 测试通过；
  plan、behavior、management、repair、lifecycle、default、diagnostics、
  stability、version 脚本通过。事务夹具隔离宿主检查，新 doctor 测试单独验证检查逻辑。
  environment 和 errors 历史测试未全绿；旧基线同样失败。
  这不能替代 Windows 5.1 真机验收。
- Shell 兼容测试 4 项中 2 通过、2 因本机未提供对应解释器跳过。
- 两个生成器的 `--check`、`git diff --check` 通过。

内部平台全量测试：525 项，504 通过、5 跳过、16 失败。
其中 entry_dispatch 5 项和 service_management 7 项为旧夹具路径失效，
macOS 4 项为旧下载地址/版本提示断言（含继承测试重复）；均已核对基线。
不得将存在历史失败和跳过的套件描述为全绿。

## 发布状态

生成并上传 0.4.0 测试候选 `20261209-0.4.0-doctor-r1`；保留已发布
0.3.13/0.3.14 字节。公网候选入口在本机运行 doctor 返回 0，验证了引导、
工具、索引、校验及执行链路。正式入口未更新。
固定测试入口 `https://web.toany.net/ddnsto-test/install.sh` 已原子切换并回读验证；
入口、索引、0.4.0 安装器公开字节与本地候选一致，响应为 no-store。
入口 SHA-256：`174c7bf44caa8488c29c138f36d234a262db048007d9d631f81dfe617e1e29ba`。
用户的 EasePi 异常根目录样本由规则夹具覆盖，未连接该用户设备做真实修复验收。
