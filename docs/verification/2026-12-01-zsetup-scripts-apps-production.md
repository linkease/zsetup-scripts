# zsetup-scripts 完整 apps 正式发布

状态：正式发布完成；源站、四个 apps 公开域名及 `run.ddnsto.com` 复核通过。

## 范围与候选

- 用户于 2026-12-01 明确要求按既有正式服务器流程发布最新 `zsetup-scripts`。
- 源提交：`fe98261c2c7551c3020f71dc37516f888e5050c3`。
- 旧正式发布 ID：`b15faa9bf8656366762e1647fefa54d91c5ae40427e41156ff02bd9885b5ed93`。
- 新候选发布 ID：`255eb45c04328fecd9f5dabe0f15c36ba28417cb6f226fb77b1596edcd1238b4`。
- 候选包含 10 个应用、118 个发布文件；DDNSTO 标准安装器更新到 0.3.8，保留
  0.3.3 及全部历史不可变版本。
- 固定目标：`root@192.168.3.1` 的
  `/mnt/sata3-1/istore-data/public_html/binary/zsetup-scripts/apps`。不修改外层
  `/binary/zsetup`、`/binary/ddnsto` 或其他产品目录。
- `apps/SHA256SUMS` 由发布协调器从本地 apps 树重新生成，不由 Git 跟踪。

## 发布前验证

- `build-ddnsto-products.py --check`、`build.py`、`build.py --check`、
  `git diff --check` 和公开树检查通过。
- 标准 `umask 022` 下 DDNSTO 顶层 252 项通过，49 项可选真实平台/隔离环境测试跳过。
  当前共享容器默认 `umask 0002` 会使夹具祖先目录组可写，安全策略按预期拒绝；没有
  为测试放宽产品所有权检查。
- GNU Bash 4.2.0 POSIX 专项 4/4 通过。
- 标准检查的软件层 81 项通过、1 项可选跳过；全仓检查随后被既有
  `scripts/remove-managed.sh` 生成漂移阻断。该问题已在 0.3.6–0.3.8 测试发布记录中
  独立复现，不属于 apps 发布树；本记录不宣称全仓检查通过。
- `publish-apps.py prepare` 和只读 `plan` 通过。DDNSTO 标准入口 SHA-256：
  `2ccabeaf74537150a22b6518b323f7d77698ac9418c43401be3c118072c2bb37`；
  0.3.8 不可变脚本 SHA-256：
  `1f1335f304c19a138b180a8232fc54034984dfc018f9cfafb6938b4f31b3385c`。

## 发布结果与回退

- 完成时间：`2026-12-01T03:34:08Z`。
- `publish-apps.py publish` 依次完成暂存、激活和验证，返回 0；140 次不可变文件
  公开检查和 472 次激活后最终公开字节检查通过。
- 服务器事务 phase 为 `activated`；随后单独运行只读 `verify`，再次完成 472 次
  公开字节检查。
- 无查询参数并跟随重定向回读 `dl.istoreos.com`、`fw.d4ctech.com`、
  `fw20.koolcenter.com`、`fw.koolcenter.com`：四站的 `SHA256SUMS`、
  `ddnsto/install.sh` 和 `ddnsto/versions/0.3.8/install.sh` 均与本地逐字节一致。
- `https://run.ddnsto.com/install.sh`、`install.ps1`、`install.md` 分别与 apps 中的
  三个标准资源一致。PowerShell 摘要为
  `223b33132b8634f94aaea13c34f6ab280ac485bd3d7b40360559d2d4e7de6767`，指南摘要为
  `e782d0ad1fdcf172307984a71ad405918fc4a2dd4e26229c5e4e81932b9b72fc`。
- 本轮只发布脚本、配置和完整 apps 清单，没有操作用户设备或修改客户端产品包；
  既有 0.3.8 测试入口真机反馈仍是平台验收依据，本次公开字节验证不等同新一轮设备验收。

回退快照：

```text
/mnt/sata3-1/istore-data/public_html/binary/zsetup-scripts/apps/zsetup/.apps-rollback-255eb45c04328fecd9f5dabe0f15c36ba28417cb6f226fb77b1596edcd1238b4
```

如需回退，只恢复本次管理的入口、配置和清单，不删除不可变历史，也不自动降级设备：

```sh
python3 -B scripts/publish-apps.py rollback \
  --server root@192.168.3.1 \
  --binary-root /mnt/sata3-1/istore-data/public_html/binary \
  --release-id 255eb45c04328fecd9f5dabe0f15c36ba28417cb6f226fb77b1596edcd1238b4 \
  --approve 255eb45c04328fecd9f5dabe0f15c36ba28417cb6f226fb77b1596edcd1238b4
```
