# 变更记录

## 0.1.2 — 2026-12-14

### 变更

- 仓库更名为 `DaFeiYu-boop/dsh-termux`，显示名与默认运行目录统一为 **dsh-termux**
  （`~/.local/share/dsh-termux`）；旧目录 `~/.local/share/dsh-termux-alpha` 若已存在则继续沿用。
- `install.sh` 的 profile 托管标记改为 `# >>> dsh-termux: ...`，并自动清理旧标记块。
- 文档、测试与 CI 路径同步更新。
- 验证记录：0.3.0-rc.2 真机（aarch64）升级、doctor 全绿；dsh-purge 1.7.33 下
  52/73 applied、0 待清洗（3 drifted + 3 skipped，等插件适配 rc.2）。

## 0.1.1 — 2026-12-13

### 修复

- **`dsh-t update` 在 Android 上必然假阴性回滚**：它内联跑 `node scripts/doctor.mjs --quick`
  时没带 `--require shim/android-dns.cjs`；Termux 的 glibc 没有 `/etc/resolv.conf`，
  doctor 里的 `dns.lookup` 探针必然 `EAI_AGAIN`，于是把刚装好的版本判失败并回滚，
  看起来像「新版本不兼容」。现在与启动器、`cmd_doctor` 使用同一组 preload。
  实测：修复前 100% 假阴性，修复后 `exit 0`。
- `dsh-t status` 的通道提示少一个右括号，且把旧的 `alpha` 标成 newer。

### 变更

- **`dsh-t update` 默认不再固定追 `alpha`**，改为按 semver 取最新的 dist-tag。
  实测 2026-12：`alpha=0.3.0-alpha.1`、`next=0.3.0-rc.1`、`latest=0.2.2-rc.5`，
  三条通道各走各的，追 alpha 会漏掉真正最新的 rc。
  显式锁通道仍可：`dsh-t update alpha|next|latest`，或直接给版本号。
- `dsh-t status` 列出全部通道，并给出该执行哪条命令。
- **CI 从只测 `alpha` 改为 `matrix: [alpha, next]`**：`concurrency` 放在 job 内
  （workflow 级拿不到 `matrix` 上下文），两个通道各自独立取消；workflow 名改为
  `channels-check`。两条通道首次运行均通过（含 doctor、附件路径、relay 403/200 断言）。
- 验证记录：0.3.0-rc.1 真机（aarch64）安装、doctor 全绿、
  插件层补丁重打后 56/56 applied。

## 0.1.0

- 首个可用版本：官方 glibc Node + JS shim（`link()` 回退、目录 fsync 适配、
  node-pty `/bin/bash` 修补、c-ares DNS）+ relay 页面解决 SameSite 跨站 403。
- 源码补丁数 0，升级只换版本目录。
