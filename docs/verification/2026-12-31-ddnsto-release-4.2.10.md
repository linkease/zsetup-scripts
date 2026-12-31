# DDNSTO 4.2.10 / installer 0.4.14 local candidate

This is an isolated local candidate, not an upstream release commit or a public deployment. Original source HEAD: 3f5b3a65cea39ea49046ebcb88a9a0cba7941e44. source-snapshot.json, original-worktree.patch and source-snapshot.tar.gz retain the original dirty snapshot; candidate.patch records only this batch. Local Git baseline and candidate commits are provenance records only. Nothing was pushed or activated.

Scope: Linux Standard, Windows, macOS and Synology pins 4.2.10; five modern ASUS channels use user-supplied Lite binaries (source unavailable), immutable merlin/<channel>/4.2.10/r1 URLs. Armsoft remains4.2.8, OpenWrt core remains4.2.9 and Zig/legacy remain unchanged. LuCI retains reviewed4.2.8-r4 bytes and hashes at new openwrt/luci/4.2.8-r4/r1 paths; legacy backup unchanged. GUI and QNAP installer not added. 58 previous immutable installer version files, including0.4.13, compare byte-for-byte equal to the input snapshot.

Health: the prior allowlist bypassed the additional health protocol probe for4.2.10; it did not fail normal installations. Fixed client a04b14c and reviewed4.2.9 commit090065b5b0841aa4a983187987e31aa229190f16 have identical internal/httpstatus and cmd/cli_ddnsto/status_server.go/test code. Real4.2.10 httpstatus Go tests pass. Added4.2.10 failing-probe test first failed (returned0); health-only allowlist now includes4.2.10 and requires five probes then exit13 on failure. Assignment/test-environment allowlist deliberately remains unchanged: explicit --version4.2.10 --env test is still rejected and is not covered as ready.

Tests: final DDNSTO suite342 tests,285 passed/57 skipped; ASUS105 tests,104 passed/1 skipped, including real archives for all six channels; agent guide3 passed; build and generated-product checks passed. Shell compatibility is separately logged in bash42-tests.log. This is no real router/NAS/desktop installation validation.

First-pass failures retained in ddnsto-tests.log/asus-tests.log: six Synology cases used simulated4.2.9-7 post-install state or obsolete same/newer fixtures; two Linux metadata cases expected4.2.9 and old digest; product choice expected4.2.9; macOS marker expected4.2.9; two disk-budget cases expected old archive size (total12 DDNSTO failures). Updated concrete expected values without weakening checks. ASUS exact-pin fixture had ipq64/qca size one byte too large; reuse test simulated an older installed version and correctly upgraded, now models4.2.10. Unknown future version non-downgrade still tested with4.2.11. New immutable ASUS and LuCI path tests were observed failing before implementation; logs retained.

57 skipped cases:25 require explicitly disposable containers;17 need native binary/C fixture;8 require root-owned retained config;2 legacy-shell cases rerun separately;1 published native path,1 other published-native probe,1 isolated3MiB filesystem,1 reviewed Zig/native offline namespace,1 reviewed Zig offline namespace. ASUS skip requires provided BusyBox. Skips are not passes.

Public comparison:17 differing paths, all DDNSTO artifacts or DDNSTO/global indices; no other applications differ. The candidate includes previously local0.4.10–0.4.13 scripts absent from current public checksum list, so historical local changes still require review. prepare only validates packaging and does not authorize or prove full runtime readiness. Public referenced new package URLs must be confirmed after operations publish; never activate before that. No stage/activate command was run.

## 原仓库整合与提交（2026-12-31）

用户授权提交安装器全部修改。整合前核对原工作树与隔离候选基线的669个文件，内容完全一致；在保留0.4.13及更早不可变脚本的基础上应用0.4.14候选。首次校验发现补丁应用受umask影响生成文件为775/664，且被Git忽略的apps/SHA256SUMS仍是旧值；重新执行标准build.py恢复755/644并生成清单，未改历史脚本字节。

安装器由运维从GitHub同步已审核提交后发布；本次只授权本地提交，不代表已推送或上线。OpenWrt由用户手动上传168并通知后，再核验主包和更新相关引用，当前仍保留4.2.9。新MyGO GUI另批处理；签名服务故障先通知用户修复，受影响平台暂停发布。

整合后复验：DDNSTO套件342项，285通过、57因环境条件跳过；六渠道真实归档ASUS套件105项，104通过、1项BusyBox条件跳过；58份历史不可变脚本字节保持一致。标准检查发现complex_migrations_test仍期待0.4.13，已更新为0.4.14，保持其10应用/137平台记录断言并通过单独复验。生产安装器和GUI未发布。

扩展检查发现macOS旧预期仍引用4.2.9，已同步当前目标版本并保留防降级、下载次数及配置保护断言；macOS专项184项全部通过。标准check.sh使用已存在的zsetup 0.6.4二进制，真实进程22项通过；修正旧预期后从失败位置续跑。权限桥接测试因容器拒绝写/proc/self/uid_map而未通过（unshare Operation not permitted），属于明确环境限制，不能记为完整标准检查通过；不修改宿主权限。

标准检查后续：Linkspace、KSpeeder（14项）、FastPVE、FastNet bootstrap与原生安装检查通过。DDNSTO真实服务存储测试同样因unshare写/proc/self/uid_map失败而受阻，其后的依赖服务隔离用例未完成；这是与权限桥接相同的环境限制。
