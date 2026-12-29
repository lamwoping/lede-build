# 编译说明

本仓库 `lamwoping/lede-build` 只放配置，不含源码。每次运行 Actions 时现拉
[`coolsnowwolf/lede`](https://github.com/coolsnowwolf/lede) 的 master，套用本仓库的配置编译，
产物发到 Release。上游更新不用 merge，也不会冲突。

- 管机型：`devices.conf`
- 管共用插件：`plugins.conf`
- 管分类插件：`plugins-group-<分类>.conf`（zte / airoha / qualcommax / x86）
- 管单机型插件：`plugins-<任务名>.conf`（可选）
- 管外部 feed：`feeds.extra.conf`（可选）
- 管外部单包：`packages.extra.conf`（可选）
- 管工作流逻辑：`.github/workflows/build-firmware.yml`

---

## 一、一句话原理

工作流先按你勾的分类，从 `devices.conf` 里筛出要编的设备，生成一个矩阵（每台设备一个 job），
然后每个 job 各自：拉上游源码 → 装 feeds → 写这一台设备的 `.config` → 叠插件清单 → 编译 → 发 Release。
**没勾的分类完全不参与，等于"机型精简"不需要删任何源码目录。**

---

## 二、一次运行都做了什么

### job 1：生成编译矩阵（约 10 秒）

1. 把 4 个分类勾选框翻译成 `zte / airoha / qualcommax / x86` 列表。
2. 用第一列匹配 `devices.conf` 里没被注释的行（`#` 开头、空行跳过）。
3. 拼成 JSON 矩阵，打印出来方便核对；一个都没勾就 `::error::` 直接失败。

### job 2：每台设备一个 job（并行 6 个，单个上限 350 分钟）

| 步骤 | 做什么 | check_only 时 |
|---|---|---|
| 取出本仓库的配置 | 拿到 `devices.conf`、`plugins*.conf` 等 | 照做 |
| 克隆上游源码 | `git clone --filter=blob:none --depth=1 --branch <ref>` 到 `src/` | 照做 |
| 安装主机依赖 | 编译工具链、python3、ccache、qemu-utils 等 | 照做 |
| 更新并安装 feeds | 把 `feeds.extra.conf` 里 `src-` 开头的行追加到 `feeds.conf.default`，再 `feeds update -a && install -a` | 照做 |
| 放入外部插件 | 按 `packages.extra.conf` 克隆到 `extra/`，拷进 `package/<包名>`，去掉 `.git`，打印真实 `PKG_NAME` | 照做 |
| 写入机型配置 + 插件清单 | 见下方"配置是怎么拼的" | 照做 |
| 校验设备与插件 | 核对设备符号 `=y`、逐条核对插件名 | **到这里结束** |
| 下载依赖源码 | `make download -j$(nproc)` | 跳过 |
| 编译 | `make -j$(nproc)`，失败自动 `-j1 V=s` 重跑一次拿详细日志 | 跳过 |
| 收集产物 | 从 `src/bin/targets/<产物目录>` 拷到 `out/` | 跳过 |
| 上传 artifact | 名字 `<任务名>-<运行号>`，保留 14 天 | 跳过 |
| 发布 Release | 标签 `lede-<任务名>-<日期>-<运行号>` | 跳过 |

### job 3：清理旧 Release（可选）

把所有 `lede-*` 标签倒序排列，只留最近 12 个，其余连标签一起删。
`check_only` 或没开 `create_release` 时这个 job 直接跳过。

---

## 三、配置是怎么拼的

工作流不用 `configs/*.config`，每次现场生成：

```
CONFIG_TARGET_<board>=y
CONFIG_TARGET_<board>_<subtarget>=y
CONFIG_TARGET_<board>_<subtarget>_DEVICE_<device>=y
CONFIG_LUCI_LANG_zh_Hans=y
```

然后依次叠加插件清单（后者覆盖前者）：

1. `plugins.conf` —— 共用插件
2. `plugins-group-<分类>.conf` —— 该分类（zte / airoha / qualcommax / x86）共享的
3. `plugins-<任务名>.conf` —— 只给这一台设备加的
4. `files/` 目录（如果存在）—— 覆盖进固件根目录

最后 `make defconfig`，让 Kconfig 自己补齐依赖、剔掉不成立的包。

清单语法（两种文件通用）：

```
luci-app-filetransfer      # 打开
-luci-app-watchcat         # 关掉
# 整行注释，前面的 # 之后的内容都会被忽略
```

`-包名` 会被翻译成 `CONFIG_PACKAGE_<包名>=n`。

---

## 四、怎么跑

1. Actions → 左侧 `Build lede 固件` → 右上 `Run workflow`
2. 按下表填：

| 参数 | 默认 | 说明 |
|---|---|---|
| `group_zte` | 开 | ZX279133 三台光猫：F7005MV3 / G7615AV5 / SG350H |
| `group_airoha` | 开 | AN7581 四台 ONU：Nokia XG-040G-MD / HG5382A / HG5585F-CT / HG5585F-CU |
| `group_qualcommax` | 开 | IPQ60XX：京东云 RE-SS-01 |
| `group_x86` | 开 | X86-64 Generic（全驱） |
| `upstream_ref` | 空 | 填分支名或标签钉版本（如 `v23.05`），留空 = master |
| `check_only` | 关 | 只跑到校验就停，不出固件，2~5 分钟 |
| `create_release` | 开 | 编完直接发 Release；关掉只留 artifact |

3. 跑完 Releases 里下固件，或当次运行的 Artifacts 里下（14 天）。

**日常推荐节奏**：先勾 `check_only` 跑一遍（抓包名、设备符号问题），绿了再取消 `check_only` 正式编译。

**耗时参考**：`check_only` 全量 5 分钟左右；正式编译单台 1~1.5 小时，9 台并行约 1.5~2 小时。

---

## 五、管机型：`devices.conf`

六列、空格分隔、`#` 开头是注释：

```
# 分类   任务名              board      subtarget  device                产物目录
zte      zte-f7005mv3        zte        zx279133   zte_f7005mv3          zte/zx279133
```

| 列 | 含义 | 从哪查 |
|---|---|---|
| 1 分类 | 必须是 `zte` / `airoha` / `qualcommax` / `x86` 之一，决定跟着哪个勾选框走 | 固定四个 |
| 2 任务名 | job 名、artifact 名、Release 标签都用它 | 自己起，建议 `<平台>-<机型>` |
| 3 board | 平台目录名 | `target/linux/` 下的目录名 |
| 4 subtarget | 子目标 | `target/linux/<平台>/Makefile` 里的 `SUBTARGETS` |
| 5 device | 设备名 | `target/linux/<平台>/image/<子目标>.mk` 里 `define Device/` 后面那串 |
| 6 产物目录 | `bin/targets/` 下的相对路径 | 一般 `<board>/<subtarget>`，x86 是 `x86/64` |

**加设备**：加一行，提交即可，不用动工作流。
**减设备**：删那一行或整行前面加 `#`。

注意：同一子目标的多台设备必须分多行、分多 job。写进同一个 `.config` 时 `make defconfig`
只会保留最后一台，前面的会被折叠掉——这是踩过的坑。

---

## 六、管插件

### 共用 / 分类 / 单机

- 想所有机型都带 → 写 `plugins.conf`
- 想让某一类机型带 → 写 `plugins-group-<分类>.conf`（zte / airoha / qualcommax / x86）
- 只想某台设备带 → 建 `plugins-<任务名>.conf`，例如 `plugins-x86-64.conf`

叠加顺序 `plugins.conf` → `plugins-group-<分类>.conf` → `plugins-<任务名>.conf`，
与上游的分层对应关系：`DEVICE_TYPE` → `DEFAULT_PACKAGES.<type>` 对应分类层，
设备 `DEVICE_PACKAGES` 由 profile 自动带入（不用写），
`.config` 里的 `CONFIG_TARGET_DEVICE_PACKAGES_*` 对应单机层。

### 上游包集对照（只读）

每次运行都会跑一步「上游包集对照」：从 `tmp/.targetinfo` 取出该机型真实的上游包集
（`Default-Packages` + `Target-Profile-Packages`），与 `baseline/upstream-<任务名>.txt` 比对，
多出或少了就报 `::warning::`（不会让构建失败）。第一次没有基线文件时，日志会打印上游包集，
把它另存为 `baseline/upstream-<任务名>.txt` 就建立了基线；以后上游增删设备包就能在日志里看到。

### 当前基线

`plugins.conf` 里 32 项 = 上游 `include/target.mk` 的 `DEFAULT_PACKAGES.router` 里**还真实存在**的那些。
zte 平台 `DEVICE_TYPE` 是 `basic`，基础集为空，所以不写这份清单，固件里只剩 24 项目标包。

`DEFAULT_PACKAGES.router` 里有 3 个包上游本体已删（`luci-app-design-config`、
`luci-app-accesscontrol`、`luci-app-turboacc`），文件里已注释掉并注明原因，不要直接取消注释。

### 减号关不掉的包

有些包被设备 `DEVICE_PACKAGES` 或别的包 `select` 强行打开，减号无效，校验会给
`::warning:: 插件 'xxx' 想关掉但仍是 =y`。这种情况只能改上层：

- 设备自己的 `DEVICE_PACKAGES` → 需改上游 `boards/community/*.mk`（本仓库不改源码，只能接受）
- 被别的包 select → 把那个"上层包"关掉（例如 `luci-app-nfs` 会强拉 `kmod-fs-nfsd` 一串）

---

## 七、加第三方插件

### 方式一：整仓 feed —— `feeds.extra.conf`

格式同 `feeds.conf.default`，只有 `src-` 开头的行会被采用（`src-git` / `src-git-full` / `src-link`）：

```
src-git kenzok8 https://github.com/kenzok8/openwrt-packages.git
```

追加进 `feeds.conf.default` 后 `feeds update -a && install -a` 自动拉。
注意：**这个文件不接受注释行**，要临时停用整行注释掉，别留裸 `#` 说明行。

### 方式二：单个包 —— `packages.extra.conf`

三列：`包名 仓库地址 [仓库里的包目录]`

```
luci-app-nikki   https://github.com/nikkinikki-org/OpenWrt-nikki.git  luci-app-nikki
nikki            https://github.com/nikkinikki-org/OpenWrt-nikki.git  nikki
mihomo-meta      https://github.com/nikkinikki-org/OpenWrt-nikki.git  mihomo-meta
```

- 同一仓库写多行不会重复 clone，只会复用。
- 拷进 `package/<包名>`，日志里有 `[i] <包名> -> package/<包名> (PKG_NAME=xxx)`。
- **`plugins.conf` 里要写 `PKG_NAME`，不是目录名**。两者不一致时以日志打印的 `PKG_NAME` 为准。
- 想钉版本在 URL 后面加 `@分支` 或 `@标签`。

已经在上游主树 / 默认 feed 里有的包（如 `luci-app-filetransfer`），不需要写进这两个文件。

### 第三方插件的坑

- 对内核版本敏感，lede 升级内核后老插件可能编不过，日志会停在 `package/xxx compile`。
- 只有二进制 ipk、没有 Makefile 的插件塞不进来，装好机再用 opkg/apk 装。
- 一次别加一堆，先加一个 + `check_only` 跑通再继续。

---

## 八、报错对照表

| 日志 | 含义 | 处理 |
|---|---|---|
| `::error::没有勾选任何机型分类` | 4 个分类全没勾 | 至少勾一个 |
| `::error::设备 CONFIG_TARGET_..._DEVICE_xxx 没有进入配置` | 设备名拼错，或该子目标下没这台设备 | 回到 `image/<子目标>.mk` 核对 `define Device/` 名字 |
| `::error::插件 'xxx' 在配置里不存在` | 包名拼错 / 所在 feed 没装 / 外部包 `PKG_NAME` 与写的名字不一致 | 先看该 job 日志里 `[i]` 那行的 `PKG_NAME` |
| `::warning::内核模块 'kmod-xxx' 在这台机型的内核配置里不存在` | 该 target 不生成这个 kmod，上游同样静默跳过 | 一般不用管；要消掉就把它挪到别的机型的 `plugins-*.conf` |
| `::error::插件 'xxx' 存在但被关掉了：依赖没满足` | 依赖缺包，Kconfig 自动关了 | 看 `make defconfig` 之后的 `.config` 找缺哪个依赖 |
| `::warning::插件 'xxx' 想关掉但仍是 =y` | 被 select 强拉，减号无效 | 关掉上层包，或接受 |
| `Package xxx is missing dependencies for the following libraries` + `make: *** world Error 2` | 运行时缺内核模块（典型是 `krb5.ko`、NFS 系） | 关掉触发它的 LuCI 应用，别只减 kmod |
| `make download` 反复失败 | 上游站点抽风 | 重跑；或看日志里具体哪个包，换源/去掉它 |
| `Node.js 20 is deprecated ... actions/checkout@v4` | GitHub 官方提示，与编译无关 | 忽略 |
| 单个 job 350 分钟超时 | 首次全量编译 + 弱机型 | 减少勾选数量分两次编，或加 ccache |

---

## 九、产物

- 路径：`src/bin/targets/<产物目录>/`，只拷这一层的文件（`*-sysupgrade.bin`、`*-factory.bin`、`*.manifest` 等）
- artifact：`<任务名>-<运行号>`，保留 14 天
- Release：`lede-<任务名>-<日期>-<运行号>`，例如 `lede-zte-f7005mv3-20261229-7`
- Release 数量上限：最近 12 个（`cleanup` job 自动删更早的）

换固件前先看 `.manifest`：它是这一版到底装了什么包的权威清单，比对插件增减就用它。

---

## 十、跟上游同步 / 钉版本

- 不 fork 源码，不要 Sync fork：每次运行都重新 clone 上游 `master`，永远编最新代码。
- 想固定在某个发布点：`upstream_ref` 填标签（如 `v23.05`）或分支名。
- 上游改了设备名、删了包，本仓库**不会自动跟着变**，要自己同步改 `devices.conf` 和 `plugins.conf`
  ——`check_only` 就是专门用来提前抓这类变化的。
