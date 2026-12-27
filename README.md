# lede-build —— 只放配置的 lede 云编译仓库

不含任何源码。每次运行 Actions 时现拉 [`coolsnowwolf/lede`](https://github.com/coolsnowwolf/lede)，
套用本仓库的配置编译，产物发到 Release。上游怎么改都不用你 merge、不用解决冲突。

## 现在的机型

| 矩阵名 | 源码位置 | 设备 | 配置文件 |
|---|---|---|---|
| `zte-zx279133` | `target/linux/zte` → 子目标 `zx279133` | ZTE ZXHN F7005MV3、ZTE ZXHN G7615AV5、STAR SG350H | `configs/zte-zx279133.config` |
| `an7581` | `target/linux/airoha` → 子目标 `an7581` | Nokia XG-040G-MD (UBI)、烽火 HG5382A、烽火 HG5585F-CT、烽火 HG5585F-CU | `configs/airoha-an7581.config` |
| `ipq60xx` | `target/linux/qualcommax` → 子目标 `ipq60xx` | 京东云 RE-SS-01 | `configs/qualcommax-ipq60xx.config` |
| `x86-64` | `target/linux/x86` → 子目标 `64` | Generic（全驱） | `configs/x86-64.config` |

每个矩阵任务只编自己那一个子目标，四个任务并行跑，互不干扰；没勾的机型完全不参与编译，
所以"机型精简"不需要删任何源码目录。

## 日常三种操作

**1. 加插件** —— 改 `plugins.conf`，加一行包名：

```
luci-app-filetransfer
```

**2. 删插件** —— 同样在 `plugins.conf`，包名前加减号：

```
-luci-app-watchcat
```

被设备 `DEVICE_PACKAGES` 强行选中的包删不掉，只会给一条 `::warning::`，这时要改 `configs/*.config` 里
对应设备那一行（或用 `=n` 覆盖具体符号）。

**3. 换设备 / 加减设备** —— 改 `configs/` 里对应的 `.config`：

```
CONFIG_TARGET_airoha_an7581_DEVICE_fiberhome_hg5382a=y      # 要
CONFIG_TARGET_airoha_an7581_DEVICE_fiberhome_hg5585f-cu=n   # 不要
```

设备名就是 `target/linux/<平台>/image/<子目标>.mk` 里 `define Device/` 后面那串。
同一子目标的多台设备写在同一个 `.config` 里，一次编译出多个固件，不用开多个 job。

## 分机型覆盖（可选）

只想给某一台设备加插件时，在 `configs/` 旁建 `plugins-<矩阵名>.conf`（如 `plugins-x86-64.conf`），
内容格式与 `plugins.conf` 相同。工作流会先应用 `plugins.conf`，再应用该文件。
需要时告诉我加上这一步即可。

## 保持跟上游同步

不需要 Sync fork，也不建议 fork 源码。上游 `master` 每天有提交，本仓库每次运行都会重新 clone 最新
`master`，所以**你永远是编最新代码**。想钉住某个版本，运行 Actions 时在 `upstream_ref` 填分支名或标签
（如 `v23.05`），留空就是 `master`。

## 怎么跑

1. `Actions` → `Build lede Firmware` → `Run workflow`
2. 勾机型（默认三个全勾）、需要时勾 `check_only`
3. 跑完在 `Releases` 里下固件，或从当次运行的 Artifacts 下（保留 14 天）

`check_only` 只做「拉源码 → 装 feeds → 写配置 → make defconfig → 校验每个包名是否真的进了配置」，
3~5 分钟，用来在正式编译前抓包名拼错、feed 没装、依赖被关掉这三类问题。

## 其他文件

- `feeds.extra.conf` —— 追加额外 feed（如 `kenzok8/openwrt-packages`），格式同 `feeds.conf.default`
- `files/` —— （可选）放要覆盖进固件根目录的文件，如 `files/etc/uci-defaults/99-my-setup`
