# DDNSTO 一键安装推荐版本更新 SOP

适用：调整原生平台推荐版本、修改安装器、准备候选、测试发布、正式发布及回滚。
本流程只发布安装器，不负责构建客户端包。数据与模板边界见 [配置说明](ddnsto-platform-releases.md)。

固定顺序：范围确认 → 产品审核 → 修改配置 → 生成与检查 → 审核并打包 → 测试验收 → 正式发布 → 归档。
未取得下一阶段授权时，停在当前阶段交付材料；本 SOP 本身不授权提交、推送、设备操作或上线。

设备选择见 [固定回归设备](ddnsto-test-devices.md)；低闪存场景固定使用 192.168.3.174，先核对实际状态。

## 1. 确认范围、建立记录

在仓库根目录检查 `git status --short` 和当前分支，保留已有改动。
从 [发布记录模板](templates/ddnsto-release-record.md) 建立
`docs/verification/YYYY-MM-DD-ddnsto-release-<标识>.md`。
记录目标平台、旧/新客户端版本、包修订号、变更原因、目标环境和授权范围。

完成条件：每个平台的变更明确；有唯一记录；未涉及的平台保持原配置。

## 2. 审核实际产品包

先由客户端发布流程提供产品包；逐项核实真实下载 URL、文件大小、SHA-256、包内版本和架构。
多镜像必须核实实际使用的来源，不能把本地重打包的摘要当作已发布 CDN 摘要。

- Windows CLI：ZIP 与解包后的 EXE 摘要。
- 群晖：客户端版本、SPK 修订号、各 DSM/架构包摘要。
- 华硕：六渠道各自的大小、摘要与包兼容标记；渠道中的实际二进制版本需要核实。
- OpenWrt：standard/lite、opkg/apk、各架构主包及配套 LuCI 包。
- Linux/macOS：归档摘要、包内布局与实际支持架构。

完成条件：所有变更包都有来源证据；缺包、版本不符或兼容性不明时停止，不靠替换版本字符串猜测支持。

## 3. 修改唯一维护源并生成

版本/摘要改 `sources/ddnsto/platform-releases.json`；安装行为改对应
`sources/ddnsto/templates/*.in`。
没有模板的模块直接修改源文件。生成副本不作为人工修改入口。

```sh
python3 -B scripts/build-ddnsto-products.py
python3 -B scripts/build-ddnsto-products.py --check
python3 -B scripts/build.py
python3 -B scripts/build.py --check
git diff --check
git diff --stat
git diff -- sources/ddnsto/platform-releases.json sources/ddnsto/templates
```

同时审查未跟踪文件，`git diff` 不会显示它们。检查生成结果中各平台版本、包路径、摘要、
升级比较和安装后校验一致；保留防降级、账号/身份保护及版本专属兼容门槛。

完成条件：生成与一致性检查通过，变化仅覆盖预定范围。

## 4. 执行本地验证

```sh
python3 -B tests/ddnsto_release_config_test.py
python3 -B -m unittest discover -s tests -p 'ddnsto*test.py'
```

需要真实核心的测试使用已验证的 zsetup 可执行文件设置 `DDNSTO_TEST_NATIVE`；另按修改平台
运行 `tests/apps/ddnsto/` 下相关测试。使用 `sh scripts/check.sh --native-bin /绝对路径/zsetup`
执行标准检查，不需要修改或重编 zsetup 源码。

Shell 入口/生成器变更还必须通过 Bash 4.2 POSIX 模式验证，不能仅用开发机的 `sh -n`。
设置 `DDNSTO_TEST_LEGACY_SHELL` 为已审核的旧 Shell 命令后，执行
`python3 -B tests/ddnsto_shell_compat_test.py`；可使用禁网、只读的隔离容器。
该环境变量仅用于维护者测试，不进入设备安装协议。未提供旧解释器时的跳过不算兼容验证通过。

完成条件：记录命令、通过/失败/跳过数及原因。新失败必须修复；疑似历史失败需与修改前提交对照。
跳过、环境受限或历史失败都不能写为“全量通过”；影响目标平台的验证缺口需在继续发布前明确确认。

华硕渠道使用同名可变 CDN 包，涉及华硕的安装器验收还必须核对真实包：将六渠道
归档下载到仓库外目录（文件名为 `<channel>.tar.gz`，使用普通文件而非符号链接），
以 `DDNSTO_ASUS_ARCHIVE_DIR` 指定该目录，运行 `asus_package_test.py` 的真实包用例。
必须检查各渠道包内版本、大小、摘要和平台标记；armsoft 不跟随现代渠道推断版本。
有已授权设备时，分别记录真实下载/校验/安装/启动及重复安装结果。
`doctor`、模拟下载、复用已有运行实例均不能替代首次真实下载和安装验收。
若设备实际上是未安装或已卸载状态，须记录为新装/残留重装，不能写成运行中升级通过。

## 5. 审核标准应用接口

控制台完整安装资源的唯一交付路径是 `apps/ddnsto/`。步骤 3 的
`scripts/build.py` 生成 `install.sh`、`install.ps1` 和配置；`install.md` 直接维护，
三者随不可变 `versions/` 一起审核、提交。`apps/SHA256SUMS` 由构建器在本地生成、
由 Git 忽略，发布协调器会重新生成并将其纳入发布包；不得提交该文件。运行
`tests/ddnsto_apps_standard_test.py` 和
`tests/apps/ddnsto/internal/agent_guide_test.py` 验证完整性及发布事务。
完整 apps 交付使用 [现有发布协调器](apps-release.md)，不存在推荐打包器或独立站点候选。

先审查差异，再核对两个实际安装器和指南：

```sh
sha256sum apps/ddnsto/versions/0.3.0/install.sh apps/ddnsto/versions/0.3.0/install.ps1
python3 -B scripts/build.py --check
python3 -B tests/apps/ddnsto/internal/agent_guide_test.py
```

完成条件：三个标准入口、不可变脚本、配置和全局摘要一致，记录源提交及未提交差异；
本阶段状态只能写“本地候选”，不能写“已发布”。正式发布前源代码须提交并记录最终提交号；提交另需授权。

## 6. 测试环境发布和真机验收

取得测试发布及设备操作授权后，核实实时短地址、推荐目录、缓存策略和当前文件摘要，
备份本次会改动的入口/清单。历史报告仅用于参考，不能直接沿用旧服务器路径或摘要。
先上传新的不可变脚本并经 HTTPS 读回校验，再原子切换本次授权的可变清单。
仅当入口本身变更时更新入口；保留其他应用、正式环境和历史不可变文件。

DDNSTO 独立测试候选使用 `package-ddnsto-test.py` 准备；部署不可变候选后执行
`scripts/promote-ddnsto-test.py` 校验并激活固定入口 `/ddnsto-test/install.sh`，再经 HTTPS 读回。
具体参数、首次路由与回滚步骤见 [固定测试入口](ddnsto-install-deployment.md#2026-11-30固定测试入口)。
不能仅上传新候选而忘记切换入口；固定入口仍绑定单一候选内部资源，不随未发布 Git 提交变化。

用用户实际复制的命令验收，而不只运行本地脚本。受影响平台至少记录：

| 场景 | 必须确认 |
|---|---|
| 空白新装 | 目标版本正确，本地服务稳定启动 |
| 旧版正在运行时升级 | 新版本运行，Token/配置/设备身份保留，无多余旧进程 |
| 同版本重复执行 | 幂等，不重复安装、不改变设备身份 |
| 已装更高版本 | 不降级 |
| 停止后再次安装 | 恢复启动 |
| 下载/校验/启动失败 | 非零退出、明确原因、实际恢复结果与记录相符 |

破坏性失败注入用隔离测试；真机降级、重启、卸载等额外操作必须另行获准。
不支持或无设备的场景标记未验收，不推断通过。设备在线不在安装器成功判定内。

完成条件：公网读回正确、目标场景证据齐备、用户确认测试结果；不能以脚本退出 0 替代启动确认。

## 7. 正式发布与归档

正式发布需要单独明确授权。核对最终提交、审核摘要、验收记录、正式目标和回滚备份；
不可变版本文件先行并读回，最后切换三个标准入口和配置。
核对 `run.ddnsto.com` 三个地址仍映射到 apps 中的同名文件，配置引用的安装器真实存在且摘要/大小一致。

完成条件：记录发布前后摘要、实际环境、验证时间、结果和限制；用户交付包含最终命令及更新说明。
只有公网发布与验收均完成才能写“已上线”；测试发布不能改标为正式发布。

## 回滚分支

1. 对比线上当前摘要与本次刚发布的摘要；不同则停止，避免覆盖后续发布。
2. 只恢复本次改动的标准入口和配置备份；保留不可变脚本和用户配置。
3. 经 HTTPS 读回，确认三个友好地址、配置和安装器恢复到预期组合，记录回滚结果。

入口和配置回滚只影响后续执行安装命令的选择结果，**不会自动把已升级设备降级**。
设备恢复必须依据该平台实际事务状态另行处理，不能承诺所有平台都能完整回退安装包。

## 安装域名与完整 apps 发布（2026-11-24）

控制台固定访问 `https://run.ddnsto.com`。运维将 `install.sh`、`install.ps1` 和
`install.md` 直接映射到 `apps/ddnsto/` 的同名文件，不进入 `ddns-server` 或
`ddnsto-static`，不使用 Host 渲染，也不建立域名专属目录。
构建检查摘要一致性，人工审核与上线授权仍独立进行。Windows 用户入口为 `install.ps1`，
不是 `source/` 中的模板；原生 apps 索引范围保持不变。

先暂存不可变版本实现，再激活标准入口及配置，最后更新控制台。业务环境参数不改变脚本下载源。候选测试分发及固定入口已另行实现，见 [部署模型](ddnsto-install-deployment.md) 首节；不改变正式发布流程。此前安装域名方案证据见 [发布记录](verification/2026-11-20-ddnsto-release-install-domain.md)。运维交接在工作区 `ddnsto-meta/09-playbooks-SOP/DDNSTO一键安装-正式部署说明.md`。

## 2026-12-31 发布交接补充

安装器由运维直接从GitHub同步已审核提交后发布；交接记录应包含仓库、分支或标签、精确提交和对应候选。168上的安装器快照或Git bundle仅用于审阅追溯，不能替代GitHub同步。产品资源仍须先发布并校验，随后才推广引用它们的安装器入口。

本批OpenWrt由用户手动上传168并通知；收到通知后核验实际包的版本、架构、摘要和大小，再更新推荐配置及生成脚本。通知前保持现有推荐。GUI依赖签名服务，出现故障先通知用户修复，相关GUI发布保持阻塞，恢复并验证签名后再继续。
