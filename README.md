# lede-build —— 只放配置的 lede 云编译仓库

不含任何源码。每次运行 Actions 时现拉 [`coolsnowwolf/lede`](https://github.com/coolsnowwolf/lede)，
套用本仓库的配置编译，产物发到 Release。上游怎么改都不用你 merge、不用解决冲突。

## 四个工作流，各管一类机型

| 工作流 | 源码位置 | 设备 | 配置文件 |
|---|---|---|---|
| `build-zte.yml` | `target/linux/zte` → 子目标 `zx279133` | ZTE ZXHN F7005MV3、ZTE ZXHN G7615AV5、STAR SG350H | `configs/zte-zx279133-*.config` |
| `build-airoha.yml` | `target/linux/airoha` → 子目标 `an7581` | Nokia XG-040G-MD (UBI)、烽火 HG5382A、烽火 HG5585F-CT、烽火 HG5585F-CU | `configs/airoha-an7581-*.config` |
| `build-qualcommax.yml` | `target/linux/qualcommax` → 子目标 `ipq60xx` | 京东云 RE-SS-01 | `configs/qualcommax-ipq60xx.config` |
| `build-x86.yml` | `target/linux/x86` → 子目标 `64` | Generic（全驱） | `configs/x86-64.config` |

**一台设备一份 config、一个 job**。不能把同一子目标的多台设备写进同一个 `.config`——`make defconfig`
只会保留最后一台，前面的会被折叠掉。所以设备数与 `configs/` 里的文件数是一一对应的。

每个工作流只编自己那一个子目标，互不干扰；没勾的机型完全不参与编译，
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

被设备 `DEVICE_PACKAGES` 强行选中的包删不掉，只会给一条 `::warning::`，这时要改 `configs/*.config`
里对应设备那一行（或用 `=n` 覆盖具体符号）。

**3. 换设备 / 加减设备** —— 两种做法：

- 只换同一子目标里的设备型号：复制一份 `configs/` 里的 `.config`，改其中 `..._DEVICE_<设备名>=y` 那一行，
  再在对应工作流的 `matrix.include` 里加一条（`key` 随便起，`cfg` 指向新文件）。
- 减设备：把工作流 `matrix.include` 里那条删掉即可（对应 config 留着不影响别的设备）。

设备名就是 `target/linux/<平台>/image/<子目标>.mk` 里 `define Device/` 后面那串，
前面加 `CONFIG_TARGET_<平台>_<子目标>_DEVICE_` 就是符号名。

## 分机型覆盖（可选）

只想给某一台设备加插件时，在仓库根建 `plugins-<matrix.key>.conf`（如 `plugins-x86-64.conf`），
内容格式与 `plugins.conf` 相同。工作流会先应用 `plugins.conf`，再应用该文件。

## 保持跟上游同步

不需要 Sync fork，也不建议 fork 源码。上游 `master` 每天有提交，本仓库每次运行都会重新 clone 最新
`master`，所以**你永远是编最新代码**。想钉住某个版本，运行 Actions 时在 `upstream_ref` 填分支名或标签
（如 `v23.05`），留空就是 `master`。

## 怎么跑

1. `Actions` → 左侧选一个工作流（如 `Build zte ZX279133`）→ `Run workflow`
2. 需要时勾 `check_only`（只校验不编译）
3. 跑完在 `Releases` 里下固件，或从当次运行的 Artifacts 下（保留 14 天）

`check_only` 只做「拉源码 → 装 feeds → 写配置 → make defconfig → 校验每个包名与设备符号是否真的进了配置」，
2~3 分钟，用来在正式编译前抓包名拼错、feed 没装、设备符号不存在这三类问题。

## 其他文件

- `feeds.extra.conf` —— 追加额外 feed（如 `kenzok8/openwrt-packages`），格式同 `feeds.conf.default`
- `files/` —— （可选）放要覆盖进固件根目录的文件，如 `files/etc/uci-defaults/99-my-setup`
