# lede-build —— 只放配置的 lede 云编译仓库

不含任何源码。每次运行 Actions 时现拉 [`coolsnowwolf/lede`](https://github.com/coolsnowwolf/lede)，
套用本仓库的配置编译，产物发到 Release。上游怎么改都不用你 merge、不用解决冲突。

> 完整操作手册（运行参数、机型/插件清单写法、加第三方插件、报错对照表）见 **[BUILD.md](BUILD.md)**。

## 一个工作流，四类机型，勾哪类编哪类

只有一个工作流 `build-firmware.yml`。点 Run workflow 时有四个分类勾选框，
勾中的分类下的所有设备各编一份（每台设备一个 job，互不干扰），共 9 台。

| 分类（勾选框） | 源码位置 | 设备 |
|---|---|---|
| `group_zte` | `target/linux/zte` → `zx279133` | ZTE F7005MV3、ZTE G7615AV5、STAR SG350H |
| `group_airoha` | `target/linux/airoha` → `an7581` | Nokia XG-040G-MD (UBI)、烽火 HG5382A、烽火 HG5585F-CT、烽火 HG5585F-CU |
| `group_qualcommax` | `target/linux/qualcommax` → `ipq60xx` | 京东云 RE-SS-01 |
| `group_x86` | `target/linux/x86` → `64` | Generic（全驱） |

设备清单不写在 YAML 里，写在 **`devices.conf`**，六列、空格分隔：

```
分类   任务名              board      subtarget  device                产物目录
zte    zte-f7005mv3        zte        zx279133   zte_f7005mv3          zte/zx279133
```

- **任务名**：job 名、artifact 名、Release 标签都用它，起个看得懂的名字即可。
- **device**：`target/linux/<平台>/image/<子目标>.mk` 里 `define Device/` 后面那串，
  前面加 `CONFIG_TARGET_<平台>_<子目标>_DEVICE_` 就是配置符号。
- **加设备**：加一行；**减设备**：删一行。不用碰工作流。

同一子目标的多台设备必须分成多行、多 job——写进同一个 `.config` 时 `make defconfig`
只会保留最后一台。

## 插件：三层（共用 / 分类 / 单机）

- `plugins.conf` —— **共用插件**，所有机型都编。一行一个包名，`-包名` 表示关掉。
- `plugins-group-<分类>.conf` —— **分类插件**：`plugins-group-zte.conf`、
  `plugins-group-airoha.conf`、`plugins-group-qualcommax.conf`、`plugins-group-x86.conf`。
  只对 `devices.conf` 第一列是该分类的机型生效。
- `plugins-<任务名>.conf` —— **单机型插件**。现有 4 个：`plugins-zte-g7615av5.conf`、
  `plugins-an7581-hg5585f-ct.conf`、`plugins-an7581-hg5585f-cu.conf`、
  `plugins-ipq60xx-jdcloud-re-ss-01.conf`，只在这 4 台生效。

工作流按 `plugins.conf` → `plugins-group-<分类>.conf` → `plugins-<任务名>.conf` 的顺序叠加，
后一层覆盖前一层（`-包名` 优先于同名正项）。这跟上游 coolsnowwolf/lede 的分层一一对应：

| 上游机制 | 本仓库对应 |
| --- | --- |
| `DEVICE_TYPE:=basic/router/nas` → `DEFAULT_PACKAGES.<type>` | 各 `plugins-group-<分类>.conf` |
| 设备 `define Device/xxx` 的 `DEVICE_PACKAGES`（含 `ZTE_ONU_COMMON_PACKAGES`） | 不用写，选对 `devices.conf` 的设备符号就自动进固件 |
| `.config` 里 `CONFIG_TARGET_DEVICE_PACKAGES_<board>_DEVICE_<dev>` | `plugins-<任务名>.conf` |

被设备 `DEVICE_PACKAGES` 强行 `select` 的包用减号关不掉，只会给一条 `::warning::`。

## 现役分层（2026-12-31 起）

| 层 | 放了什么 |
| --- | --- |
| `plugins.conf`（共用，全 9 台） | 基础网络（iptables / ipset / tproxy / veth / sched / xdp-diag）、curl + CA、`default-settings`、`luci`；ddns 三件 + upnp / autoreboot / arpbind / filetransfer / vsftpd / vlmcsd / nlbwmon / wol / ssr-plus；natmap / usb-printer / ttyd / tailscale-community / smartdns / ksmbd；猫点饭四包（主题 + 应用 + data + stun）；Lusion 主题；**`luci-app-lumen`**（外部单包）；**`luci-i18n-wifihistory-zh-cn`**（补丁生成） |
| `plugins-group-zte.conf` | 平台包 zmesh / prplmesh / zte-iptv / autocore-arm，必装 **`luci-app-zte-oc`、`luci-app-zte-audit`**；负项：passwall / openclash / nikki / ssr-plus / ddns 三件 |
| `plugins-group-{airoha,qualcommax}.conf` | `autocore-arm`；负项同上；**nikki 四件套**（见下） |
| `plugins-group-x86.conf` | `autocore-x86`；**nikki 四件套**；不带任何负项（所有包全留） |
| `plugins-{zte-g7615av5, an7581-hg5585f-ct, an7581-hg5585f-cu, ipq60xx-jdcloud-re-ss-01}.conf` | 这 4 台的 device define 带无线包，单独加 `luci-app-wifischedule` + `luci-app-wifihistory` |

## 透明代理与内网工具：nikki + Lumen（2026-12-31 换掉 prism，lucky 也已换回 Lumen）

**`luci-app-lumen` 全机型，取代 `lucky` + `luci-app-lucky`。**
lucky 是 Go 版（v2.17.8），编译时按架构拉官方预编译二进制，二进制大、常驻内存高，还自带一个 Web 端口、配置不在 LuCI 里。
实测刷入 F7005MV3（#19 固件）后内存占用明显比之前的 Lumen 版高，所以改回 Lumen。
Lumen 是纯 C（`lumend`，约 1 MB 级）+ LuCI 面板：DDNS、ACME 证书、反代、端口转发都有，零额外 Web 端口，配置全在 LuCI。
代价是它不在 lede 主树和任何 feed 里，要自己维护一个小镜像仓 `lamwoping/lede-fxfall-pkgs`（只有这一个包，clone 很小）。

**`nikki` 只给 airoha / qualcommax / x86，取代 `luci-app-prism`。**
四件套一起写：`luci-app-nikki` + `nikki` + `mihomo-meta`（内核，体积大头 30~45 MB）+ `luci-i18n-nikki-zh-cn`。
它要求 firewall4，并自动带入 `kmod-nft-tproxy` / `kmod-nft-socket` / `kmod-inet-diag` / `kmod-tun` / `kmod-dummy` / `yq`。

ZTE 三台**不给**透明代理：prism 原本就因 `DEPENDS` 里的 `+TARGET_zte:kmod-npu-tun`（ZWRT 自研驱动，lede 没有）
在 ZTE 上编不过；光猫定位也用不上，还给 flash 添压力。prism 要用就在设备上单独装 apk。
`plugins-group-zte.conf` 里保留 `-luci-app-nikki` 作兜底。

## 第三方来源：两种方式

**1. 整仓 feed** —— 写 `feeds.extra.conf`，格式同 `feeds.conf.default`，只取 `src-` 开头的行。
现役两条：

```
src-git maofan https://github.com/huladabang/luci-theme-maofan.git          # 猫点饭：一仓 5 包
src-git nikki  https://github.com/nikkinikki-org/OpenWrt-nikki.git;main     # Mihomo：一仓 4 包
```

**2. 单个包** —— 写 `packages.extra.conf`，三列 `包名 仓库地址 [子目录]`，拷进 `package/<包名>`。
现役一条：`luci-theme-lusion`（`cheneylaw/luci-theme-lusion`，仓库根就是包本体）。

### 外部单包：`luci-app-lumen`

它不在 coolsnowwolf/lede 主树和任何 feed 里，原始来源是 `fxfall/ZWRT` 的 `package/fxfall/luci-app-lumen`（整仓约 420 MB，不适合直接 clone）。
所以抠成小镜像仓 **`lamwoping/lede-fxfall-pkgs`**（2026-12-31 重建，只放 `luci-app-lumen`，58 个文件、约 1 MB），
`packages.extra.conf` 里一行：`luci-app-lumen  https://github.com/lamwoping/lede-fxfall-pkgs.git  luci-app-lumen`。
以后升级：从 `fxfall/ZWRT` 重新拷包、推到镜像仓即可，`plugins.conf` 不用改。
网页上传会丢可执行位，工作流拷贝后会按 OpenWrt 约定 `chmod +x`（`init.d` / `uci-defaults` / `hotplug.d` / `libexec` / `lib/upgrade/*.sh` / `rpcd/ucode`）。

### 已弃用：`luci-app-prism` / `lucky`

`luci-app-prism` 换成 nikki 四件套（airoha / qualcommax / x86）；`lucky` + `luci-app-lucky` 因内存占用过高换回 Lumen。
两行都在 `packages.extra.conf` / `plugins.conf` 里留了注释说明，需要时取消注释即可回退。

## `patches.extra.sh`：三件事（erofs 源 / 默认主题 / wifihistory 中文）

「额外补丁」步骤在「装完 feeds」之后、「写 .config」之前执行，现在做三件事：

**1. `tools/erofs-utils` 切 git 源。** kernel.org 对该 snapshot tarball 一律 403，OpenWrt sources 镜像也没这个包，
四条镜像全挂 → Nokia XG-040G-MD（要打 erofs 镜像）会踩「tools/erofs-utils failed to build」。补丁把它指到 GitHub，pin `v1.8.10 @ 51b5939b`。

**2. 默认主题固定 `design`。** 首启时 `/etc/uci-defaults` 按文件名排序执行，三套主题互相覆盖：

| 包 | 脚本 | 行为 |
| --- | --- | --- |
| `luci-theme-maofan` | `30-luci-theme-maofan` | 只注册 `luci.themes.Maofan`，**不激活** |
| `luci-theme-design` | `30_luci-theme-design` | 写 `mediaurlbase=/luci-static/design` |
| `luci-theme-lusion` | `85_luci-theme-lusion` | **无条件**写 `mediaurlbase=/luci-static/lusion` |

`85_` 晚于 `30_` → 默认主题被 lusion 抢走（#19 的 re-ss-01 实测如此）。补丁加一个 `99-zzz-luci-theme-design` 排在最后写回 design，
三套主题都保留，仍可在「系统 / 语言和界面」里切换。注：`luci-app-design-config` 在 luci 的 `openwrt-25.12` 分支已不存在（上游
`DEFAULT_PACKAGES.router` 还列着它，构建时被静默丢弃），所以 design 没有配置页，属正常。

**3. `luci-app-wifihistory` 补中文。** 上游这个包**整包没有 `po` 目录**（luci `openwrt-25.12` 全树 14826 个文件里只有
`Makefile` / `htdocs/.../status/wifihistory.js` / `init.d` / `usr/sbin` / acl / menu.json），所以不会生成
`luci-i18n-wifihistory-zh-cn`，21 条界面串永远是英文（同批的 `luci-app-wifischedule` 有中文，对比很明显）。
补丁往 `feeds/luci/applications/luci-app-wifihistory/po/zh_Hans/` 写一份 po，`luci.mk` 扫到后自动多出中文包，
`plugins.conf` 里加了 `luci-i18n-wifihistory-zh-cn` 来选它。

> 历史：`luci-theme-lusion` 曾自带 `root/usr/libexec/luci-arp`，与 `luci-mod-status` 同名文件撞车（12-30 三台 ZTE 各跑 3h40m 后失败），
> 当时靠改名绕过。现版本（0.3.4）已不再带该文件，#19 装包正常，这段改名代码已移除。


## 校验与基线

勾上 `check_only` 就只跑到校验为止，不编译、不出包，整轮约 **5 分钟**：
拉源码 → 装 feeds → 写 `.config` → `make defconfig` → 逐条核对设备符号和插件名。

能抓三类问题：包名拼错 / feed 没装 / 设备符号不存在（`::error::`，直接失败）；
`kmod-*` 在某机型内核里不存在时只给 warning（上游同样静默跳过）。

每次构建还会跑一步只读的「上游包集对照」：从 `tmp/.targetinfo` 里 dump 该机型真实的上游包集
（平台默认 + 设备专属），和 `baseline/upstream-<任务名>.txt` 比较，多出/少了就给 `::warning::`。
没有基线文件时，除了打印清单，还会把清单写进当次运行的 **Summary 页**——
复制成 `baseline/upstream-<任务名>.txt` 提交即可建立基线。

**现有 9 份基线**（纯上游数据，与插件清单无关）：

| 机型 | 上游包数 | 机型 | 上游包数 |
|---|---|---|---|
| zte-f7005mv3 | 126 | an7581-hg5585f-ct | 82 |
| zte-g7615av5 | 137 | an7581-hg5585f-cu | 81 |
| zte-sg350h | 126 | ipq60xx-jdcloud-re-ss-01 | 91 |
| an7581-nokia-xg-040g-md | 77 | x86-64 | 121 |
| an7581-hg5382a | 76 | | |

建立后复跑一遍，确认既没有「上游新增」也没有「上游已移除」——说明基线与上游当时状态一致。

## 其他文件

- `feeds.extra.conf` —— 额外整仓 feed（现役 maofan + nikki）
- `packages.extra.conf` —— 外部单包（现役 lusion、lumen；prism 已注释）
- `patches.extra.sh` —— 编译前的补丁钩子（现役 lusion 改名隔离）
- `baseline/` —— 9 台上游包集基线
- `files/` —— （可选）覆盖进固件根目录的文件，如 `files/etc/uci-defaults/99-my-setup`

## 怎么跑

1. Actions → 左侧 `Build lede 固件` → Run workflow
2. 勾分类；要只校验就勾 `check_only`（此时记得把 `create_release` 关掉）；
   `create_release` 默认开，编完直接发 Release
3. 跑完在 Releases 下固件，或从当次运行的 Artifacts 下（保留 14 天）

参考耗时：check_only 约 5 分钟；单台 ZTE 全量编译约 3 小时 20 分，9 台并行（受 runner 并发限制排队）。
Release 标签形如 `lede-zte-f7005mv3-20261227-12`，`cleanup` job 只保留最近 12 个。

## 跟上游同步

不需要 Sync fork，也不 fork 源码。每次运行（含 check_only）都重新 clone 上游 master，
所以永远编最新代码——上游的改动自动生效，本地没有需要 rebase 的东西。
想钉版本就在 `upstream_ref` 填分支名或标签（如 `v23.05` 或某个 commit），留空即 master。

上游动了包名、删了包时，check_only 会立刻报 error / 「上游已移除」。建议流程：
**上游有新提交 → 先 check_only → 干净再全量编译**。

## 变更记录

- **2026-12-31（夜）**：`patches.extra.sh` 扩成三件事——保留 erofs-utils 切 git 源，新增「默认主题固定 design」
  （`99-zzz-luci-theme-design`，压掉 lusion 的 `85_` 覆盖）与「wifihistory 中文 po」；`plugins.conf` 加 `luci-i18n-wifihistory-zh-cn`。
  起因：re-ss-01 实机（#19 固件）反馈默认主题不是 design、wifihistory 只有英文。
- **2026-12-31**：`lumen` → `lucky`（全机型）、`prism` → `nikki` 四件套（airoha / qualcommax / x86）；
- **2026-12-31（同日回退）**：实测 `lucky` 常驻内存偏高 → 全机型改回 `luci-app-lumen`，镜像仓 `lede-fxfall-pkgs` 重建（只放 lumen）；`erofs-utils` 的 kernel.org 源 403 → `patches.extra.sh` 切成 GitHub git 源
  `feeds.extra.conf` 增 `nikki` feed；建立 9 台基线；工作流在缺基线时把清单写进运行摘要。
  同日踩坑并修复：上传时整份覆盖 `feeds.extra.conf`，丢掉原有 `maofan` feed，导致一轮 9 台报 45 errors。
- **2026-12-30**：新增 `patches.extra.sh` 与「额外补丁」步骤，解决 lusion 的 `luci-arp` 冲突；
  三台 ZTE 全量编译通过（94 MB / 102 MB / 94 MB）。
- **2026-12-29**：首版四分类工作流；加装 natmap / ttyd / ksmbd / smartdns / maofan / lusion；
  ZTE 必装 `luci-app-zte-oc` + `luci-app-zte-audit`；无线机型加 `wifischedule` + `wifihistory`。
