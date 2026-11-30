# DDNSTO 安装域名、业务环境与发布边界

## 2026-11-30：固定测试入口

测试控制台折叠模块固定使用：

```sh
curl -fsSL https://web.toany.net/ddnsto-test/install.sh | sh -s -- --token 'YOUR_TOKEN'
```

Token 来自当前登录账号，不写死示例账号。正式安装区域在所有构建中仍显示
`https://run.ddnsto.com/install.sh`，只有显式选择测试业务才添加 `--env test`。
测试模块仅 development/staging 可见；Windows CLI 和 AI 正式入口不随本次改动切换。

固定地址直接返回已经发布的小入口字节，不是另一个下载器；入口内索引/资源仍固定到
`ddnsto-candidates/UNIQUE_ID/`。无需重定向、无需每次重新加载 nginx，进行中的安装也不混用候选。
“最新”指最后一次明确激活且下载校验通过的测试候选，不是 Git HEAD，也不是已完成所有真机验收的承诺。

### 每次测试发布 / 回滚

1. 使用下节 `package-ddnsto-test.py` 生成唯一候选目录，按既有 SSH/rsync 流程上传到
   `/home/ddnsto/installer-candidates/.UNIQUE_ID-upload/`；校验 `SHA256SUMS`，确认最终目录不存在后
   原子重命名为 `/home/ddnsto/installer-candidates/UNIQUE_ID/`。不覆盖历史目录。
2. 把本仓库 `scripts/promote-ddnsto-test.py` 同步到测试主机上的维护目录。
   读取 `/home/ddnsto/installer-test/install.sh` 当前 SHA-256；首次不存在时用 `absent`。
3. 在测试主机执行（连接参数复用现有 test-toany 元数据，不新增服务器配置）：

   ```sh
   python3 /维护目录/promote-ddnsto-test.py \
     --candidate /home/ddnsto/installer-candidates/UNIQUE_ID \
     --entry /home/ddnsto/installer-test/install.sh \
     --expected-current PREVIOUS_SHA256_OR_absent
   ```

   工具逐项核对本地清单及 HTTPS 文件字节、no-store 缓存头、入口候选绑定；失败不修改旧入口。
   通过后使用锁、旧摘要比较及同目录原子替换切换一个小入口。保留终端输出的候选 ID 和新摘要到发布记录。
4. 用 HTTPS 下载固定地址，确认状态 200、`Cache-Control: no-store`、正文摘要与工具输出一致。
   此步骤未通过不可宣布发布成功；调查路由/缓存，必要时回滚。后续候选发布不再改控制台。
5. 回滚使用同一个工具，将 `--candidate` 改为之前的候选，并传入当前入口摘要。
   仍须完整校验和读回；只改变后续安装选版，不降级已经安装的设备。

首次路由：测试主机 web.toany.net 的 nginx 配置精确映射 `/ddnsto-test/install.sh` 到
`/home/ddnsto/installer-test/install.sh`，设置 text/plain、UTF-8、no-store、nosniff；
其他 `/ddnsto-test/` 路径返回 404，现有 `/ddnsto-candidates/` 映射保留。
工作区 `servers/ddns-server/config/nginx/toany/tx-nj-02.web.toany.net.conf` 保留对应配置。
上线前备份实际配置，局部修改，`nginx -t` 通过再 reload；不要用过期整份模板覆盖服务器其他路由。
脚本资源不放入 ddns-server 或 ddnsto-static。

本次记录：[固定测试入口](verification/2026-11-30-ddnsto-release-stable-test-entry.md)。

## 2026-11-25：小入口测试分发已实现

本节取代下文此前阶段“候选脚本测试发布待实现”的状态描述；正式发布流程不变。
标准 Shell 入口先完整解析再执行，子进程 stdin 与脚本文本管道分离；
复用 zsetup 下载索引、校验并执行不可变安装器，不内嵌各平台完整安装逻辑。

维护者准备独立测试目录：

```sh
python3 -B scripts/build-ddnsto-products.py
python3 -B scripts/build.py
python3 -B scripts/package-ddnsto-test.py \
  --output /tmp/ddnsto-test-UNIQUE_ID \
  --base-url https://web.toany.net/ddnsto-candidates/UNIQUE_ID
```

工具检查生成一致性，拒绝覆盖输出；从相同模板生成小入口和索引，完整安装器正文不变。
只将安装资源来源改到测试目录，zsetup 核心和客户端包保持官方来源；不写回 `apps/`，不上传。
测试源只有一个，不能重复作为 native download 的主源和 fallback，也不能只传 fallback。

取得测试部署授权后，复用 test-toany 已有 `/ddnsto-candidates/` 路由：上传到独立临时目录，
执行 `sha256sum -c SHA256SUMS`，确认目的目录不存在，再重命名激活。使用 HTTPS
逐项对照入口、索引、完整正文。不要覆盖历史候选或修改正式安装域名。
此测试准备器不替代正式 `publish-apps.py` 门禁，不新增服务器连接配置。

用户测试命令：

```sh
curl -fsSL https://web.toany.net/ddnsto-candidates/UNIQUE_ID/ddnsto/install.sh | sh -s -- --token 'YOUR_TOKEN'
```

应分享这里的小入口，不分享 `versions/` 中的完整正文作为管道入口。
Shell 解析完整入口后才开始工作；在支持 pipefail 的 Shell 中可开启它，以同时检查 curl 的退出状态。
本机制不是对入口自身的签名验证，入口和索引依赖 HTTPS 与发布权限；安装器正文通过索引中的 SHA-256 校验。
默认不传 `--env test`，即测试脚本但仍连接正式业务环境。完整指南继续描述正式地址，不应把
候选目录中的指南当作已发布的正式指引。

本轮测试部署与 macOS 验收记录见
[小入口测试记录](verification/2026-11-25-ddnsto-release-small-entry.md)。

更新：2026-11-24。状态：本地候选；本轮不部署、不做公网/真机验收。

后续测试进展：同日用户另行授权测试服务器与真机验证，已建立独立
`web.toany.net/ddnsto-candidates/20261124-8e83153-worktree/` 测试分发路径。
这不改变正式安装域名或控制台，不等于自动化测试发布服务已实现。
实际部署、设备结果和阻塞见 [真机测试记录](verification/2026-11-24-ddnsto-test-server-devices.md)；
下文“待实现/本轮不部署”保留为此前正式部署方案阶段的边界。

最新普通测试候选为 `20261124-0.2.5-r4`：群晖 status 已修复，华硕历史包隔离镜像升级通过并恢复原版，
OpenWrt 配置归属兼容修复、独立工作目录重装及普通入口重复执行通过。
华硕正式包版本不一致、OpenWrt 默认 /opt 写入异常仍未解除，详见
[兼容修复与验收进展](verification/2026-11-24-ddnsto-appliance-compatibility.md)。

## 唯一职责

`zsetup-scripts` 维护、测试标准入口、不可变版本安装器和安装指南到
`apps/ddnsto/`，作为 Git 跟踪的最终产物，随现有完整 `apps/` 发布。
控制台固定引用 `https://run.ddnsto.com`，不随网页 Host 变化。
`ddns-server` 与 `ddnsto-static` 不发布或渲染安装资源。
原有客户端包及 zsetup 核心下载来源保持不变。

部署使用运维现有上传/托管流程，不新增部署系统。优先使用服务器内部映射，让三个
`run.ddnsto.com` 地址直接读取 apps 中的同名文件；若使用 HTTP 跳转，目标必须为 HTTPS，
最多五次跳转并保留有效证书验证。不能对脚本或指南正文做 URL 替换。

```text
apps/ddnsto/                  # run.ddnsto.com 的路径映射根
├── app.json
├── install.sh                # POSIX 标准入口
├── install.ps1               # Windows 标准入口（UTF-8 BOM）
├── install.md                # AI Agent/人工安装指南
└── versions/0.3.0/
    ├── install.sh            # 不可变 POSIX 实现
    └── install.ps1           # 不可变 Windows 实现
```

## 运维映射（必须整体配置）

| 用户地址 | 下载站地址 |
|---|---|
| `https://run.ddnsto.com/install.sh` | `https://fw.koolcenter.com/binary/zsetup-scripts/apps/ddnsto/install.sh` |
| `https://run.ddnsto.com/install.ps1` | `https://fw.koolcenter.com/binary/zsetup-scripts/apps/ddnsto/install.ps1` |
| `https://run.ddnsto.com/install.md` | `https://fw.koolcenter.com/binary/zsetup-scripts/apps/ddnsto/install.md` |

三个路径逐项映射；未知路径返回 404。根 `/` 可选映射到 `install.md`，控制台不依赖根路径。
不能将所有请求重定向到旧 `install_ddnsto_linux.sh`。Windows 已作为 DDNSTO v0.3.0 的标准索引目标。
维护源码、模板和推荐配置位于 `sources/ddnsto/`，唯一注册清单位于
`apps/ddnsto/app.json`；说明和审核记录在 `docs/`，不部署。
发布树不生成 `_sites`、`current`、`agent/versions`、`i`、`i.ps1` 或
`ddnsto-install.sh` 兼容入口。这三个路由需要单独上线；
本地生成、测试通过不代表线上已经切换。

三个标准入口应 `Cache-Control: no-store`，`versions/` 路径可 immutable。资源缺失应返回真实 404，不回退 HTML。仅文本内容，不需要网关动态渲染。脚本代码更新不要求重新构建控制台；修改客户端推荐仍遵守 `platform-releases.json` 的唯一维护源约束。

重定向支持使用 curl 或 Windows PowerShell 的逐跳验证。GNU Wget 的 `--https-only` 不保证重定向禁止降级，所以 wget 备用入口仍拒绝跳转；遇到 301/302 会要求安装 curl 后重试。这是明确的兼容限制，不关闭 TLS 校验来绕过。

## 两个独立维度

| 场景 | 脚本来源 | 客户端业务环境 |
| --- | --- | --- |
| production 控制台 | 固定安装域名的标准入口 | 正式（省略环境参数） |
| development / staging 控制台 | 同一个已发布标准入口，不等于本地候选 | `--env test` / `-Environment test` |
| 本地脚本开发 | 工作区候选及隔离 fixture | 测试参数只决定业务连接；不更换脚本 |
| 后续候选脚本测试发布 | 开发者可更新的测试服务器（待实现） | 独立指定测试业务环境 |

本轮不增加 `--channel test`，也不实现候选脚本测试分发服务。将来测试分发要有独立来源、候选审查、激活及回滚记录，不能反复要求运维更新正式安装域名来测试未审查代码。

默认一律为正式环境：不传环境参数、旧安装没有环境记录，都按 production 处理，不要求用户补记录。只有显式传入测试参数才连接现有 test-toany 业务配置，不接受任意服务器 URL。环境保存在平台服务配置中，重启保持。已有明确环境记录发生冲突时需确认切换，保留 Token、设备身份和其他配置；实际自定义服务器配置仍单独核对。平台不具备可靠测试环境能力时在修改设备前报错，不回退正式环境。实际平台支持范围及验证结果见本次发布记录。

环境切换使用 Shell `--switch-environment` 或 PowerShell `-SwitchEnvironment`，配合目标环境及安装/更新动作；普通控制台复制命令不自动加入该确认参数。缺少环境记录的旧安装默认正式，正常安装、升级和修复不因此受阻，也不需要删除加密启动记录。切换授权不包含换绑或清除身份。

Windows GUI 保持原行为；测试控制台提示采用折叠区 CLI。安装/本地启动是本模块验收目标，云端在线不是脚本成功标准。

### 本轮平台边界

| 平台 | 测试业务环境实现 | 兼容限制 |
| --- | --- | --- |
| Linux/systemd | 受管 unit 持久化启动 assignment | 测试模式需要 jq；缺少环境记录默认正式；新客户端能力先核验再提交版本 |
| macOS | 用户 launchd 持久化启动 assignment，并核对已加载 job | 缺少环境记录默认正式；保留卸载后的已知环境及设备身份 |
| Windows CLI | 独立计划任务设置进程 assignment，保留业务配置环境记录 | PowerShell 5.1 运行/真机待验收；检测到停止后子进程残留即拒绝覆盖，不全局杀进程 |
| OpenWrt / 群晖 / 华硕 | 测试参数在业务修改前拒绝 | 现有发布包的服务模板没有已验证的统一 assignment 配置入口，正式安装能力保留 |
| Docker / QNAP / Unraid | 当前不新增测试环境支持 | 明确提示范围，不静默改用正式环境或其他安装方式 |

这是实现范围，不是实际设备验收结论。最终验证命令和跳过项以发布记录为准。

## 本地准备

在仓库根目录按 [发布 SOP](ddnsto-release-sop.md) 生成并测试：

```sh
python3 -B scripts/build-ddnsto-products.py
python3 -B scripts/build-ddnsto-products.py --check
python3 -B scripts/build.py
python3 -B scripts/build.py --check
python3 -B tests/ddnsto_apps_standard_test.py
python3 -B tests/apps/ddnsto/internal/agent_guide_test.py
python3 -B scripts/check-public-tree.py apps
(cd apps && sha256sum -c SHA256SUMS)
```

构建生成标准脚本和配置并更新全局 `apps/SHA256SUMS`；`--check` 检查入口、
版本实现、指南和摘要是否一致。`install.md` 直接维护，不由构建脚本合成；缺失时构建失败。
审核记录归档到 `docs/verification/`，不会进入 apps 发布目录。

## 正式发布与迁移

发布事务会按上一版 `SHA256SUMS` 精确识别、校验、快照并退休候选中已经不存在的受管文件；
不会使用广泛的 `--delete`。不在旧清单中的非受管服务器文件仍需另行核对和清理授权。

1. 审核源码及生成结果，获得授权后提交并推送 main，记录最终提交及回滚点；本轮不自动提交。
2. 按 [现有 apps 发布流程](apps-release.md) 执行 `scripts/publish-apps.py prepare` 和 `plan`。
   prepare 要求 apps 已提交且干净；不要为本地未提交候选绕过门禁。发布物仍为完整 apps，
   固定同步到 `/binary/zsetup-scripts/apps/`，不把 apps/ddnsto 直接覆盖 `/binary/ddnsto/`。
3. 获得精确 release ID 的上线授权后，使用现有协调器发布。版本文件先暂存并经 HTTPS
   回读，再激活三个标准入口及配置；不另建独立站点上传流程。
4. 运维修正上表域名映射，逐项核对三个入口字节、配置引用、Windows BOM、AI 文档和
   HTTPS 跳转；不能只检查 HTTP 200。链路通过后，按既有流程发布测试控制台，验收后发布正式控制台。
5. 现有服务器旧文件的清理是单独运维动作；本地删除旧副本不授权远端删除。保留全量同步的 legacy 排除保护，避免 `--delete` 清除历史资源。
6. 复制实际控制台命令完成获授权的目标设备验收；测试环境必须确认重启后业务环境仍正确。尚未做真实验收不得宣称上线就绪。

回滚使用现有 apps 协调器与准确 release ID，恢复该整体发布的可变文件，保留不可变正文。
整体发布回滚会影响该 release 中其他应用的可变文件，需核对版本，不能冒充仅 DDNSTO 回滚。
域名路由和业务控制台独立回滚。推荐回滚不会自动降级客户端，也不会自动恢复业务环境。
