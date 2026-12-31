# Recovery-only APK upgrade, initially limited to the audited ARM64 Zig
# 4.2.2 -> 4.2.9 packages on OpenWrt UBIFS with private tmpfs staging.
# The normal package transaction owns locks, child joining and signal cleanup.
ddnsto_reinstall_note() {
    [ -z "${DDNSTO_FLOW_DIR:-}" ] || printf 'reinstall=%s\n' "$1" >> "$DDNSTO_FLOW_DIR/events.log"
}

ddnsto_reinstall_eligible() (
    [ "${ACTION:-}" = update ] && [ "${DDNSTO_ENSURE_ACTIVE:-0}" = 1 ] || return 1
    [ "$package_manager:$arch:${OW_TMP_MODE:-0}:$SELECTED_VERSION" = apk:aarch64:1:zig ] || return 1
    [ "${ensure_current:-}" = 4.2.2 ] && [ "$(ddnsto_pinned_version zig)" = 4.2.9 ] || return 1
    [ "${DDNSTO_OPENWRT_BIN_PATH:-/usr/sbin/ddnstod}" = /usr/sbin/ddnstod ] || return 1
    [ "${DDNSTO_CONFIG_PATH:-/etc/config/ddnsto}" = /etc/config/ddnsto ] || return 1
    [ "${DDNSTO_SERVICE_PATH:-/etc/init.d/ddnsto}" = /etc/init.d/ddnsto ] || return 1
    case "$(apk --version 2>/dev/null)" in 'apk-tools 3.'*) ;; *) return 1 ;; esac
    awk '$5=="/overlay" {for(i=6;i<=NF;i++) if($i=="-" && $(i+1)=="ubifs") found++} END {exit !(found==1)}' /proc/self/mountinfo || return 1
    [ "$("$ZSETUP_BIN" checksum /usr/sbin/ddnstod)" = "$(ddnsto_openwrt_legacy_zig_sha aarch64)" ]
)

ddnsto_reinstall_verify_current() {
    ddnsto_ensure_ow_account &&
    [ "$(ddnsto_ensure_ow_version)" = "$RR_OLD_VERSION" ] &&
    [ "$("$ZSETUP_BIN" checksum "$binary")" = "$(ddnsto_openwrt_legacy_zig_sha "$arch")" ] &&
    cmp -s "$config" "$RR_DIR/original-config" &&
    cmp -s "$DDNSTO_REINSTALL_WORLD" "$RR_DIR/original-world"
}

ddnsto_reinstall_check_removal() {
    # No recursive removal or force options. Reject additional dependents.
    # Word splitting is limited to our three constant package identifiers.
    installer_package_command query "$RR_DIR/removal-plan" del --simulate --no-network $RR_PACKAGES || return 2
    awk '/^\([0-9]+\/[0-9]+\) Purging / {print $3; next} /^\([0-9]+\/[0-9]+\)/ {bad=1} END {exit bad}' "$RR_DIR/removal-plan" > "$RR_DIR/removal-names" || return 2
    rr_count=0
    for rr_package in $RR_PACKAGES; do
        [ "$(grep -Fxc "$rr_package" "$RR_DIR/removal-names")" = 1 ] || return 2
        rr_count=$((rr_count + 1))
    done
    [ "$(wc -l < "$RR_DIR/removal-names")" -eq "$rr_count" ]
}

ddnsto_reinstall_prepare() {
    ddnsto_reinstall_eligible || return 2
    RR_DIR="$transaction_dir/reinstall"
    mkdir "$RR_DIR" || return 12
    RR_DIRTY=0; RR_REMOVED=0; RR_OLD_VERSION=4.2.2
    DDNSTO_REINSTALL_WORLD=/etc/apk/world
    ddnsto_bootstrap_safe_ancestors /etc/apk || return 12
    [ -f "$DDNSTO_REINSTALL_WORLD" ] && [ ! -L "$DDNSTO_REINSTALL_WORLD" ] || return 12
    [ "$(ddnsto_stat -c %u "$DDNSTO_REINSTALL_WORLD")" = 0 ] || return 12
    rr_mode=$(ddnsto_stat -c %a "$DDNSTO_REINSTALL_WORLD") || return 12
    [ "$((0$rr_mode & 0022))" = 0 ] && [ "$(wc -c < "$DDNSTO_REINSTALL_WORLD")" -le 1048576 ] || return 12
    cp -p "$config" "$RR_DIR/original-config" && cp -p "$DDNSTO_REINSTALL_WORLD" "$RR_DIR/original-world" || return 12
    RR_RUNNING=0; RR_ENABLED=0
    "$service_path" status >/dev/null 2>&1 && RR_RUNNING=1
    ddnsto_reinstall_service enabled >/dev/null 2>&1 && RR_ENABLED=1
    RR_PACKAGES=ddnsto
    ow_packages=$(ddnsto_ow_packages) || return 2
    for rr_package in luci-app-ddnsto luci-i18n-ddnsto-zh-cn; do
        if ddnsto_ow_has_package "$rr_package"; then
            rr_record=$(apk list --installed "$rr_package" 2>/dev/null) || return 2
            case "$rr_package:$rr_record" in
                'luci-app-ddnsto:luci-app-ddnsto-4.2.8-r4 noarch '*' [installed]'|\
                'luci-i18n-ddnsto-zh-cn:luci-i18n-ddnsto-zh-cn-26.119.35588~d3ed445 noarch '*' [installed]') ;;
                *)
                    ddnsto_flow_error E_RECOVERY_PACKAGE '无法提供与已安装 LuCI 相同版本的恢复包，未卸载任何软件' '请保留现有服务；需要发布方提供对应历史恢复包后再进行低空间升级' || :
                    return 2 ;;

            esac
            RR_PACKAGES="$RR_PACKAGES $rr_package"
            case "$rr_package" in luci-app-ddnsto) rr_file=luci.apk ;; *) rr_file=lang.apk ;; esac
            ddnsto_verified_download "openwrt/$rr_package.apk" "$RR_DIR/$rr_file" "$(ddnsto_pinned_sha "openwrt/$rr_package.apk")" || return $?
        fi
    done
    rr_old_path=openwrt/lite-apk/4.2.2/ddnsto_aarch64.apk
    ddnsto_verified_download "$rr_old_path" "$RR_DIR/old.apk" "$(ddnsto_openwrt_recovery_sha)" || return $?
    cp "$package_cache/$main_package" "$RR_DIR/new.apk" || return 12
    [ "$("$ZSETUP_BIN" checksum "$RR_DIR/new.apk")" = "$(ddnsto_pinned_sha "$relative_folder/$main_package")" ] || return 11
    # Authenticate the old package independently; it must restore the exact version.
    [ "$("$ZSETUP_BIN" checksum "$RR_DIR/old.apk")" = "$(ddnsto_openwrt_recovery_sha)" ] || return 11
    INSTALLER_PACKAGE_CLEANUP=ddnsto_reinstall_cleanup
    ddnsto_reinstall_note prepared
}

ddnsto_reinstall_verify_new() {
    [ "$(ddnsto_ensure_ow_version)" = "$(ddnsto_pinned_version zig)" ] &&
    [ "$("$ZSETUP_BIN" checksum "$binary")" = "$(ddnsto_openwrt_zig_sha "$arch")" ] &&
    ddnsto_ensure_ow_account && ddnsto_ensure_ow_running
}

ddnsto_reinstall_verify_old() {
    [ "$(ddnsto_ensure_ow_version)" = "$RR_OLD_VERSION" ] &&
    [ "$("$ZSETUP_BIN" checksum "$binary")" = "$(ddnsto_openwrt_legacy_zig_sha "$arch")" ]
}

ddnsto_reinstall_apply() {
    ddnsto_reinstall_verify_current && ddnsto_reinstall_check_removal || return 2
    printf '%s\n' 'DDNSTO：空间不足，已在内存备齐安装包和恢复备份；正在卸载旧版并安装新版…'
    RR_DIRTY=1; RR_REMOVED=0
    ddnsto_reinstall_service stop >/dev/null 2>&1 && ddnsto_ow_wait_service stopped || return 13
    # Mark before invoking removal: partial PM failure still requires recovery.
    RR_REMOVED=1
    ddnsto_reinstall_note removing
    installer_package_command remove del --no-network $RR_PACKAGES || return $?
    sync
    set -- "$RR_DIR/new.apk"
    case " $RR_PACKAGES " in *' luci-app-ddnsto '*) set -- "$@" "$RR_DIR/luci.apk" ;; esac
    case " $RR_PACKAGES " in *' luci-i18n-ddnsto-zh-cn '*) set -- "$@" "$RR_DIR/lang.apk" ;; esac
    ddnsto_reinstall_note installing
    installer_package_command add add --no-network --allow-untrusted "$@" || return $?
    cp -p "$RR_DIR/original-config" "$config" || return 12
    cmp -s "$RR_DIR/original-config" "$config" || return 12
    ddnsto_reinstall_service enable >/dev/null 2>&1 && ddnsto_reinstall_service restart >/dev/null 2>&1 || return 13
    ddnsto_reinstall_verify_new || return 13
    RR_DIRTY=0
    ddnsto_reinstall_note complete
}

ddnsto_reinstall_cleanup() {
    [ "${RR_DIRTY:-0}" = 1 ] || return 0
    ddnsto_reinstall_note restoring
    rr_restored=1
    if [ "${RR_REMOVED:-1}" = 1 ]; then
        # Downgrade only inside recovery to the exact authenticated prior package.
        # Explicit local old version constrains APK; no feed lookup or recursive delete.
        set -- "$RR_DIR/old.apk"
        case " $RR_PACKAGES " in *' luci-app-ddnsto '*) set -- "$@" "$RR_DIR/luci.apk" ;; esac
        case " $RR_PACKAGES " in *' luci-i18n-ddnsto-zh-cn '*) set -- "$@" "$RR_DIR/lang.apk" ;; esac
        installer_package_command restore add --no-network --allow-untrusted "$@" || rr_restored=0
    fi
    cp -p "$RR_DIR/original-config" "$config" || rr_restored=0
    cp -p "$RR_DIR/original-world" "$DDNSTO_REINSTALL_WORLD" || rr_restored=0
    ddnsto_reinstall_verify_old || rr_restored=0
    if [ "$rr_restored" = 1 ]; then
        if [ "$RR_ENABLED" = 1 ]; then ddnsto_reinstall_service enable >/dev/null 2>&1 || rr_restored=0
        else ddnsto_reinstall_service disable >/dev/null 2>&1 || rr_restored=0; fi
        if [ "$RR_RUNNING" = 1 ]; then
            ddnsto_reinstall_service restart >/dev/null 2>&1 && ddnsto_ow_wait_service running || rr_restored=0
        else ddnsto_reinstall_service stop >/dev/null 2>&1 || rr_restored=0; fi
    fi
    if [ "$rr_restored" != 1 ]; then
        ddnsto_reinstall_note recovery_failed
        ddnsto_flow_error E_REINSTALL_RECOVERY '旧版恢复未完成，已保留备份与安装锁' "恢复文件位于 $RR_DIR；请保留诊断记录，不要重启设备或删除安装锁" || :
        return 1
    fi
    RR_DIRTY=0
    ddnsto_reinstall_note rolled_back
    ddnsto_flow_error E_REINSTALL '新版安装未完成，已恢复原客户端和配置' '原服务状态已恢复；保留诊断记录后重试' || :
}

ddnsto_reinstall_service() { installer_exec_native "$ZSETUP_BIN" run -- "$service_path" "$@"; }
