# OpenWrt 安装后临时目录环境修复 0.3.8

状态：测试候选已部署并读回校验，未提交。用户真机待验收，不操作用户设备。

## 原因和范围

lib/install-package.sh 在准备时导出 TMPDIR=$transaction_dir/pm-tmp；事务清理删除目录。
OpenWrt 默认流程继续执行归属检查和启动，继承已失效的 TMPDIR。opkg 初始化会在该目录
下 mkdtemp，因此查询也会失败，被包装为 E_OWNERSHIP。用户退出安装器后查询正常与之吻合。
上游依据：https://github.com/openwrt/opkg-lede/blob/master/libopkg/opkg_conf.c 。

仅在 DDNSTO OpenWrt ensure 的安装/更新调用边界保存并恢复 TMPDIR 的原值或未设置状态。
不修改共享安装库、不更换事务协调进程、不绕过包归属/权限检查、不自动重试掩盖错误。
保留原退出码；失败不进入启动阶段。客户端版本与包摘要不变；保留已有未提交修改。
新增 0.3.8，已发布测试版本 0.3.6/0.3.7 保持原字节。

## 回归

新增 ddnsto_openwrt_transaction_env_test.py 使用真实默认编排、事务开始/清理和归属解析，
包管理器替身模拟 opkg 初始化对 TMPDIR 的依赖，不操作真实系统包或服务。
修改前：未设置、空值、自定义路径三个场景均在安装后检查返回 2，并泄漏已删除路径；
失败安装场景也泄漏环境。修复后验证恢复环境、成功进入启动检查、原失败码保留。
该测试验证脚本缺陷，不替代用户固件完整安装验收。

本地验证结果：新增 2 项测试（含未设置/空值/自定义路径子场景）通过；DDNSTO 顶层
245 项（196 通过、49 项可选环境跳过），OpenWrt 生命周期 29 项通过。
产品生成及 apps 生成一致性、git diff --check、禁网 Bash 4.2 --posix -n 验证通过。
0.3.8 完整脚本 SHA256：`1f1335f304c19a138b180a8232fc54034984dfc018f9cfafb6938b4f31b3385c`。
0.3.7 SHA256 保持 `b4b14b591ab14568efd57d068acd1aeb1bf6d7d5b812666f04f76208c3edf849`。
线上旧测试入口不会自动取得本次修复，需使用下方新地址。
完整 check.sh --native-bin：software 81 项（80 通过、1 跳过），随后仍被既有
scripts/remove-managed.sh 生成不一致阻断；此前已独立验证是基线问题，本轮未修改它。

## 测试发布

用户授权“更新测试服务”。重跑环境恢复回归 2 项通过，生成一致性通过。
使用已有 package-ddnsto-test.py 打包至 dist/ddnsto-test-20261130-0.3.8-openwrt-tmpdir-r1。
只读确认 nginx alias/no-store 配置；新增服务器候选目录
/home/ddnsto/installer-candidates/20261130-0.3.8-openwrt-tmpdir-r1。
独立隐藏暂存上传，28 项摘要校验通过后重命名激活。
公网 HTTPS 读回 29 个文件（含清单），字节均与本地一致且返回 no-store。
小入口 SHA256：`386b4eaaeb11da92f9de6dcf4bc9de3178b45f32d9ba5eee29538dffa7ba2944`。
不修改正式入口、历史候选、nginx 或控制台；代码未提交/推送。

```sh
curl -fsSL https://web.toany.net/ddnsto-candidates/20261130-0.3.8-openwrt-tmpdir-r1/ddnsto/install.sh | sh -s -- --token '用户令牌'
```

使用原账号 Token，无需删除配置。测试分发地址不改变客户端业务环境，默认正式环境。
失败时反馈本次完整输出及对应 events.log。停止分发新地址即可回退入口，不等于回退设备版本。

## 用户反馈与提交

用户运行 0.3.8 测试入口返回“安装成功，启动成功”，日志路径为
/tmp/ddnsto-result.paGCBD/events.log。本地启动验证通过；尚未收到该日志内容，不能
据此确认本次执行了包重装，也不将云端在线标记为通过。未记录用户 Token。
用户随后授权提交并推送本轮 zsetup-scripts 修改；测试与实现按仓库约定分开提交。
