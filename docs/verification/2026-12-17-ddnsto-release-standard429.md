# 0.4.12 OpenWrt standard 4.2.9 与 Micro 安装路径移除

本地候选，未部署、未提交。
默认安装 standard 4.2.9；持久空间不足且能验证 tmpfs 时尝试 Zig 4.2.9。
已校验的 Zig 安装继续使用 Zig。历史 --variant lite 选择映射到 Zig，
不再按内存低于900MB选择 Micro，不保留4.2.8 Micro 的下载/摘要/空间配置。
CDN 的 lite/4.2.9、lite-apk/4.2.9 是 Zig 包，保留这些实际路径。

四架构×IPK/APK来自 https://fw.koolcenter.com/binary/ddnsto/openwrt/standard/4.2.9/
及 standard-apk/4.2.9/。包内元数据为4.2.9，配对二进制摘要一致。
摘要、大小、逐文件4KiB取整预算见同目录 openwrt-standard429-products.json。
APK通过独立apk-tools3解包，IPK通过tar读取，未执行跨架构二进制。

预算18项、版本配置10项通过；用户真机验收未执行。

最终验证：顶层341项，284通过、57环境条件跳过；实际选包路径与摘要专项6项通过；
自动OpenWrt12项、旧Shell兼容4项通过；生成一致性及diff检查通过。
新旧同名客户端升级的真机验收尚未执行，未更新固定测试或正式入口。
