# Linux 旧安装命令与数据目录收敛（0.3.10）

状态：测试已发布；源码随本记录提交归档，未真机验收，正式入口不变。

## 范围与授权

- 用户授权“按建议修改”：旧 Linux 官方脚本接管后不再保留独立旧命令，服务数据固定，失败恢复。
- 基线 main / fe98261；保留工作树已有 0.3.9 迁移及部署记录。
- 安装器 0.3.9 → 0.3.10；Linux standard 客户端仍是 4.2.8，其他产品配置不变。
- 不修改共享 zsetup 核心、客户端源码或其他平台行为；不自动更新测试/正式入口。

## 文件契约

- 系统命令 `/usr/local/bin/ddnsto` 指向受管 `current/bin/ddnsto`，不再留有独立旧程序。
- systemd 保留一个原服务，受管启动包装器使用 current 二进制及固定派生 YAML。
- JSON 配置仍是权威数据；派生 YAML 提供 Token、routeridx、supplierCode 和固定 bootConfigPath。
- 旧二进制目录和旧 `/tmp` 回退设备身份记录仅在首次迁移审核；冲突不静默覆盖。
- 旧二进制的恢复副本仅存在于私有事务；成功结束事务后删除，失败先停服务再恢复。
- 版本目录复用共享事务的 current/previous 保留规则，不新增永久旧程序备份机制。
- 后续升级保持同一命令及身份目录；卸载移除已确认归属的系统命令链接，保留配置。
- 卸载成功后，临时的版本树恢复副本随事务清理，不留下 `.uninstalled.*` 二进制备份阻塞重装。

## 产品证据

复用审核后的 standard 4.2.8 归档，SHA-256：
`3bf7ada14448b5aa04afa171e497f85d0b8bb4adcf2209991e52ef5826d4e975`。
本地缓存 `/tmp/ddnsto-zig-audit.KePoWi/standard.tar.gz`；本轮未重新联网核验 CDN。
在禁网、只读容器运行其 x86_64 二进制 `example-config`，确认 userToken、routerIdx、
supplierCode、bootConfigPath、logPath 字段；仅查询配置示例，不计为完整安装验收。

## 验证

| 检查 | 结果 |
|---|---|
| `ddnsto_linux_layout_test.py` | 16 通过：命令替换、身份冲突、停服务前最后一次身份写入、失败恢复、配置更新、卸载、current/previous 清理 |
| `ddnsto_linux_legacy_test.py` | 16 通过：旧配置、旧服务来源、真实事务成功/下载失败/启动失败；服务管理器隔离模拟 |
| 全部 `ddnsto*test.py`，真实 zsetup 0.6.4 | 284 项：253 通过、31 跳过；可选平台/容器环境未提供的测试不算通过 |
| 实际 Bash 4.2 POSIX，禁网只读容器 | 4 通过 |
| Linux service / lifecycle / agent guide 专项 | 9 / 30 / 3 通过 |
| 产品生成、apps 生成及两组 `--check` | 通过 |
| `git diff --check` | 通过 |
| `scripts/check.sh --native-bin ...` | 前 81 项中 80 通过、1 跳过；随后被历史 `scripts/remove-managed.sh` 漂移阻断 |

历史标准检查阻断已在前次 `fe98261` 的独立 `git archive` 快照复现，详见同日
[0.3.9 记录](2026-12-02-ddnsto-release-linux-legacy.md)。未修改无关共享卸载生成物。
开发中首次全量运行遇到并行编辑导致的候选字节过期；最终停止编辑、重新生成后重跑，结果为上述 253 通过、31 跳过。

0.3.10 完整安装器 SHA-256：

- POSIX：`c6347d9126611997c18802e173936f0397c5a3b39b1bd796508ceb0d8aecce51`
- PowerShell：`583feb5dbeb542b43b7e211ebac7fada8397308eb4e2865d3eace065da390d2a`（行为不变）
- 已部署 0.3.9 POSIX 文件仍为 `487e27eb88660076e3eeb86041494f0e17a83f9e16f5c40da74801fc457cca6b`，未重写不可变路径。

## 发布与限制

- 开发阶段测试入口保持 0.3.9；后续用户授权切换至 0.3.10，见下方部署记录。
- 本地隔离测试不能替代用户 Ubuntu 22.04 旧安装现场验收。
- 历史自定义服务/未知进程不按名称强杀；设备身份冲突不自动选取覆盖。
- 本次收敛入口是旧官方平铺安装接管，后续管理依据本候选生成的精确启动包装器识别。
  不宣称自动扫描/删除所有历史自定义路径，也未验收先前 0.3.9 已完成迁移的机器二次收敛。

## 2026-12-02 测试部署

- 用户授权“更新测试服务”，不含正式发布、提交或测试设备安装操作。
- 候选 ID：`20261202-0.3.10-linux-layout-r1`。
- 本地目录：`/tmp/ddnsto-test-20261202-0.3.10-linux-layout-r1`；使用既有打包器生成，生成一致性检查通过。
- 测试目标：`root@tx-nj-02.kooldns.com:2233`；只更新安装脚本分发，不重启业务服务或修改 nginx。
- 上传至独立临时目录，32 个文件 SHA-256 全部通过后原子重命名至
  `/home/ddnsto/installer-candidates/20261202-0.3.10-linux-layout-r1`；没有覆盖旧候选。
- 切换前固定入口及公网摘要均为 `d62f424812f97c87e965937412b6706396383d7ab1d02af6c48f609914cb65cf`。
- 备份：`/home/ddnsto/installer-test/install.sh.before-20261202-linux-layout`。
- 使用 `promote-ddnsto-test.py` 核对全部候选 HTTPS 字节、no-store 和旧入口摘要后原子激活。
- 激活后独立 HTTPS 读回：固定入口 HTTP 200、UTF-8 text/plain、no-store、nosniff；入口摘要
  `c74884f74a1a838c5ad23c4df06715a5a31985f5653401871ece18922d25c5c5`，与本地候选一致。
- 完整 0.3.10 POSIX 安装器 HTTPS 摘要与上方 `c6347d...ce51` 一致。
- 固定测试地址：`https://web.toany.net/ddnsto-test/install.sh`。
- 不传 `--env test`：测试安装器仍连接正式业务环境，避免迁移时改变原业务环境。
- 此轮验证分发完整性，未在用户机器运行安装，不能标为真机验收通过。
- 回滚可用前一候选 `20261202-0.3.9-linux-legacy-r1` 和当前入口摘要通过同一激活工具完成；
  回滚入口不会自动降级已安装客户端。
