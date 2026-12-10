# 4.2.9 分平台推荐更新（安装器 0.4.4）

用户授权按建议更新配置、控制台 GUI 链接、部署测试候选并验证升级；不包含正式发布、提交或推送。
源码基线 152a0fc。首轮测试候选为 20261210-0.4.4-client429-r1；Windows 启动等待修复后为 r2；Linux 压缩程序能力识别修复后为 r3。

## 产品审核与范围

Linux standard、macOS、Windows CLI 从 4.2.8 更新为 4.2.9；群晖从 4.2.8-7 更新为 4.2.9-7。
公开包实际下载，摘要与发布 SHA256SUMS/群晖 latest.json 核对；Linux 逐架构 JSON 摘要与程序字节一致，
本机 x86_64 程序 -v 返回 4.2.9。桌面归档有 version.txt；SPK INFO 为 4.2.9-7。
产品 URL、实测大小和 SHA256 见同目录 2026-12-10-ddnsto-429-products.json。
Linux 下载及架构二进制预算同步取新包实值，不沿用旧大小。

OpenWrt 4.2.9 standard/lite 目录 404，继续 4.2.8；华硕现代五渠道已为 4.2.9，
armsoft 4.2.8 保持；Linux 独立裸 Zig VERSION=4.2.1，保持现有 pin。
linux-binary/VERSION 仍为 4.2.6，不作为自动最新版本源。
Windows GUI 4.2.9 ZIP 同时验证摘要；前端 GUI 链接独立更新，CLI pin 不控制 GUI。

## 兼容与回归

新增红灯测试确认：原健康检查在 4.2.9 被跳过、显式 4.2.9 测试 assignment 被拒绝。
扩展已审查协议白名单到 4.2.8/4.2.9；未知版本不随推荐配置自动加入。
客户端现有 /healthz 返回 ok，测试 assignment 入口仍为 DDNSTO_TEST_SERVER_ASSIGNMENT_JSON。
不移除历史 macOS 4.2.1 凭据迁移 pin，不改变设备身份与防降级逻辑。

## 实际升级与兼容发现

- macOS 192.168.9.197：CLI 4.2.8 → 4.2.9，登录服务 Running；重复执行 PID 77942 不变。
  ddnsto.yaml 与 .ddnsto_boot.cfg 的 SHA256 均保持；备份在 ~/ddnsto-validation-20261210-429。
- 群晖 DS220j 192.168.9.121：4.2.8-7 → 4.2.9-7，客户端 -v=4.2.9，PID 12548 → 2279，
  重复执行仍为 2279；配置和身份摘要保持；备份在 /root/ddnsto-validation-20261210-429。
- 本机 Linux 非 systemd：在临时私有 HOME 下通过公网旧入口安装 4.2.8，再由本次公网候选升级
  4.2.9；PID 556715 → 598083，重复执行不变，config.yaml 摘要保持，/healthz 返回 ok。
  该新建测试实例尚未生成 boot 身份文件，不宣称验证了 Linux 身份迁移；结束后停止本实例。
- Windows 192.168.9.214：首轮升级失败，已成功回滚至原 4.2.8，配置与身份保持。
  定位为计划任务 Running 但 PowerShell 包装器尚未启动客户端子进程，原检查立即拒绝 Count=0。
  修复允许最多 15 次初始观测等待子进程，随后仍需同路径、同 PID/创建时间连续 4 次观测。
  首次看到进程后消失/重启、重复进程、任务不匹配仍失败；循环最多 18 次观测。
  Windows 原生延迟启动测试先红后绿，包含启动期限边界、超时、消失、重启、PID 复用等场景。
  r2 公网入口实际从 4.2.8 升到 4.2.9，单进程 PID 3480；最终诊断为 succeeded/code=0，
  路径 C:\Users\admin\AppData\Local\DDNSTO-install-a4d4899371f1488db58d241cd0a7e799。
  身份与安装标记摘要保持。ddnsto.yaml 按既有升级逻辑新增 production 环境注释，剔除该注释后
  原用户配置逐字一致，不宣称 YAML 原始摘要完全未变。

fw.koolcenter.com 与 fw0.koolcenter.com 八个产品包下载摘要一致；dl.istoreos.com 从维护机
访问均返回 HTTP 403，未绕过 HTTPS/校验，真实设备下载选择了可用的 KoolCenter 源。

## 本地验证

- 配置生成一致性及分平台配置测试 10 项通过；标准 apps 接口 5 项、指南 3 项通过。
- Bash 4.2 POSIX（禁网只读容器）及本机解析共 4 项通过。
- 控制台安装相关测试 43 文件，344 通过、4 跳过；pnpm build 通过（已有大 chunk 提示）。
  GUI 下载版本及群晖手动下载目录同步更新；仅源码/本地构建，未发布控制台静态文件。
- 顶层普通用户回归 324 项：289 通过、31 跳过、4 个 OpenWrt root 文件归属夹具失败。
  在原提交 152a0fc 同样复现；以 root 执行这 8 项 OpenWrt 重装测试全部通过。
- root 顶层回归 324 项：290 通过、31 跳过、3 个既有 Linux legacy 测试缺少
  installer_valid_directory；原提交 root 下这 3 项同样失败。未更改实际迁移保护。
- macOS default 28 项、产品 pin 6 项、群晖下载 16 项、规则一致性 8 项均通过。
- 内部扩展套件 530 项，16 个失败与原提交 528 项的失败名称完全一致；4 跳过。
  历史失败含旧源码相对路径及 macOS 自举路径/提示文案断言，不据此宣称全绿。
  本次随后修正了已修改版本文案测试的过时“未查询推荐版本”断言，冷启动路径历史断言仍保留。
- 标准 check.sh：软件层 81 项（80 通过、1 跳过）后被既有 remove-managed.sh 生成漂移阻塞；
  基线 maintain_remove_helper(check=True) 复现相同漂移。未顺手改动无关卸载工具。

Windows 重复公网安装成功，PID 3480 不变，重复安装前后配置摘要相同；原身份摘要保持，
任务 Running，执行策略 Restricted，已安装 EXE SHA256 与 4.2.9 发布包一致。
重复安装最终诊断：C:\Users\admin\AppData\Local\DDNSTO-install-89bca6ab869a4a9790b61774640df342，succeeded/code=0。
Windows 原生默认安装/升级/无降级/账号保护测试与完整稳定性场景测试通过。

## 显式测试业务环境补查

Linux 4.2.9 x86_64 是压缩程序，grep 明文 assignment 标记不存在。离线给实际二进制传非法
DDNSTO_TEST_SERVER_ASSIGNMENT_JSON，程序明确返回 205（在网络连接前拒绝），证实支持该入口。
新增精确已审核二进制摘要到唯一平台配置，调用 zsetup checksum 识别；不执行程序探测、不猜版本能力。
历史明文标记兼容判断保留。精确摘要匹配与篡改拒绝的回归先红后绿，业务环境测试现为 21 项通过。
r3 Windows 安装器正文与已验收 r2 字节相同。Linux 在临时 HOME 中以公网 r3 入口执行
--env test --switch-environment 成功；实际进程环境里的 legacyControlAddr 和 controlWssURLs
与测试业务配置一致，/healthz 返回 ok。仅检查配置与本地启动，不声称云端在线。
测试完成后通过安装器 stop 停止临时进程，/proc 中已不存在该 PID；保留 PID 记录文件属于当前行为，
不能用“记录文件仍存在”判断进程仍在运行。未停止其他用户实例。

## 测试发布

最终候选：20261210-0.4.4-client429-r3。
固定入口：https://web.toany.net/ddnsto-test/install.sh
Windows 候选：https://web.toany.net/ddnsto-candidates/20261210-0.4.4-client429-r3/ddnsto/install.ps1

候选先上传临时目录、校验 SHA256SUMS，再原子重命名；promote-ddnsto-test.py 校验公开资源
后比较旧入口摘要并原子切换。最终 HTTPS 200、Cache-Control: no-store，读回 SHA256：
48d94a798d221cad725d7cb932f02cbddb83603003e872383ce0cbe01c826fea。
本地候选同名入口摘要一致。r2 固定入口也在 Linux 临时实例执行通过；r3 新增的显式测试环境
经过公网不可变候选实测。macOS/群晖为 r1 真机升级，后续变更只在 Linux 能力识别和 Windows 等待，
不将无关平台重跑描述为已执行。

前一稳定候选为 20261209-0.4.3-asus-r2；需要回滚入口时，用同一 promote 工具指定该候选，
expected-current 取实时入口摘要。入口回滚不会自动降级已经升级的设备。

正式入口未更新，未提交、未推送。



## 后续回归补齐

上述失败为当时的测试快照；后续修复、重新执行结果及剩余环境边界见 [历史回归修复记录](2026-12-10-ddnsto-regression-repair.md)。4.2.9 更新已提交为 53a9a14、7d50978；控制台提交 1a71b59。
