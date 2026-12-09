# 华硕同名包更新：0.4.3 测试候选

用户授权继续修复并在 admin@192.168.3.247:2222 验证安装、启动和重复安装。
正式入口不变，不提交或推送。本轮允许必要的 DDNSTO 短暂停止，不变更 Token。

## 复现与审核

该设备运行旧固定参数的 zsetup download 返回 11，明确提示 integrity check failed。
HTTPS curl 下载成功。rogsoft 现为 4.2.9、8220440 字节，而旧 pin 为 4.2.8、
8104981 字节。之前 doctor 不执行真实下载；本地模拟回归不能发现 CDN 同名包替换。

六渠道 CDN 下载并核对 version、.valid、大小及 SHA-256，值维护于
sources/ddnsto/platform-releases.json。rogsoft/mtksoft/ipq32soft/ipq64soft/qcasoft
均为 4.2.9，armsoft 仍为 4.2.8，后者保持原包和摘要。
五个现代渠道双架构和 armsoft 单架构，共 11 种包/架构受控解包检查通过。
rogsoft 非二进制文件与本地 rogsoft/ddnsto/ddnsto 内容一致，只有二进制和版本变化。
安装器不执行下载包的 install.sh/uninstall.sh，继续使用受控事务。

## 修改

新增唯一渠道版本查询，所有包校验、升级比较、复用判断、dbus 版本写入及计划显示
使用该查询。现代渠道 4.2.9、armsoft 4.2.8；不把现代版本套到旧 ARM Linux 2.6。
原生下载错误分类：固定完整性错误为 E_PACKAGE_CHANGED，准备工具失败为
E_INSTALL_TOOL，其他下载错误为 E_DOWNLOAD；保持失败前原服务不停止，不放宽校验。

## 验收记录

首轮测试候选 `20261209-0.4.3-asus-r1`，最终候选为 `20261209-0.4.3-asus-r2`。
r2 只补齐推荐版本查询在渠道尚未识别时调用现有识别器，避免将 armsoft 默认视作 rogsoft。

设备验收前 ddnsto_version 和 Token 为空、无 ddnsto 运行进程，但保留旧 current 链接。
因此本次是残留目录下新装，不是运行中升级。未覆盖非空的其他账号 Token。
首轮实际下载、校验、受控安装和启动均返回 0；实际二进制 `-v` 为 4.2.9，
dbus 版本为 4.2.9，Token 等于用户提供值，原功能字段逐项 cmp 不变。
运行程序为新私有 runtime/ddnsto，父子进程 18131/18133 均处于 S 状态。
第二次运行返回 0，运行目录和进程均不变，延后复查进程稳定，无重复安装或重启。
没有验证云端在线；其余五渠道仅包审核和自动测试，不是真机验收。

自动回归：最终华硕专项 103 项，102 通过、1 因本机缺少 BusyBox 可执行文件跳过。
启用了真实六渠道归档检查；先前以符号链接提供归档触发安全拒绝，改用真实文件后通过，
没有放宽脚本的符号链接保护。Bash 4.2 POSIX 4 项、运行中升级模拟 11 项、配置 10 项通过。
顶层回归 323 项：289 通过、31 跳过、3 个既有 Linux legacy 夹具缺少
installer_valid_directory 的失败，与前轮记录一致，不宣称全量全绿。

固定测试入口已切到 r2 并回读与本地候选一致，Cache-Control=no-store。
入口 SHA-256：`f19be6a4b48d4ec5d5ba30675c6c6daa045660db8f9b901703351ed3d9d401c7`。
最终固定入口在同一真机重跑返回 0，进程和 runtime 不变，实际二进制仍为 4.2.9。
设备诊断：`/jffs/.ddnsto-installer/tmp.f92c0a6db77bc1e092abcc45/events.log`。
正式入口未更新，未提交、未推送。
