# lede-build —— 只放配置的 lede 云编译仓库

不含任何源码。每次运行 Actions 时现拉 [`coolsnowwolf/lede`](https://github.com/coolsnowwolf/lede)，
套用本仓库的配置编译，产物发到 Release。上游怎么改都不用你 merge、不用解决冲突。

> 完整操作手册（运行参数、机型/插件清单写法、加第三方插件、报错对照表）见 **[BUILD.md](BUILD.md)**。

## 一个工作流，四类机型，勾哪类编哪类

只有一个工作流 `build-firmware.yml`。点 Run workflow 时有四个分类勾选框，
勾中的分类下的所有设备各编一份（每台设备一个 job，互不干扰）。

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

## 插件：共用 + 单机型

- `plugins.conf` —— **共用插件**，所有机型都编。一行一个包名，`-包名` 表示关掉。
- `plugins-<任务名>.conf` —— **单机型插件**（可选）。比如 `plugins-x86-64.conf`，
  只在这台设备上生效；工作流先应用 `plugins.conf`，再应用它。

目前 `plugins.conf` 里是 32 项，等于上游 router 型机型的默认插件集
（`include/target.mk` 的 `DEFAULT_PACKAGES.router`）里还真实存在的那些——
zte 平台的 `DEVICE_TYPE` 是 `basic`，基础集是空的，所以不写这份清单就只剩 24 项目标包。

被设备 `DEVICE_PACKAGES` 强行 `select` 的包用减号关不掉，只会给一条 `::warning::`。

## 第三方插件：两种方式

**1. 整仓 feed** —— 写 `feeds.extra.conf`，格式同 `feeds.conf.default`，只取 `src-` 开头的行：

```
src-git kenzok8 https://github.com/kenzok8/openwrt-packages.git
```

**2. 单个包** —— 写 `packages.extra.conf`，三列 `包名 仓库地址 [子目录]`：

```
luci-app-nikki  https://github.com/nikkinikki-org/OpenWrt-nikki.git  luci-app-nikki
```

拉下来后拷进 `package/<包名>`，并在 `plugins.conf` 里写上它真实的 `PKG_NAME`。

## 校验（check_only）

勾上 `check_only` 就只跑到校验为止，不出固件，2~3 分钟：

拉源码 → 装 feeds → 写 `.config` → `make defconfig` → 逐条核对设备符号和插件名是否真进了配置。

能抓三类问题：包名拼错 / feed 没装 / 设备符号不存在。
`kmod-*` 在某机型内核里根本不存在时只给 warning（上游同样静默跳过）。

## 其他文件

- `feeds.extra.conf` —— 额外 feed（模板，默认全注释）
- `packages.extra.conf` —— 外部单包（模板，默认全注释）
- `files/` —— （可选）覆盖进固件根目录的文件，如 `files/etc/uci-defaults/99-my-setup`

## 怎么跑

1. Actions → 左侧 `Build lede 固件` → Run workflow
2. 勾分类；要只校验就勾 `check_only`；`create_release` 默认开，编完直接发 Release
3. 跑完在 Releases 下固件，或从当次运行的 Artifacts 下（保留 14 天）

Release 标签形如 `lede-zte-f7005mv3-20261227-12`，`cleanup` job 只保留最近 12 个。

## 跟上游同步

不需要 Sync fork，也不 fork 源码。每次运行都重新 clone 上游 master，所以永远编最新代码。
想钉版本就在 `upstream_ref` 填分支名或标签（如 `v23.05`），留空即 master。
