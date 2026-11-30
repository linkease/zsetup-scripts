# OpenWrt 小空间候选 0.3.5 测试发布

状态：测试候选已发布，非正式发布，用户真机待验收。

## 范围与授权

- 用户报告红米 AX6000，实际系统 ImmortalWrt 23.05.4 / aarch64 / opkg。
- 原入口 `20261125-0.3.3-entry-r6` 仍指向 0.3.3；HTTPS 正文摘要
  `31642e21fc07f69d150b7a4a6e683e05d08a055b87ce67be5518fc55dbf2bd49` 与历史文件一致。
- 重放旧版根分区空间检查：需 192937984 字节（184 MiB），用户约 63 MiB，返回 12。
- 源提交 `66d647f941efabd60e519992f8275a2058b27333`，分支 main；起始代码工作区干净。
- 本轮用户“继续”授权部署新的测试候选并交付命令；不覆盖历史候选，不部署正式入口，
  不修改控制台、nginx 或业务服务，不操作用户设备，不自动提交或推送文档。
- 新入口：`https://web.toany.net/ddnsto-candidates/20261130-0.3.5-openwrt-space-r1/ddnsto/install.sh`。
- 标准小入口与既有测试打包器；核心和客户端包仍使用官方来源。默认连接正式业务环境。

## 产品与验证边界

- 安装器由 0.3.3 更新至已提交的 0.3.5，不在本轮修改客户端产品配置或摘要。
- OpenWrt 保持 IPK/APK；4.2.8 lite 实际是 Micro 二进制封装，不能宣传为 Zig。
- 产品大小及审核依据见 `2026-11-26-ddnsto-openwrt-measured-budget.md`；
  Linux 进程/systemd Zig 的测试与限制见同日期对应验证记录。
- 按本设备 opkg/aarch64、lite 4.2.8、独立 tmpfs 计算：根分区预算 24779981 字节，
  临时预算 35213398 字节；用户约 63 MiB / 236.8 MiB 满足这两个预算。
  这不是该真机完整安装成功的证据，inode、路径安全与实际包安装仍由设备检查。
- 完整测试候选包含其他平台的同一版本实现，但本轮只面向该 OpenWrt 问题交付测试。

## 发布及验收

- DDNSTO 顶层 233 项：184 通过、49 项可选环境跳过；OpenWrt 生命周期 29 项通过，
  pinned products 6 项通过。生成一致性与 diff 检查通过。
- 新测试小入口在无网络 Bash 4.2 容器中通过 POSIX 语法检查。
- 沿用前轮真实 native、sudo、服务隔离及 3 MiB tmpfs 的验证记录；本轮未重跑全量
  `scripts/check.sh` 或真机安装，不将这些标记为本轮验收。
- 打包目录：`dist/ddnsto-test-20261130-0.3.5-openwrt-space-r1`。
- 只增加服务器目录 `/home/ddnsto/installer-candidates/20261130-0.3.5-openwrt-space-r1/`；
  使用独立隐藏暂存目录，22 项 SHA256SUMS 校验成功后重命名激活。
- 公网 HTTPS 全量读回 23 个文件（含 SHA256SUMS），全部与本地产物逐字节一致；
  全部返回 `Cache-Control: no-store`。未修改 nginx 或重启业务服务。
- OpenWrt/aarch64/opkg 索引唯一指向 `ddnsto/versions/0.3.5/install.sh`，
  大小 684229 字节，摘要 `469095b39c03c5b6a30dad32f4113146fad65e30b5861fd7536be4c5488a96a6`。
- 小入口摘要 `6479f7d3056dba4c3d9ee5061a05bd5a7c589be32f27e7478073477d6c771e63`。
- 完整版本安装器与已提交的 apps 正文一致；候选只改变安装资源分发地址。
- 本轮只读下载核验：aarch64 lite 4.2.8 IPK 从 fw.koolcenter.com 取得，4665736 字节，
  配套 LuCI/IPK 和中文包从 dl.istoreos.com 取得，75316 / 1410 字节，三者 SHA-256
  均与审核配置一致。主包在 dl.istoreos.com 的 curl 30 秒检查超时，改查官方兜底源成功；
  不代表用户设备网络必然同样表现，未修改原下载源、超时或校验策略。
- 旧 r6、0.3.4 候选及正式地址均未覆盖。无需还原原入口即可停止分发此测试链接。

用户测试命令：

```sh
curl -fsSL https://web.toany.net/ddnsto-candidates/20261130-0.3.5-openwrt-space-r1/ddnsto/install.sh | sh -s -- --token '用户令牌'
```

用户需反馈本地安装/启动结果；若失败，保留完整输出与本次生成的 events.log。
不自动降级或换绑；不要求用户删除旧配置。设备在线不属于安装器成功判定。
历史候选保留，回退测试入口不等于回退已安装的客户端。
