#!/usr/bin/env bash

set -e

# 所有构建路径以脚本所在仓库为锚，不依赖调用目录。
REPO_ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
BASE_PATH="$REPO_ROOT/wrt_core"

Dev=$1
Build_Mod=$2

SUPPORTED_DEVS=()

# 只有 compilecfg 与 deconfig 同名成对存在的设备才可构建。
collect_supported_devs() {
    local ini_file
    local dev_key
    local IFS

    SUPPORTED_DEVS=()

    for ini_file in "$BASE_PATH"/compilecfg/*.ini; do
        [[ -f "$ini_file" ]] || continue

        dev_key=$(basename "$ini_file" .ini)
        if [[ -f "$BASE_PATH/deconfig/$dev_key.config" ]]; then
            SUPPORTED_DEVS+=("$dev_key")
        fi
    done

    if [[ ${#SUPPORTED_DEVS[@]} -eq 0 ]]; then
        return
    fi

    IFS=$'\n' SUPPORTED_DEVS=($(printf '%s\n' "${SUPPORTED_DEVS[@]}" | LC_ALL=C sort))
}

print_usage() {
    echo "Usage: $0 <device> [debug|container|container_debug|config_preview]"
    echo "       $0"
}

print_supported_devs() {
    local index

    echo "Supported devices:"
    for ((index = 0; index < ${#SUPPORTED_DEVS[@]}; index++)); do
        printf "  %d) %s\n" "$((index + 1))" "${SUPPORTED_DEVS[index]}"
    done
}

prompt_select_dev() {
    local input
    local selected_index

    while true; do
        print_supported_devs
        printf "Select device by number (q to quit): "

        if ! read -r input; then
            echo
            echo "Cancelled."
            exit 1
        fi

        if [[ "$input" =~ ^[[:space:]]*[qQ][[:space:]]*$ ]]; then
            echo "Cancelled."
            exit 1
        fi

        if [[ "$input" =~ ^[[:space:]]*([0-9]+)[[:space:]]*$ ]]; then
            selected_index=${BASH_REMATCH[1]}
            if ((selected_index >= 1 && selected_index <= ${#SUPPORTED_DEVS[@]})); then
                Dev=${SUPPORTED_DEVS[selected_index - 1]}
                return
            fi
        fi

        echo "Invalid selection. Please enter a number between 1 and ${#SUPPORTED_DEVS[@]}."
    done
}

prompt_select_build_mode() {
    local input

    while true; do
        echo "Build mode:"
        echo "  1) normal"
        echo "  2) debug"
        echo "  3) container"
        echo "  4) container_debug"
        echo "  5) config_preview"
        printf "Select build mode (1-5, q to quit): "

        if ! read -r input; then
            echo
            echo "Cancelled."
            exit 1
        fi

        if [[ "$input" =~ ^[[:space:]]*[qQ][[:space:]]*$ ]]; then
            echo "Cancelled."
            exit 1
        fi

        if [[ "$input" =~ ^[[:space:]]*1[[:space:]]*$ ]]; then
            Build_Mod=""
            return
        fi

        if [[ "$input" =~ ^[[:space:]]*2[[:space:]]*$ ]]; then
            Build_Mod="debug"
            return
        fi

        if [[ "$input" =~ ^[[:space:]]*3[[:space:]]*$ ]]; then
            Build_Mod="container"
            return
        fi

        if [[ "$input" =~ ^[[:space:]]*4[[:space:]]*$ ]]; then
            Build_Mod="container_debug"
            return
        fi

        if [[ "$input" =~ ^[[:space:]]*5[[:space:]]*$ ]]; then
            Build_Mod="config_preview"
            return
        fi

        echo "Invalid selection. Please enter 1, 2, 3, 4, or 5."
    done
}

is_interactive_terminal() {
    [[ -t 0 && -t 1 ]]
}

validate_build_mode() {
    case "$Build_Mod" in
        ""|debug|container|container_debug|config_preview)
            return 0
            ;;
        *)
            echo "Error: unsupported build mode: $Build_Mod" >&2
            print_usage >&2
            exit 1
            ;;
    esac
}

if [[ $# -eq 0 ]]; then
    collect_supported_devs

    if [[ ${#SUPPORTED_DEVS[@]} -eq 0 ]]; then
        echo "Error: no supported devices found."
        exit 1
    fi

    if ! is_interactive_terminal; then
        print_usage
        print_supported_devs
        exit 1
    fi

    prompt_select_dev

    if [[ -z $Build_Mod ]]; then
        prompt_select_build_mode
    fi
fi

CONFIG_FILE="$BASE_PATH/deconfig/$Dev.config"
INI_FILE="$BASE_PATH/compilecfg/$Dev.ini"

if [[ ! -f $CONFIG_FILE ]]; then
    echo "Config not found: $CONFIG_FILE"
    exit 1
fi

if [[ ! -f $INI_FILE ]]; then
    echo "INI file not found: $INI_FILE"
    exit 1
fi

validate_build_mode

BASE_CONFIG_FILE="$BASE_PATH/deconfig/common/compile_base.config"
CONFIG_FRAGMENT_DIR="$BASE_PATH/deconfig/fragments"
DEFAULT_CONFIG_FRAGMENTS=()
ADD_CONFIG_FRAGMENT_LIST=()
REMOVE_CONFIG_FRAGMENT_LIST=()
EFFECTIVE_CONFIG_FRAGMENTS=()

source "$BASE_PATH/modules/lib/common.sh"
source "$BASE_PATH/modules/config.sh"
source "$BASE_PATH/modules/container_build.sh"
source "$BASE_PATH/modules/post_config_fixes.sh"
if [[ ! -f "$BASE_CONFIG_FILE" ]]; then
    echo "Base config not found: $BASE_CONFIG_FILE" >&2
    exit 1
fi

if [[ $Build_Mod == "container" ]]; then
    run_container_build ""
    exit 0
fi

if [[ $Build_Mod == "container_debug" ]]; then
    run_container_build "debug"
    exit 0
fi

# 读取设备元信息，确定上游源码和构建目录。
REPO_URL=$(read_ini_by_key "REPO_URL")
REPO_BRANCH=$(read_ini_by_key "REPO_BRANCH")
REPO_BRANCH=${REPO_BRANCH:-main}
BUILD_DIR=$(read_ini_by_key "BUILD_DIR")
COMMIT_HASH=$(read_ini_by_key "COMMIT_HASH")
COMMIT_HASH=${COMMIT_HASH:-none}

resolve_config_fragments

if [[ $Build_Mod == "config_preview" ]]; then
    print_config_preview
    exit 0
fi

if [[ -d "$REPO_ROOT/action_build" ]]; then
    # GitHub Actions 使用 action_build 作为固定构建目录。
    BUILD_DIR="action_build"
fi
if [[ -z "$BUILD_DIR" ]]; then
    echo "BUILD_DIR is not configured in $INI_FILE" >&2
    exit 1
fi
BUILD_ROOT="$BUILD_DIR"
[[ "$BUILD_ROOT" == /* ]] || BUILD_ROOT="$REPO_ROOT/$BUILD_ROOT"

"$BASE_PATH/update.sh" "$REPO_URL" "$REPO_BRANCH" "$BUILD_ROOT" "$COMMIT_HASH"

apply_config
print_config_fragment_summary
remove_uhttpd_dependency

cd "$BUILD_ROOT"
make defconfig

sync_x86_64_distfeeds

if [[ $Build_Mod == "debug" ]]; then
    exit 0
fi

TARGET_DIR="$BUILD_ROOT/bin/targets"
if [[ -d $TARGET_DIR ]]; then
    find "$TARGET_DIR" -type f \( -name "*.bin" -o -name "*.manifest" -o -name "*efi.img.gz" -o -name "*.itb" -o -name "*.fip" -o -name "*.ubi" -o -name "*rootfs.tar.gz" \) -exec rm -f {} +
fi

make download -j$(($(nproc) * 2))
# 失败时把最近修改的包编译日志打出来，并写成 GitHub annotation，
# 否则并行构建只留一句 "xyz failed to build"，看不到真正的报错。
dump_build_failure() {
    echo "===== 构建失败，导出失败的包日志 ====="
    # 先无条件把 logs 的结构打出来，避免再靠猜层级（前几次就栽在通配符层级上）
    echo "----- logs 目录结构（前 40 行）-----"
    find "$( [ -d logs ] && echo logs || echo "$BUILD_ROOT/logs" )" -type f 2>/dev/null | head -40
    local f n=0 errline
    # 注意：调用时当前目录已经在构建树里（前面 cd 过），$BUILD_ROOT 是绝对路径，
    # 直接用相对路径拼接会找不到任何日志。
    local L="logs"
    [ -d "$L" ] || L="$BUILD_ROOT/logs"
    [ -d "$L" ] || L="$(pwd)/logs"
    echo "日志目录: $L"
    # 不限定文件名、不预先要求含 error：打包/安装阶段的失败常常只在 install.txt 里，
    # 且报错文案不一定是 "error:"。直接按修改时间取最新的几个日志文件。
    for f in $(ls -t "$L"/package/*/*/*.txt 2>/dev/null | head -3); do
        n=$((n + 1))
        echo "----- $f -----"
        tail -n 40 "$f"
        errline=$(grep -m1 -iE "error|failed|cannot|No such" "$f" 2>/dev/null | cut -c1-200)
        [ -n "$errline" ] && echo "::error file=$f::$errline"
    done
    # 再补一次：所有含 error 的 compile.txt（可能不是最新的那几个）
    for f in $(ls -t "$L"/package/*/*/compile.txt 2>/dev/null | head -20); do
        if grep -qiE "error:|fatal error|Error [0-9]+" "$f" 2>/dev/null; then
            echo "----- $f -----"
            tail -n 30 "$f"
            errline=$(grep -m1 -iE "error:|fatal error|Error [0-9]+" "$f" | cut -c1-200)
            [ -n "$errline" ] && echo "::error file=$f::$errline"
            n=$((n + 1))
            [ "$n" -ge 4 ] && break
        fi
    done
    [ "$n" -eq 0 ] && echo "（logs/ 下没有任何 txt 日志可导出）"
    echo "===== 日志导出结束 ====="
}

if ! make -j$(($(nproc) + 1)); then
    # 不再 make -j1 V=s 全量复现：那会把编译量翻倍，容易把 runner 磁盘撑满导致
    # 日志被截断、什么线索都拿不到。直接从 logs/ 里挑出失败的包日志。
    dump_build_failure
    exit 2
fi


FIRMWARE_DIR="$BASE_PATH/../firmware"
\rm -rf "$FIRMWARE_DIR"
mkdir -p "$FIRMWARE_DIR"
find "$TARGET_DIR" -type f \( -name "*.bin" -o -name "*.manifest" -o -name "*efi.img.gz" -o -name "*.itb" -o -name "*.fip" -o -name "*.ubi" -o -name "*rootfs.tar.gz" \) -exec cp -f {} "$FIRMWARE_DIR/" \;
\rm -f "$BASE_PATH/../firmware/Packages.manifest" 2>/dev/null

# 提取并打包 kmod 软件源
echo ">>> Checking for extract_kmod_repo.sh at $BASE_PATH/extract_kmod_repo.sh"
if [ -f "$BASE_PATH/extract_kmod_repo.sh" ]; then
    echo ">>> Script found, executing..."
    chmod +x "$BASE_PATH/extract_kmod_repo.sh"
    "$BASE_PATH/extract_kmod_repo.sh" "$BUILD_ROOT"
else
    echo ">>> Script NOT found, skipping kmod packaging"
fi

# 复制 kmod 压缩包到 firmware 目录，便于发布
find "$BUILD_ROOT/bin/targets/qualcommax/ipq60xx" -name "kmod-repo-*.tar.gz" -exec cp {} "$FIRMWARE_DIR/" \;

if [[ -d action_build ]]; then
    make clean
fi
