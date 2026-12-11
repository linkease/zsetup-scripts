# 0.4.6：小闪存设备补齐 LuCI

## 范围与授权

用户确认原地址 LuCI 包已更新，要求继续在固定设备 192.168.3.174 验证一键安装页面。
本次仅测试环境，保留客户端、账号和配置；不发布生产、不提交或推送。
基线 84db47d。客户端推荐仍为原配置，本次不将 Zig 4.2.2 自动升级到 4.2.9。

## 产品审核

原地址 openwrt/luci-app-ddnsto.ipk 与 .apk 已是 4.2.8-r2，均移除 block-mount。
APK 保留 libc、ddnsto、luci-lua-runtime；IPK 声明 libc、ddnsto。
语言包同步更新摘要。下载大小、SHA256、审核空间预算见
[产品证据](2026-12-11-luci-products.json)。
预算按解包文件 4 KiB 取整及目录计算，不使用 IPK 错误偏小的 Installed-Size 代替真实展开空间。

## 实现

- 现代页面不再要求 block-mount，旧 backup 包仍保留其真实依赖。
- 移除 Zig 且闪存小于 8 MiB 时无条件跳过页面的分支。
- 只有确认 tmpfs 时使用拆分预算：缺失页面/语言包展开空间 + 包数据库重写/新记录 + 64 KiB。
- 下载、解压、缓存及原有临时余量计入 RAM；非 tmpfs 保留原预算。
- 只计算尚缺的页面包；仍通过包管理器安装和原有摘要校验。
- LuCI 失败继续作为客户端已启动后的独立附加步骤失败报告。

## 真机验收

设备 WR3000K ARM64，APK 3.0.5，已有 Zig 4.2.2，已有 Lua runtime，无 block-mount。
开始约 1084 KiB 闪存可用，执行公开候选后：

- 客户端仍 4.2.2，procd running=true，配置 SHA256 不变。
- luci-app-ddnsto 4.2.8-r2 与中文包安装成功，未安装 block-mount。
- 安装器返回 0，事件 luci=ready；诊断 /tmp/ddnsto-result.kmBHMl。
- 安装后即时 df 可用 1068 KiB；UBIFS 异步写入使瞬时值不能当作最终占用。
- 真实 LuCI 登录后，页面、index.js、配置 API 均 HTTP 200；API ok=true、mounts=[]。
- 未修改 WebDAV 设置，不宣称 Zig 旧客户端具备页面所列的所有高级功能。

候选：https://web.toany.net/ddnsto-candidates/20261211-0.4.6-luci-r1/ddnsto/install.sh

## Zig 4.2.9 边界

另行下载的 lite-apk/4.2.9/ddnsto_aarch64.apk 在 RAM 解包执行 -v/help，确认 Zig 4.2.9。
声明展开大小 1673182 字节，大于当前约 1 MiB 剩余闪存，升级期间新旧二进制与数据库峰值
尚未完成验证，因此本次仅验收保留已有 Zig 的 LuCI 补齐，不将此结果表述为 4.2.9 升级通过。

## 本地验证

- 新增测试先复现缺 block-mount 失败、1 MiB 页面预算失败，再修复通过。
- 顶层 DDNSTO 回归 331 项，292 通过、39 跳过（部分平台/权限/解释器前提）。
- 内部回归 532 项，528 通过、4 跳过。
- LuCI 专项 18 项、空间预算 16 项、产品摘要 6 项、产品配置 10 项通过。
- Shell 兼容 4 项通过，包括 sudo 启动的只读禁网 Bash 4.2 容器。
- 生成一致性与 git diff --check 通过。

## 测试入口

已切换 https://web.toany.net/ddnsto-test/install.sh 到上述候选。
入口 SHA256：007bc46cefc60c500a7917ae8369b5bd312d8b57cbb1daa4d3918e555597ae3d。
上一个候选 0.4.5 保留，生产入口未修改。

固定入口重复执行：installer_exit=0，事件直接进入 installed/starting/started/luci=ready，
无 luci=repairing；配置摘要一致。sync 后可用闪存 1072 KiB。
诊断目录 /tmp/ddnsto-result.JEFFPk。没有执行卸载或设备重启。

使用已发布 zsetup 0.6.4 在 sudo 私有命名空间运行 DDNSTO 服务和包管理器集成套件通过，
覆盖 opkg/apk、缓存、tmpfs、失败清理、健康检查与回滚。

标准 check.sh 在 privilege_bridge 被宿主禁止非特权 uid_map 写入拦截；该项以 sudo 隔离命名空间补跑通过。
其前置检查通过，不将整条标准流程写为全量通过。
