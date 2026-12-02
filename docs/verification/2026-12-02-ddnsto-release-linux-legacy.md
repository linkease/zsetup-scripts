# Linux 旧官方脚本安装迁移

状态：测试已发布，源码随后续 0.3.10 修改一同提交归档，未真机验收；正式入口未修改。

## 范围与授权

- 用户授权修复 Ubuntu 22.04 上旧 Linux 官方脚本安装的接管失败；未授权本轮上线或设备操作。
- 安装器 0.3.8 → 0.3.9；客户端推荐仍为 4.2.8，不修改产品包或摘要。
- 旧脚本使用 `/usr/local/bin/ddnsto`、`/etc/ddnsto/ddnsto-config.json` 和 `com.linkease.ddnstoshell.service`。
- 用户提供的旧配置为 root:root、777；客户端历史 `savePreparedConfig` 确实使用 0777。
- 开发阶段未切换任何入口；后续本轮授权的测试切换见文末。其他平台行为不在本次修改范围内。

## 兼容策略

- 同账号、严格 JSON 数据字段、root 文件且祖先安全时允许旧配置迁移；不把配置当可执行文件来源凭据。
- 旧二进制必须是受保护的标准路径；读取版本并防降级。服务须验证 systemd 实际属性、无自定义 hook/drop-in。
- systemd 明确 not-found 且没有运行中的旧进程时支持残留配置重装；查询空输出不是 not-found。
- 非归属 systemd 的独立进程明确报 E_LEGACY_PROCESS，不按名称强杀。
- 校验下载完成后再停服务；保留配置字节与设备身份，仅收紧配置权限。
- 启动失败恢复旧 unit、配置、boot 文件和原服务启用/运行状态；失败恢复不完整保留事务及锁。
- 旧 `/usr/local/bin/ddnsto` 保留作为旧安装文件，不自动删除；新服务运行受管理版本目录中的二进制。

## 验证

回归使用隔离文件系统和模拟服务管理器，不操作宿主服务。

| 命令 | 结果 |
|---|---|
| `python3 -B tests/ddnsto_linux_legacy_test.py` | 16 通过；包含真实默认分派、配置保留、权限收紧、服务判断、下载失败不停止、启动失败回滚 |
| `DDNSTO_TEST_NATIVE=/tmp/zsetup/rescue/0.6.4/zsetup python3 -B -m unittest discover -s tests -p 'ddnsto*test.py'` | 268 项：237 通过、31 跳过（可选环境未提供） |
| `python3 -B tests/ddnsto_release_config_test.py` | 10 通过 |
| `python3 -B tests/apps/ddnsto/internal/linux_service_test.py` | 9 通过 |
| `python3 -B tests/apps/ddnsto/internal/linux_lifecycle_test.py` | 30 通过 |
| `python3 -B tests/apps/ddnsto/internal/agent_guide_test.py` | 3 通过 |
| `DDNSTO_TEST_LEGACY_SHELL='sudo -n docker run --rm -i --network none --read-only bash:4.2 bash --posix' python3 -B tests/ddnsto_shell_compat_test.py` | 实际 Bash 4.2，4 项通过，无跳过 |
| `scripts/build-ddnsto-products.py --check`、`scripts/build.py --check`、`git diff --check` | 通过 |
| `sh scripts/check.sh --native-bin /tmp/zsetup/rescue/0.6.4/zsetup` | 前 81 项中 80 通过、1 跳过；随后因历史 `scripts/remove-managed.sh` 生成漂移停止 |
| `python3 -B tests/apps/ddnsto/internal/service_management_test.py` | 8 通过、7 失败：历史测试计算仓库根路径错误，找不到 `lib/install-launcher.sh` |

两组失败均在 `git archive HEAD` 的修改前独立快照复现；快照先运行 `scripts/build.py` 补齐被忽略的校验清单后，仍复现 `remove-managed.sh` 漂移。没有将历史失败写为全量通过，也未顺带修改无关维护脚本或旧测试路径。

真实 Ubuntu 22.04 的安装来源与进程情况仍待修复候选部署后复核；用户的空输出无法证明旧进程不存在。

## 下一阶段

测试候选已按文末新增授权部署，下一步请用户执行固定测试入口验收。正式入口尚未变化，不能让用户重跑正式入口验证候选。
真实环境应核对新服务二进制路径、稳定 MainPID、原 Token/设备身份保留、重复运行幂等；无法确认来源的独立进程仍须补充证据。

## 2026-12-02 测试部署

- 用户本轮明确授权部署并交付测试安装命令，未授权正式发布或提交。
- 本地候选 `/tmp/ddnsto-test-20261202-0.3.9-linux-legacy-r1`；基线 `fe98261` 加本次未提交修改。
- 使用 test-toany 现有 SSH 目标 `root@tx-nj-02.kooldns.com:2233`，上传到独立临时目录、校验全部 30 个文件后原子重命名。
- 不可变候选：`/home/ddnsto/installer-candidates/20261202-0.3.9-linux-legacy-r1`。
- 激活工具逐文件验证本地清单、HTTPS 字节及 no-store 后，按旧摘要比较切换 `/home/ddnsto/installer-test/install.sh`。
- 切换前摘要 `386b4eaaeb11da92f9de6dcf4bc9de3178b45f32d9ba5eee29538dffa7ba2944`；备份 `/home/ddnsto/installer-test/install.sh.before-20261202-linux-legacy`。
- 新入口摘要 `d62f424812f97c87e965937412b6706396383d7ab1d02af6c48f609914cb65cf`。
- 激活后再次独立 HTTPS 读回：固定入口 HTTP 200、text/plain UTF-8、no-store；入口与完整安装器均与本地候选逐字节一致。
- 完整安装器摘要 `487e27eb88660076e3eeb86041494f0e17a83f9e16f5c40da74801fc457cca6b`。
- 固定入口 `https://web.toany.net/ddnsto-test/install.sh`；未修改 nginx、控制台、正式入口或客户端包。
- 默认不传 `--env test`，仍连接正式业务环境，以保留旧安装的业务环境。
- 这里只验证分发完整性，未在用户设备运行安装；设备验收交给用户。
