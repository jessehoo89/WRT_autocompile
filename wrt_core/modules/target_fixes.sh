#!/usr/bin/env bash
# 目标平台与基础系统修正。

remove_tweaked_packages() {
    local target_mk="$BUILD_DIR/include/target.mk"
    if [ -f "$target_mk" ]; then
        if grep -q "^DEFAULT_PACKAGES += \$(DEFAULT_PACKAGES.tweak)" "$target_mk"; then
            sed -i 's/DEFAULT_PACKAGES += $(DEFAULT_PACKAGES.tweak)/# DEFAULT_PACKAGES += $(DEFAULT_PACKAGES.tweak)/g' "$target_mk"
        fi
    fi
}

change_dnsmasq2full() {
    if ! grep -q "dnsmasq-full" "$BUILD_DIR/include/target.mk"; then
        sed -i 's/dnsmasq/dnsmasq-full/g' "$BUILD_DIR/include/target.mk"
    fi
}

fix_mk_def_depends() {
    sed -i 's/libustream-mbedtls/libustream-openssl/g' $BUILD_DIR/include/target.mk 2>/dev/null
    if [ -f $BUILD_DIR/target/linux/qualcommax/Makefile ]; then
        sed -i 's/wpad-openssl/wpad-mesh-openssl/g' $BUILD_DIR/target/linux/qualcommax/Makefile
    fi
}

fix_kconfig_recursive_dependency() {
    local file="$BUILD_DIR/scripts/package-metadata.pl"
    if [ -f "$file" ]; then
        sed -i 's/<PACKAGE_\$pkgname/!=y/g' "$file"
        echo "已修复 package-metadata.pl 的 Kconfig 递归依赖生成逻辑。"
    fi
}

update_default_lan_addr() {
    local CFG_PATH="$BUILD_DIR/package/base-files/files/bin/config_generate"
    if [ -f $CFG_PATH ]; then
        sed -i 's/192\.168\.[0-9]*\.[0-9]*/'$LAN_ADDR'/g' $CFG_PATH
    fi
}

drop_pkg() {
    local file="$1" pkg="$2"
    [ -f "$file" ] || return 0
    sed -i -E "s/(^|[[:space:]])${pkg}([[:space:]]|$)/\1\2/g" "$file"
    # 摘完若整行只剩一个续行反斜杠，直接删掉该行（上一行反斜杠仍续到下一行，语义不变）
    sed -i -E '/^[[:space:]]*\\[[:space:]]*$/d' "$file"
}

remove_something_nss_kmod() {
    local ipq_mk_path="$BUILD_DIR/target/linux/qualcommax/Makefile"
    local target_mks=("$BUILD_DIR/target/linux/qualcommax/ipq60xx/target.mk" "$BUILD_DIR/target/linux/qualcommax/ipq807x/target.mk")

    for target_mk in "${target_mks[@]}"; do
        if [ -f "$target_mk" ]; then
            sed -i 's/kmod-qca-nss-crypto//g' "$target_mk"
        fi
    done

    if [ -f "$ipq_mk_path" ]; then
        # 逐个整词摘除，不再整行删除（见 drop_pkg 注释）
        drop_pkg "$ipq_mk_path" kmod-qca-nss-drv-eogremgr
        drop_pkg "$ipq_mk_path" kmod-qca-nss-drv-gre
        drop_pkg "$ipq_mk_path" kmod-qca-nss-drv-map-t
        drop_pkg "$ipq_mk_path" kmod-qca-nss-drv-match
        drop_pkg "$ipq_mk_path" kmod-qca-nss-drv-mirror
        drop_pkg "$ipq_mk_path" kmod-qca-nss-drv-tun6rd
        drop_pkg "$ipq_mk_path" kmod-qca-nss-drv-tunipip6
        drop_pkg "$ipq_mk_path" kmod-qca-nss-drv-vxlanmgr
        drop_pkg "$ipq_mk_path" kmod-qca-nss-drv-wifi-meshmgr
        drop_pkg "$ipq_mk_path" kmod-qca-nss-macsec
        drop_pkg "$ipq_mk_path" automount
        drop_pkg "$ipq_mk_path" cpufreq
    fi
}

update_affinity_script() {
    if is_vikingyfy_owrt_build; then
        echo "保留 VIKINGYFY owrt 原生 IRQ affinity。"
        return 0
    fi

    local affinity_script_dir="$BUILD_DIR/target/linux/qualcommax"

    if [ -d "$affinity_script_dir" ]; then
        find "$affinity_script_dir" -name "set-irq-affinity" -exec rm -f {} \;
        find "$affinity_script_dir" -name "smp_affinity" -exec rm -f {} \;
        install -Dm755 "$BASE_PATH/files/init.d/smp_affinity" "$affinity_script_dir/base-files/etc/init.d/smp_affinity"
    fi
}

update_ath11k_fw() {
    # 说明：ath11k 固件包名（-ddwrt）由上游 target.mk 直接给出，无需在此改名。
    # 旧实现每次构建都从 raw.githubusercontent.com 拉取并覆盖 ath11k-firmware 的 Makefile：
    #   1) 不锁 commit → 同一份代码不同时间构建产物不同（不可复现）
    #   2) 下载失败直接 exit 1 → 网络抖动就让整个构建失败
    # 这里只保留幂等的包名兜底，不再联网。
    local ipq60_target="$BUILD_DIR/target/linux/qualcommax/ipq60xx/target.mk"
    local ipq807_target="$BUILD_DIR/target/linux/qualcommax/ipq807x/target.mk"

    if [ -f "$ipq60_target" ]; then
        sed -i 's/ath11k-firmware-ipq6018\([^-[:alnum:]_]\|$\)/ath11k-firmware-ipq6018-ddwrt\1/g' "$ipq60_target"
    fi

    if [ -f "$ipq807_target" ]; then
        sed -i 's/ath11k-firmware-ipq8074\([^-[:alnum:]_]\|$\)/ath11k-firmware-ipq8074-ddwrt\1/g' "$ipq807_target"
    fi
}

change_cpuusage() {
    local luci_rpc_path="$BUILD_DIR/feeds/luci/modules/luci-base/root/usr/share/rpcd/ucode/luci"
    local qualcommax_sbin_dir="$BUILD_DIR/target/linux/qualcommax/base-files/sbin"
    local filogic_sbin_dir="$BUILD_DIR/target/linux/mediatek/filogic/base-files/sbin"
    local cpuusage_script_command="/sbin/cpuusage"
    local ppe_aware_build=0

    if is_vikingyfy_owrt_build; then
        cpuusage_script_command="/sbin/cpuusage --ppe-nss"
        ppe_aware_build=1
    fi

    if [ -f "$luci_rpc_path" ]; then
        sed -i "s#const fd = popen('top -n1 | awk \\\'/^CPU/ {printf(\"%d%\", 100 - \$8)}\\\'')#const cpuUsageCommand = access('/sbin/cpuusage') ? '${cpuusage_script_command}' : 'top -n1 | awk \\\'/^CPU/ {printf(\"%d%\", 100 - \$8)}\\\''#g" "$luci_rpc_path"
        sed -i '/cpuUsageCommand/a \\t\t\tconst fd = popen(cpuUsageCommand);' "$luci_rpc_path"
        if [ "$ppe_aware_build" = "1" ] &&
            ! grep -Fq "const cpuUsageCommand = access('/sbin/cpuusage') ? '$cpuusage_script_command'" "$luci_rpc_path"; then
            echo "错误：VIKINGYFY LuCI getCPUUsage 未接入 PPE/NSS cpuusage 脚本。" >&2
            return 1
        fi
    elif [ "$ppe_aware_build" = "1" ]; then
        echo "错误：VIKINGYFY 构建缺少 LuCI cpuusage RPC 源文件：$luci_rpc_path" >&2
        return 1
    fi

    local old_script_path="$BUILD_DIR/package/base-files/files/sbin/cpuusage"
    if [ -f "$old_script_path" ]; then
        rm -f "$old_script_path"
    fi

    if [ -d "$BUILD_DIR/target/linux/qualcommax" ]; then
        install -Dm755 "$BASE_PATH/files/sbin/cpuusage" "$qualcommax_sbin_dir/cpuusage"
    fi
    if [ -d "$BUILD_DIR/target/linux/mediatek" ]; then
        install -Dm755 "$BASE_PATH/files/sbin/hnatusage" "$filogic_sbin_dir/cpuusage"
    fi
}

update_nss_pbuf_performance() {
    local pbuf_path="$BUILD_DIR/package/kernel/mac80211/files/pbuf.uci"
    if [ -d "$(dirname "$pbuf_path")" ] && [ -f $pbuf_path ]; then
        sed -i "s/auto_scale '1'/auto_scale 'off'/g" $pbuf_path
        sed -i "s/scaling_governor 'performance'/scaling_governor 'schedutil'/g" $pbuf_path
    fi
}

update_nss_diag() {
    local file="$BUILD_DIR/package/kernel/mac80211/files/nss_diag.sh"
    if [ -d "$(dirname "$file")" ] && [ -f "$file" ]; then
        \rm -f "$file"
        install -Dm755 "$BASE_PATH/files/sbin/nss_diag.sh" "$file"
    fi
}

update_dnsmasq_conf() {
    local file="$BUILD_DIR/package/network/services/dnsmasq/files/dhcp.conf"
    if [ -d "$(dirname "$file")" ] && [ -f "$file" ]; then
        sed -i '/dns_redirect/d' "$file"
    fi
}

add_backup_info_to_sysupgrade() {
    local conf_path="$BUILD_DIR/package/base-files/files/etc/sysupgrade.conf"

    if [ -f "$conf_path" ]; then
        cat >"$conf_path" <<'EOF'
/etc/AdGuardHome.yaml
/etc/easytier
/etc/lucky/
EOF
    fi
}

set_custom_task() {
    local sh_dir="$BUILD_DIR/package/base-files/files/etc/init.d"
    cat <<'EOF' >"$sh_dir/custom_task"
#!/bin/sh /etc/rc.common
START=99

boot() {
    sed -i '/drop_caches/d' /etc/crontabs/root
    echo "15 3 * * * sync && echo 3 > /proc/sys/vm/drop_caches" >>/etc/crontabs/root

    sed -i '/wireguard_watchdog/d' /etc/crontabs/root

    local wg_ifname=$(wg show | awk '/interface/ {print $2}')

    if [ -n "$wg_ifname" ]; then
        echo "*/15 * * * * /usr/bin/wireguard_watchdog" >>/etc/crontabs/root
        uci set system.@system[0].cronloglevel='9'
        uci commit system
        /etc/init.d/cron restart
    fi

    crontab /etc/crontabs/root
}
EOF
    chmod +x "$sh_dir/custom_task"
}

fix_openssl_ktls() {
    local config_in="$BUILD_DIR/package/libs/openssl/Config.in"
    if [ -f "$config_in" ]; then
        echo "正在更新 OpenSSL kTLS 配置..."
        sed -i 's/select PACKAGE_kmod-tls/depends on PACKAGE_kmod-tls/g' "$config_in"
        sed -i '/depends on PACKAGE_kmod-tls/a\\tdefault y if PACKAGE_kmod-tls' "$config_in"
    fi
}

fix_opkg_check() {
    local patch_file="$BASE_PATH/patches/001-fix-provides-version-parsing.patch"
    local opkg_dir="$BUILD_DIR/package/system/opkg"
    if [ -f "$patch_file" ]; then
        install -Dm644 "$patch_file" "$opkg_dir/patches/001-fix-provides-version-parsing.patch"
    fi
}
