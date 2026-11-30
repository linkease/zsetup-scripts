# 固定测试入口与控制台测试模块

状态：测试分发及测试控制台已部署并读回验证；未提交、未推送、未修改正式入口。

## 范围

- 用户确认使用 `https://web.toany.net/ddnsto-test/install.sh`。
- 控制台自动带当前账号 Token；正式安装区域仍使用 run.ddnsto.com。
- 默认连接正式业务；显式测试业务选项和平台限制不变。
- 不修改客户端包、安装器正文及版本配置；首次选择已部署的
  `20261130-0.3.8-openwrt-tmpdir-r1`，其用户反馈见 tmpdir 发布记录。
- zsetup-scripts 基线 `3a1995f`；本次新增测试入口激活工具、测试与文档。
- 固定入口只复制候选小入口；其内部资源仍绑定不可变候选地址。
- 完整清单本地校验及 HTTPS 逐文件读回后才允许原子切换，旧摘要比较和互斥锁防止并发覆盖。
- 不执行安装、不停止任何设备服务；本次验收是分发和界面行为，不冒充新一轮平台安装验收。

## 验证与部署

- 新增激活工具测试先红后绿：7/7，通过首次激活、切换后回滚、旧摘要冲突、
  本地损坏、公网字节不一致、路径越界、错误候选绑定保护。
- 控制台两组直接相关测试先红后绿：19/19。
- 安装器生成检查通过；DDNSTO 测试 252 项，203 通过、49 可选环境测试跳过。
- 标准 `check.sh --native-bin /tmp/zsetup/rescue/0.6.4/zsetup` 软件测试 81 项（80 通过、1 跳过）后，
  仍因 `scripts/remove-managed.sh` 生成漂移在 module_layout 检查失败。
  此前 tmpdir 发布记录已用未修改 HEAD 归档重现；本次没有改动该文件或对应生成器，不宣称全量标准检查通过。
- nginx 路由模板测试先红后绿；实际 `nginx -t` 通过并 reload。
- 控制台 `pnpm build` 和既有部署流程中的 `pnpm build:staging` 通过；保留原有大包体积警告。
- 扩展前端回归 347 项：340 通过、4 跳过、3 失败。
  `installer-candidate` 超时单文件复跑为 23 通过、1 跳过；剩余两项（设备详情滚动样式、
  套餐续费固定日期）在未修改 HEAD 的独立归档目录重现，非此次入口改动引入。
- 测试服务器维护工具：`/home/ddnsto/promote-ddnsto-test-20261130.py`。
  对既有候选清单及 28 个文件逐项完成本地 SHA-256、HTTPS 正文和 no-store 检查后，首次激活。
- nginx 配置备份：`/etc/nginx/conf.d/web.toany.net.conf.pre-stable-test-20261130`。
  修改前 SHA-256：`4d7be9f597db5500168033c0cd13f78cca17c3492b5fb3d31c72eee970863ebb`；
  修改后：`20ed291c6de9c0380bf14f1f9aa57873ebf38921a9a588644a0ffe10ff0d6062`。
  只在实时配置加入精确固定入口及未知路径 404，未替换其他路由。
- 固定入口为 31,326 字节；公网 200、text/plain UTF-8、no-store、nosniff；
  SHA-256：`386b4eaaeb11da92f9de6dcf4bc9de3178b45f32d9ba5eee29538dffa7ba2944`，
  与不可变候选入口相同；`sh -n` 通过，未知测试路径返回 404。
- 测试控制台使用原有 `ops_deploy_frontend_selected.sh test-toany` 流程；备份：
  `/home/ddnsto/shared/ddnsto-static/.backups/console-2026/20261130-091520`。
  入口资源 `index-COwzjx8P.js`；公网 `/app/` 和 `/app/mobile/` 各 9 个 HTML/JS
  文件与本地 staging 构建逐字节一致；新固定 URL 存在、r6 消失、正式 run.ddnsto.com 保留。
- 没有回写本地 ddnsto-static，也没有运行真实设备安装。用户此前反馈的是同一 0.3.8 候选启动成功。
- 回滚入口使用同一工具指定旧候选和当前 SHA；本次只在隔离目录演练切换/回滚，不让公网短暂退回旧版。

## 用户命令

```sh
curl -fsSL https://web.toany.net/ddnsto-test/install.sh | sh -s -- --token 'YOUR_TOKEN'
```

后续明确发布新的候选后，按部署文档激活并读回固定入口，无需修改或重新部署控制台。
