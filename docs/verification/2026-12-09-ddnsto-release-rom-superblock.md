# DDNSTO 0.4.1：OpenWrt /rom 识别和重复阻塞

## 范围和依据

延续已授权的测试环境修复；不变更客户端包、zsetup 核心或正式入口。
保留已经测试发布的 0.4.0。用户日志显示 /rom 的 per-mount options 为
`rw,relatime`，旧规则据此拒绝布局，同时三个安装路径重复计入根目录异常。

Linux mountinfo 将 per-mount options 与分隔符后的 super options 分开：
https://docs.kernel.org/filesystems/proc.html （3.5 节）。仅看前者不能断言
SquashFS 超级块可写。用户尚未提供 /rom 完整记录，不能宣称其超级块标志已确认。

## 修复

- 在已有 Overlay 路径、目录元数据、procd、身份映射等检查上，确认 /rom 是
  SquashFS 并检查超级块明确为 ro；rw 或缺少 ro 仍拒绝。
- 根目录异常只计一个 OW_ROOT；依赖此根目录的路径项显示 pending，其他路径
  独立异常仍阻塞。没有跳过实际安装事务的权限检查。
- 符合已验证布局时提供非递归人工修复命令，不执行系统根目录 chmod/chown。
  修复目标是给出准确处理路径，不承诺异常根目录可以直接安装成功。

## 验证

先新增用例复现 rom_options=rw,relatime 导致 E_ROOT_LAYOUT 以及重复计数，
确认测试失败后修改实现。Root 9 项、doctor 9 项、release config 10 项通过；
LuCI 16 项、OpenWrt transaction env 2 项通过。
覆盖 rw 挂载/ro 超级块、可写超级块、非 SquashFS、容器、用户映射、异常路径，
并断言无根目录权限修改、配置不变。不是用户 EasePi 真机安装验收。

## 发布

测试候选：`20261209-0.4.1-rom-superblock-r1`。正式发布不在本次范围。
已原子更新固定测试入口 `https://web.toany.net/ddnsto-test/install.sh`。
公网入口、索引、0.4.1 安装器字节与候选一致，均为 no-store。
入口 SHA-256：`fafdcbb80828c66735c4c80987a982c6b04fca80798de71e10bea9157c5eca95`。
完整 OpenWrt 顶层套件在 root 测试环境下 69 项通过；普通用户运行时有 4 项
因夹具使用 root 所有权检查失败，切换正确测试身份后通过，未放宽权限校验。
Bash 4.2 POSIX 兼容 4 项、应用接口 5 项通过；生成器一致性和 diff 检查通过。
未提交、未推送，正式入口未更新；待用户复测设备实际的超级块标志和布局后续检查。
