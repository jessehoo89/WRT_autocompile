# 刷机通道（很重要，用错必砖）

| 通道 | 只接受 | 怎么进 |
|:--|:--|:--|
| U-Boot 网页 | `.ubi`（factory / nand-factory） | 断电，按住 RESET 上电，网线接 **LAN 口**，电脑设 `192.168.1.2/24`，访问 `http://192.168.1.1` |
| LuCI | `.bin`（sysupgrade） | 系统内「系统 → 备份/刷写固件」 |

- **`factory.ubi` 只能在 U-Boot 网页里刷**，在 LuCI 里上传会写坏分区导致无法启动（此时只能靠 U-Boot 救回来）。
- **`sysupgrade.bin` 只能在 LuCI / `sysupgrade -n` 里用**，在 U-Boot 里上传无效。
- ipq60xx 两条限制：紧挨 RESET 的 WAN 口进不去 U-Boot 网页；原机 256MB 内存时 U-Boot 上传上限约 95MB。
- 小分区镜像可以刷进大分区（UBI 首次启动会自动扩容 `rootfs_data`），**大分区镜像刷进小分区必砖**。

# 特色说明

## 本仓库带_kmod后缀的编译选项（如：zn_m2_immwrt_nowifi_kmod），在编译固件时将全量编译kmod并打包发布，方便使用者自建kmod软件源，避免部分有kmod依赖的软件无法安装的问题

# 编译指南

## 1. 环境准备

首先安装 Linux 系统，推荐 Ubuntu LTS。

## 2. 安装编译依赖

```bash
sudo apt -y update
sudo apt -y full-upgrade
sudo apt install -y dos2unix libfuse-dev
sudo bash -c 'bash <(curl -sL https://build-scripts.immortalwrt.org/init_build_environment.sh)'
```

## 3. 使用步骤

1.  克隆仓库：
    ```bash
    git clone https://github.com/jessehoo89/WRT_autocompile.git
    ```
2.  进入目录：
    ```bash
    cd WRT_autocompile
    ```

## 4. 编译固件

使用 `./build.sh` 脚本进行编译，支持以下设备：

### 京东云

*   **雅典娜(02)、亚瑟(01)、太乙(07)、AX5(JDC版)**:
    ```bash
    ./build.sh jdcloud_ipq60xx_immwrt
    ./build.sh jdcloud_ipq60xx_libwrt
    ./build.sh jdcloud_ipq60xx_libwrt_kmod
    ```
*   **百里**:
    ```bash
    ./build.sh jdcloud_ax6000_immwrt
    ```

### 阿里云

*   **AP8220**:
    ```bash
    ./build.sh aliyun_ap8220_immwrt
    ```

### 领势

*   **MX4200v1、MX4200v2、MX4300**:
    ```bash
    ./build.sh linksys_mx4x00_immwrt
    ```

### 奇虎

*   **360v6**:
    ```bash
    ./build.sh qihoo_360v6_immwrt
    ```

### 红米

*   **AX5**:
    ```bash
    ./build.sh redmi_ax5_immwrt
    ```
*   **AX6**:
    ```bash
    ./build.sh redmi_ax6_immwrt
    ```
*   **AX6000**:
    ```bash
    ./build.sh redmi_ax6000_immwrt21
    ```

### CMCC （中国移动）

*   **RAX3000M**:
    ```bash
    ./build.sh cmcc_rax3000m_immwrt
    ```

### 斐讯

*   **N1**:
    ```bash
    ./build.sh n1_immwrt
    ```

### 兆能

*   **M2**:
    ```bash
    ./build.sh zn_m2_immwrt_nowifi_kmod
    ./build.sh zn_m2_libwrt
    ```

### Gemtek

*   **W1701K**:
    ```bash
    ./build.sh gemtek_w1701k_immwrt
    ```

### 其他

*   **X64**:
    ```bash
    ./build.sh x64_immwrt
    ```

---

## nowifi 专用编译选项（禁用全量无线）

**适用于高通 NSS 设备（ipq60xx/ipq807x）**，编译完全不含无线功能的固件。

### 命名规则

设备名中包含 `nowifi` 为命名约定，实际行为由 ini 的 `CONFIG_FRAGMENTS` 决定，如：
- `zn_m2_immwrt_nowifi_kmod` ✓
- `jdcloud_ipq60xx_immwrt_nowifi_kmod` ✓ (示例，需先创建对应配置)

### 工作原理

配置片段由 `compilecfg/*.ini` 的 `CONFIG_FRAGMENTS` 显式声明，`build.sh` 不再按设备名猜测：

- ✅ **nowifi 设备** → `CONFIG_FRAGMENTS=nss-wifi-off,docker_deps,proxy`
  - `nss-wifi-off.config` 保留 NSS 核心驱动（NSS offload、驱动加速等）
  - 全量禁用无线（8层覆盖：内核子系统 → NSS卸载 → ath驱动 → 固件 → 用户态工具 → 脚本 → ucode → LuCI界面）
- ❌ **普通设备** → 声明 `nss` 或 `nssppe`，无线功能不受影响

### 创建新的 nowifi 编译选项

1. 在 `wrt_core/compilecfg/` 创建 `{device}_nowifi_{variant}.ini`，写入 `CONFIG_FRAGMENTS=nss-wifi-off,docker_deps,proxy`
2. 在 `wrt_core/deconfig/` 创建 `{device}_nowifi_{variant}.config`
3. 执行 `./build.sh <设备名> config_preview` 核对片段装配顺序

> **注意：** 片段文件位于 `wrt_core/deconfig/fragments/`，`nss-wifi-off.config` 目前仅适用于高通 NSS 平台设备。非 NSS 设备的 nowifi 选项需自行配置无线禁用。

## 8. kmod包编译（ALL_KMODS 全量编译）

本仓库特色——**编译时设置 `CONFIG_ALL_KMODS=y`，全量编译目标平台的所有内核模块（kmod），并自动生成软件源索引及签名密钥，最终打包为可供用户直接下载的 kmod 软件源。**

### 适用目标

以下两个编译选项在固件构建的同时，会全量编译所有 kmod 并打包发布：

| 目标 | 说明 |
|:-----|:------|
| `jdcloud_ipq60xx_libwrt_kmod` | 京东云 IPQ60xx 系列（libWRT），全量 kmod + kmod 软件源 |
| `zn_m2_immwrt_nowifi_kmod` | 兆能 M2（immwrt，不含 WiFi），全量 kmod + kmod 软件源 |

```bash
./build.sh jdcloud_ipq60xx_libwrt_kmod
./build.sh zn_m2_immwrt_nowifi_kmod
```

### 产物说明

编译完成后，产物目录中包含：

- **固件**（`firmware/`）：设备固件
- **kmod 包集合**（`firmware/kmod_packages/`）：全量编译的 `.ipk` 内核模块包
- **软件源索引**（`Packaging`, `Packages.gz`）：opkg 软件源标准索引
- **签名密钥**：用于 opkg 签名验证

### 使用方法

将 `firmware/kmod_packages/` 目录部署到 HTTP 服务器上，即可作为自定义 kmod 软件源供刷入对应固件的设备使用。

> **💡 自建 kmod 软件源详细教程：** [https://www.right.com.cn/forum/forum.php?mod=viewthread&tid=8456143](https://www.right.com.cn/forum/forum.php?mod=viewthread&tid=8456143)
### 构建模式
```bash
./build.sh <设备配置名> [debug|container|container_debug|config_preview]
```

构建模式说明：

| 模式 | 命令示例 | 说明 |
| --- | --- | --- |
| 默认 | `./build.sh x64_immwrt` | 拉取源码、应用配置、下载依赖并完整编译固件。 |
| `debug` | `./build.sh x64_immwrt debug` | 执行到 `make defconfig` 后停止，用于检查配置，不产出固件。 |
| `container` | `./build.sh x64_immwrt container` | 使用 Docker 容器执行完整构建，减少本机环境差异。 |
| `container_debug` | `./build.sh x64_immwrt container_debug` | 在 Docker 容器中执行 debug 流程并进入交互 shell。 |
| `config_preview` | `./build.sh x64_immwrt config_preview` | 只预览配置片段组合，不拉取源码、不写构建目录。 |

可通过环境变量临时追加或移除配置片段：

```bash
ADD_CONFIG_FRAGMENTS=docker_deps ./build.sh gemtek_w1701k_immwrt config_preview
REMOVE_CONFIG_FRAGMENTS=proxy ./build.sh x64_immwrt config_preview
```

GitHub Actions 的手动构建也提供 `add_fragments` 与 `remove_fragments` 输入项，语义与上述环境变量一致。

编译完成后，脚本会从 `<BUILD_DIR>/bin/targets/` 收集固件文件到仓库根目录的 `firmware/`。每次完整构建前会清理旧的目标固件文件，`firmware/Packages.manifest` 会被移除。

## 5. 支持设备

设备配置名来自 `wrt_core/compilecfg/` 和 `wrt_core/deconfig/` 中同名文件。当前支持：

| 厂商 / 平台 | 设备 | 配置名 |
| --- | --- | --- |
| 京东云 | 雅典娜(02)、亚瑟(01)、太乙(07)、AX5(JDC版) | `jdcloud_ipq60xx_immwrt` |
| 京东云 | 雅典娜(02)、亚瑟(01)、太乙(07)、AX5(JDC版) - LiBwrt | `jdcloud_ipq60xx_libwrt` |
| 京东云 | 百里 / AX6000 | `jdcloud_ax6000_immwrt` |
| 阿里云 | AP8220 | `aliyun_ap8220_immwrt` |
| 阿里云 | AP8220 - LiBwrt | `aliyun_ap8220_libwrt` |
| Linksys | MX4200v1、MX4200v2、MX4300 | `linksys_mx4x00_libwrt` |
| Link | NN6000v2 | `link_nn6000v2_immwrt` |
| 奇虎 | 360v6 | `qihoo_360v6_immwrt` |
| 红米 | AX5 | `redmi_ax5_immwrt` |
| 红米 | AX6 | `redmi_ax6_immwrt` |
| 红米 | AX6 - LiBwrt | `redmi_ax6_libwrt` |
| CMCC（中国移动） | RAX3000M | `cmcc_rax3000m_immwrt` |
| Cudy | TR3000 | `cudy_tr3000_immwrt` |
| 斐讯 | N1 | `n1_immwrt` |
| 兆能 | M2 | `zn_m2_immwrt` |
| 兆能 | M2 - LiBwrt | `zn_m2_libwrt` |
| Gemtek | W1701K | `gemtek_w1701k_immwrt` |
| SuperGateway | S20M | `supergateway_s20m_immwrt` |
| Nokia | XG-040G-MD UBI | `nokia_040g_immwrt` |
| x86 | X64 | `x64_immwrt` |

示例：

```bash
./build.sh jdcloud_ipq60xx_immwrt
./build.sh aliyun_ap8220_libwrt
./build.sh redmi_ax6_libwrt container
```

## 6. 配置来源

每个设备由两类文件共同定义：

- `wrt_core/compilecfg/<设备配置名>.ini`：定义源码仓库、分支、构建目录、默认配置片段、可选提交哈希和容器 SDK 镜像。
- `wrt_core/deconfig/<设备配置名>.config`：定义 OpenWrt 目标平台、设备和软件包配置。

不同设备会使用不同上游源码，例如 `VIKINGYFY/immortalwrt`、`immortalwrt/immortalwrt`、`LiBwrt/openwrt-6.x`、`padavanonly/immortalwrt-mt798x` 或本仓库维护的特定分支。`BUILD_TARGET_SDK` 未配置时，容器构建默认使用 `immortalwrt/sdk:openwrt-25.12`。

构建时会按顺序组合配置：

1. 设备专用 `.config`
2. `wrt_core/deconfig/common/compile_base.config`
3. `wrt_core/deconfig/fragments/<name>.config` 中的有效配置片段

默认片段由 `compilecfg/*.ini` 的 `CONFIG_FRAGMENTS` 指定：

- 所有设备默认包含 `proxy`。
- IPQ60xx / IPQ807x 设备默认额外包含 `nss`。
- 只有已显式选择 Dockerman 或明确适合运行 Docker 的设备默认包含 `docker_deps`，用于预置手动安装 Docker 所需的运行依赖，避免 NAND 空间紧张或无 USB 设备被默认加入 Docker 依赖。

`ADD_CONFIG_FRAGMENTS` 会在默认片段后追加，`REMOVE_CONFIG_FRAGMENTS` 会从最终片段中移除对应配置片段。移除只表示“不追加这个 fragment”，不会反向修改设备 `.config` 或 `compile_base.config` 中已经写明的配置。

## 7. 三方插件

三方插件主要通过 feeds 机制加入，其中 small-package 源自：

```text
https://github.com/kenzok8/small-package.git
```

HomeProxy、AdGuardHome LuCI 和 TCPing 直接从各自指定仓库同步，不再先取 small-package 再覆盖。HomeProxy 和 AdGuardHome 保留浅克隆 Git 元数据，供 LuCI 生成版本；CUPS 依赖修正在最终 feeds 索引更新前完成。

相关增删和同步逻辑位于 `wrt_core/update.sh` 编排的 `wrt_core/modules/` 静态阶段。配置片段只选择 Kconfig，不负责 clone 仓库、修改 feeds 或安装 feeds。

## 8. 项目结构说明

- `build.sh`：主编译入口，负责设备选择、模式选择、配置组合、容器构建和固件收集。
- `firmware/`：完整构建后的固件输出目录，由脚本自动创建和刷新。
- `wrt_core/build_container.sh`：容器内构建入口。
- `wrt_core/update.sh`：源码更新、feeds 调整、软件包同步和补丁应用主流程。
- `wrt_core/ci/`：GitHub Actions 环境初始化与预克隆入口。
- `wrt_core/compilecfg/`：设备构建元信息 `.ini`。
- `wrt_core/deconfig/`：设备配置；`common/` 保存共享基础配置。
- `wrt_core/deconfig/fragments/`：可组合配置片段。
- `wrt_core/modules/`：按源码同步、目标平台、feed 包、LuCI、服务和 Netfilter 分类的函数模块；`lib/` 提供共享辅助函数。`update.sh` 保持显式阶段顺序，配置钩子分别在 `make defconfig` 前后执行。
- `wrt_core/patches/`：应用到上游源码的补丁文件。
- `wrt_core/files/`：运行时文件，分为 `uci-defaults/`、`init.d/`、`sbin/`、`pbr/` 和 `misc/`。
- `wrt_core/assets/`：保留离线可用性的 Lucky 二进制归档。

`x64_immwrt` 使用 `imm-x64/`，`zn_m2_libwrt` 使用 `libwrt/`。已有旧构建目录不会自动迁移或删除；启用新目录后会重新准备源码。

## 9. OAF（应用过滤）功能使用说明

当前固件默认禁用 OAF（应用过滤）功能，目的是规避 OAF 驱动可能对网络栈产生的影响。需要使用 OAF 的用户，请确认能够接受启用后的潜在影响。

新版本更新后，首次启用 OAF 需要进入命令行模式（SSH 或串口）执行：

```sh
cd /etc/init.d/
./appfilter start
uci set fwx.record.enable=1
uci commit fwx
./appfilter start
```

命令执行完成后，OAF 即完成首次初始化并启动。
