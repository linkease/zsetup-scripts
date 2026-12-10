# 4.2.9 更新后的历史回归缺口修复

基线：7d50978（此前测试提交 53a9a14）。本轮聚焦测试可信度，不修改 DDNSTO 产品版本、安装业务源码或公开入口。

## 修复内容

- 入口及服务管理测试的 launcher 路径从错误的仓库外 `scripts/lib` 修正为仓库内 `lib`。
- 明确独立 Linux 维护入口需先引导已校验 zsetup；进入 installer mode 后才是离线维护。
  保留原有维护、锁、归属及变更前复查断言，并新增独立入口引导测试。
- Linux legacy 迁移夹具加载实际 `install-storage.sh`，恢复路径检查函数；未用恒真函数绕过检查。
- OpenWrt 保留配置重装测试要求真实 root 文件归属。普通用户明确跳过，root 单独执行，不伪造所有者。
- macOS 自举断言更新为现有 `/zsetup/macos/0.6.5/`；复杂应用迁移契约更新为安装器 0.4.4。
- 隔离 Linux 生命周期夹具补载 `managed-cli.sh` 的业务环境函数，容器提供真实 jq/curl。
- `scripts/remove-managed.sh` 从公共模块重新生成：同步事务清理函数拆分，生成差异仅新增函数调用/定义边界。
  没有改变公共模块或发布中的应用安装器。

## 验证命令与环境

本机 native：`/tmp/zsetup/rescue/0.6.4/zsetup`。下列测试指定
`ZSETUP_TEST_NATIVE` 与 `DDNSTO_TEST_NATIVE` 为该已发布工具。

```sh
python3 -B -m unittest discover -s tests -p 'ddnsto*_test.py'
sudo -n env ZSETUP_TEST_NATIVE=/tmp/zsetup/rescue/0.6.4/zsetup \
  DDNSTO_TEST_NATIVE=/tmp/zsetup/rescue/0.6.4/zsetup \
  python3 -B -m unittest discover -s tests -p 'ddnsto*_test.py'
python3 -B -m unittest discover -s tests/apps/ddnsto/internal -p '*_test.py'
python3 -B scripts/build.py --check
python3 -B scripts/build-ddnsto-products.py --check
sh scripts/check.sh --native-bin /tmp/zsetup/rescue/0.6.4/zsetup
```

额外 Linux 隔离测试在一次性 Python 3.12 Debian 容器中执行，复制工作树与 native，安装 jq/curl 后禁网。
运行中升级套件另外把匿名 Docker volume 挂载到 `/opt`，让真实 native 能确认持久存储；不能挂载到被夹具删除的安装目录自身。
创建 `/ddnsto-lifecycle-sandbox` 并设置 `DDNSTO_LIFECYCLE_SANDBOX=1`；仅该容器允许固定 `/etc`、`/opt` 测试路径。
执行 `ddnsto_managed_lifecycle_test.py`、`ddnsto_running_upgrade_linux_test.py`、`ddnsto_auto_linux_integration_test.py`。
服务管理器和客户端均为夹具，native 的存储、事务等操作为真实调用；不宣称真实 systemd 或云端连接验收。

Windows 192.168.9.214 执行默认流程与稳定性原生 PowerShell 测试；只复制到独立临时目录，使用夹具任务/进程，未停止已安装服务。
通过读取测试正文为 scriptblock 执行，不更改机器 ExecutionPolicy。首次文件 dot-source 被 Restricted 拒绝后改用此方式。

## 已完成结果

- 普通用户顶层：324 项，286 通过、38 跳过、0 失败。
- root 顶层：324 项，294 通过、30 跳过、0 失败；其中 OpenWrt 保留配置重装 8 项全部执行。
- 内部扩展：559 项，556 通过、3 跳过、0 失败。
- Windows 默认安装/升级/防降级/账号保护，以及稳定性 12 种场景通过。
- Bash 4.2 POSIX 与本机解析 4 项通过。
- 隔离 Linux 生命周期 18 项通过，包含配置修改回滚、停止/启动状态恢复、回滚失败保留证据、卸载备份。
- 隔离 Linux 同账号启动/较新版本保留/异账号阻止/未知配置阻止 4 项通过。
- 运行中 Linux 升级 3 项通过：旧服务升级、下载失败不停旧服务、新服务启动失败恢复旧版本及运行状态。
- DDNSTO 全入口 HTTPS 服务测试通过：实际 native 下载/解包、受保护路径、缓存、健康检查、回滚、版本及冲突场景（服务/产品为夹具）。
- DDNSTO native 包测试通过：opkg/apk 映射、持久/自定义/tmpfs 暂存及缓存、noexec 拒绝、输入限制、失败清理。
- 生成一致性与 diff 空白检查通过；分平台推荐配置 10 项通过。

后来补跑的隔离夹具还暴露固定推荐版本的问题：同版本测试现在明确固定其虚拟目标 4.2.8；
运行中升级仍模拟 4.2.7 → 4.2.8，但只接受夹具自身构造包的摘要，并补齐真实产品选择模块。
该套件 native 允许配置中的正式 x86_64 摘要或原已审核 0.5.0 摘要，不再只接受已经过时的核心。
全入口 HTTPS 测试则从平台推荐配置读取真实当前版本和摘要，只把产品字节替换为 HTTPS 测试服务器的惰性包。
私有根目录补上宿主 awk alternatives 指向的真实命令，未跳过安装自检。

## 边界

普通用户顶层测试中的 root/OpenWrt 和容器测试不能计为通过，须看独立 root/容器结果。
Zig 真二进制、受限空间挂载未配置；内部 ASUS BusyBox/归档夹具和 Linux 上的 PowerShell 运行时未配置。
Windows 默认/稳定性真平台补测不等于覆盖所有被跳过的 PowerShell 测试。

标准 check.sh 普通用户运行通过生成、契约、安装器、存储、清理、解包、事务和启动器检查后，被本机 `unshare` 的 uid_map 权限限制中断；
同一 `privilege_bridge_test.py` 使用 sudo 在私有 mount/PID namespace 中通过，未修改宿主服务。
其后的标准脚本检查继续独立执行：Linkspace、KSpeeder（14 项）、FastPVE、FastNet bootstrap/native 均通过；DDNSTO 和 LinkEase 在 root 私有 namespace 中的 HTTPS 服务与 opkg/apk 包事务均通过。不能把分段结果写成 check.sh 单次完整退出 0。

本轮无需更新测试服务器安装器：`sources/ddnsto` 和 `apps/ddnsto` 产物字节未修改。
既有 0.4.4 候选与 4.2.9 实机升级证据继续见 `2026-12-10-ddnsto-release-429.md`；本轮不宣称所有真机重新安装。

结论：本次执行的回归无剩余功能断言失败；未满足条件的专用测试仍按上述边界标为跳过。标准脚本是普通用户执行到 namespace 门槛后分段完成，非单次全绿。未修改 zsetup 核心、未发布正式入口；测试修复提交为 `8ca4aaf`，生成脚本与本记录另行提交；未推送。
