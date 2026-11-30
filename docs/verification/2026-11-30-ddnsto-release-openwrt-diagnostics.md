# OpenWrt 安装后检查诊断候选 0.3.6

状态：测试候选已部署并完成 HTTPS 读回；待用户真机反馈，非正式发布。

## 授权与边界

- 用户“继续”授权增加精确检查诊断并部署独立测试地址。
- 基线 main / 66d647f941efabd60e519992f8275a2058b27333；工作区另有上一轮未提交发布记录，保留。
- 不修改客户端版本、包摘要、权限策略、配置、Token、zsetup 核心或正式入口。
- 用户 ImmortalWrt 23.05.4 / aarch64 / opkg 在 0.3.5 安装完成后报 E_OWNERSHIP。
  用户提供的文件/父目录权限、包归属、配置大小均正常；根因仍未复现，不能称已修复。
- 历史 0.3.5 文件保持不变，新增不可变 0.3.6。其他平台仅随同一 POSIX 安装器生成；产品配置不变。

## 实现

- 在实际保护检查失败处分项记录 path、ancestors、file_type、owner_read、owner、
  mode_read、mode、package_owner、config_size_read、config_size。
- 记录检查路径、检查返回码、受限数字实际值、包管理器和 stat/ls 元数据来源。
  不记录配置内容、包管理器原始输出、Token、任意环境变量或命令行。
- 写入既有私有 events.log，同时将首行详情转交外层失败摘要，避免子进程输出被屏蔽。
- installed 但尚未通过启动验证时改为“尚未确认启动”，不再断言启动失败。
- 诊断不修改原有安全门槛、失败返回码或自动恢复行为。

## 验证记录

- TDD：先运行 tests/ddnsto_openwrt_diagnostics_test.py，10 个失败分支缺少诊断、
  1 个状态文案断言失败；实现后 3 项测试（含 10 分支）通过，外层摘要能显示检查详情。
- 测试使用隔离文件和包管理器接口替身，不操作主机/用户设备的服务或包。
- 无 stat 的真实文件元数据检查通过；这不是用户固件故障已复现的证据。
- 首轮顶层 236 项出现 1 个既有“启动失败”文案断言，按本次修订契约更新；重跑
  236 项：187 通过、49 项可选环境跳过。OpenWrt 生命周期 29 项、产品配置 10 项、
  标准应用接口 5 项、安装指南 3 项通过。生成一致性与 git diff --check 通过。
- 0.3.6 完整 POSIX 安装器通过禁网 Bash 4.2 容器的 --posix -n 检查。
- 标准 scripts/check.sh --native-bin 使用 /tmp/zsetup/rescue/0.6.4/zsetup：
  software 81 项完成（80 通过、1 跳过），随后 module_layout 在
  scripts/remove-managed.sh 生成文件不一致处停止。将 HEAD 解包到独立目录、运行 build.py
  补齐被忽略的 SHA256SUMS 后，同样的 build-entrypoints.py --check 错误复现，确认是基线问题。
  本次不修改该无关文件，不称全仓检查通过。
- 仓库说明中的原生源码文档路径当前不存在；本轮仅使用已验证的发布核心，不改其协议/实现。

## 测试部署结果

- 地址：`https://web.toany.net/ddnsto-candidates/20261130-0.3.6-openwrt-diagnostics-r1/ddnsto/install.sh`。
- 使用已有 package-ddnsto-test.py，只新增候选目录，校验后原子激活。
- 本地输出 dist/ddnsto-test-20261130-0.3.6-openwrt-diagnostics-r1；服务器使用同名候选 ID，
  隐藏暂存目录内 24 项 SHA256SUMS 校验后重命名激活。HTTPS 读回包括校验清单的
  25 个文件，全部与本地逐字节相同且返回 no-store。
- 小入口 SHA256：`4a40aa647f396f9a7eeb54ae68626091fa90fbaa6f18bb2fa8e4ea8e86ca3153`。
- 完整 0.3.6 安装器 688205 字节，SHA256：
  `b66d9ce5855987a1ac54c86aa155d43156b99b75f8def8935acb7bde2e75d512`。
- 未提交/推送本轮代码；候选包含基线上的本轮工作区修改。产品配置及历史 0.3.5 文件未变。
- 已只读确认 nginx 的 /ddnsto-candidates/ alias 指向 /home/ddnsto/installer-candidates/，
  返回 no-store；不修改 nginx、控制台或业务服务。
- 产品连接默认正式环境；不加 --env test。
- 用户需返回这一次输出和对应 events.log。旧候选保留，停止分发新地址即可回退入口，
  不等于降级已安装的客户端。
