# Companion UI is independent of the running client's version and identity.
ddnsto_luci_dependencies_ready() {
    ow_packages=$(ddnsto_ow_packages) || return 2
    ddnsto_ow_has_package block-mount || return 2
    [ "${LUCI_LEGACY:-0}" = 1 ] || ddnsto_ow_has_package luci-lua-runtime || return 2
    [ -s /usr/lib/lua/luci/cbi.lua ]
}

ddnsto_luci_dependency_help() {
    luci_dependencies='block-mount'
    [ "${LUCI_LEGACY:-0}" = 1 ] || luci_dependencies="$luci_dependencies luci-lua-runtime"
    [ -s /usr/lib/lua/luci/cbi.lua ] || luci_dependencies="$luci_dependencies luci-compat"
    case "$package_manager" in opkg) luci_command="opkg install $luci_dependencies" ;; apk) luci_command="apk add $luci_dependencies" ;; *) return 2 ;; esac
    ddnsto_flow_error E_LUCI_DEPENDENCY 'LuCI 系统依赖缺失或损坏，未自动安装系统组件；客户端无需重装' "手动处理：$luci_command；再用包管理器检查包记录，test -s /usr/lib/lua/luci/cbi.lua，最后重跑原命令；不关闭依赖或签名检查"
    return 2
}

ddnsto_luci_note() {
    [ -z "${DDNSTO_FLOW_DIR:-}" ] || printf 'luci=%s\n' "$1" >> "$DDNSTO_FLOW_DIR/events.log"
}

ddnsto_luci_scan() {
    case "$package_manager" in opkg) pkg_ext=ipk ;; apk) pkg_ext=apk ;; *) return 2 ;; esac
    ddnsto_luci_select || return $?
    ow_packages=$(ddnsto_ow_packages) || return 2
    LUCI_APP_NEEDED=0; LUCI_LANGUAGE_NEEDED=0
    if ! ddnsto_ow_has_package luci-app-ddnsto ||
        [ ! -s /usr/lib/lua/luci/controller/ddnsto.lua ] ||
        [ ! -s /usr/lib/lua/luci/model/cbi/ddnsto.lua ] ||
        [ ! -s /usr/lib/lua/luci/view/ddnsto/main.htm ] ||
        [ ! -s /www/luci-static/ddnsto/index.js ]; then LUCI_APP_NEEDED=1; fi
    if [ "$LUCI_LEGACY" = 0 ]; then
        if ! ddnsto_ow_has_package luci-i18n-ddnsto-zh-cn ||
            [ ! -s /usr/lib/lua/luci/i18n/ddnsto.zh-cn.lmo ]; then LUCI_LANGUAGE_NEEDED=1; fi
    fi
}

ddnsto_luci_plan() {
    OW_TMP_MODE=0
    if [ -z "${installer_work_dir:-${ZSETUP_WORK_DIR:-}}" ] &&
        [ "$("$ZSETUP_BIN" storage /tmp get memory_backed 2>/dev/null)" = true ]; then OW_TMP_MODE=1; fi
    case "$package_manager" in opkg) pkg_ext=ipk ;; apk) pkg_ext=apk ;; *) return 2 ;; esac
    ddnsto_luci_select || return $?
    OW_DOWNLOAD_BYTES=0; OW_EXPANDED_BYTES=0
    for luci_budget_path in "$LUCI_APP_PATH" "$LUCI_LANGUAGE_PATH"; do
        [ -n "$luci_budget_path" ] || continue
        luci_sizes=$(ddnsto_pinned_package_sizes "$luci_budget_path") || return 11
        set -- $luci_sizes
        [ "$#" = 2 ] || return 11
        for luci_size do
            case "$luci_size" in ''|0*|*[!0-9]*) return 11 ;; esac
            [ "${#luci_size}" -le 9 ] || return 11
        done
        OW_DOWNLOAD_BYTES=$((OW_DOWNLOAD_BYTES + $1))
        OW_EXPANDED_BYTES=$((OW_EXPANDED_BYTES + $2))
    done
    installer_space_budget "$OW_DOWNLOAD_BYTES" "$OW_EXPANDED_BYTES" "$OW_DOWNLOAD_BYTES" 4194304 || return $?
    OW_REQUIRED_BYTES=$INSTALLER_REQUIRED_BYTES; OW_TEMP_REQUIRED_BYTES=$OW_REQUIRED_BYTES
    if [ "$OW_TMP_MODE" = 1 ]; then
        installer_space_budget 0 "$OW_EXPANDED_BYTES" 0 4194304 || return $?
        OW_REQUIRED_BYTES=$INSTALLER_REQUIRED_BYTES
    fi
}

ddnsto_luci_repair() (
    # Reuse native download/capture, bounded scratch and the machine-wide PM
    # lease. Subshell contains TMPDIR, traps and adapter policy overrides.
    ddnsto_openwrt_plan() { ddnsto_luci_plan; }
    ddnsto_flow_note() { :; } # Do not overwrite the already verified client state.
    ddnsto_openwrt_prepare || return $?
    ddnsto_ensure_ow_account || return $?
    ddnsto_luci_scan || return $?
    ddnsto_luci_dependencies_ready || { ddnsto_luci_dependency_help; return 2; }
    luci_before=$(ddnsto_ensure_ow_version) || return 2
    cp -p "$config" "$transaction_dir/luci-original-config" || return 12
    installer_package_cache "luci-$LUCI_LEGACY" "$arch" || return $?
    set --
    [ "$LUCI_APP_NEEDED" = 0 ] || set -- "$@" luci-app-ddnsto
    [ "$LUCI_LANGUAGE_NEEDED" = 0 ] || set -- "$@" luci-i18n-ddnsto-zh-cn
    for luci_package do
        case "$luci_package" in luci-app-ddnsto) luci_path=$LUCI_APP_PATH ;; *) luci_path=$LUCI_LANGUAGE_PATH ;; esac
        luci_digest=$(ddnsto_pinned_sha "$luci_path") || return 11
        ddnsto_verified_download "$luci_path" "$PACKAGE_CACHE/$luci_package.$pkg_ext" "$luci_digest" || {
            ddnsto_flow_error E_LUCI_DOWNLOAD 'LuCI 插件下载或校验失败，客户端已启动' '检查下载网络后重试同一命令，无需卸载客户端'; return 2;
        }
    done
    # Old LuCI ships CBI within luci-base/compat. Do not require a modern
    # split package merely because its name is absent in old firmware feeds.
    for luci_package do
        case "$package_manager" in
            opkg) installer_package_command install install --force-reinstall "$PACKAGE_CACHE/$luci_package.$pkg_ext" ;;
            apk) installer_package_command add add --allow-untrusted "$PACKAGE_CACHE/$luci_package.$pkg_ext" ;;
        esac || {
            luci_next='检查包管理器依赖和剩余空间；当前页面包依赖 luci-lua-runtime 和 block-mount；不要卸载客户端'
            if [ "$LUCI_LEGACY" = 1 ]; then
                luci_next='已选择旧 LuCI 兼容包；检查 libc、ddnsto、block-mount 包记录和剩余空间，不要卸载客户端或强制忽略依赖'
            fi
            ddnsto_flow_error E_LUCI_INSTALL "LuCI 包 $luci_package 安装失败" "$luci_next"; return 2;
        }
    done
    [ "$(ddnsto_ensure_ow_version)" = "$luci_before" ] && cmp -s "$config" "$transaction_dir/luci-original-config" || {
        ddnsto_flow_error E_LUCI_STATE '包管理器处理页面时改变了客户端版本或配置' '保留诊断记录并核查包管理器行为，不要强制重装'; return 2;
    }
    ddnsto_luci_scan || return $?
    [ "$LUCI_APP_NEEDED:$LUCI_LANGUAGE_NEEDED" = 0:0 ] || {
        ddnsto_flow_error E_LUCI_VERIFY '包管理器返回成功，但 DDNSTO LuCI 包或页面文件仍不完整' '请提供 LuCI 包记录；不要卸载客户端'; return 2;
    }
    PACKAGE_PHASE=complete
    installer_transaction_finish
)

ddnsto_ensure_luci() {
    if command -v ddnsto_openwrt_existing_zig >/dev/null 2>&1 && ddnsto_openwrt_existing_zig; then
        luci_flash=$("$ZSETUP_BIN" storage / get available_bytes) || return 12
        case "$luci_flash" in ''|*[!0-9]*) return 12 ;; esac
        if [ "$luci_flash" -lt 8388608 ]; then
            ddnsto_luci_note skipped_low_space
            luci_notice="低空间模式：使用 Zig lite $(ddnsto_pinned_version zig)，下载缓存在内存中；闪存空间有限，未额外安装 LuCI 管理页面。"
            printf '%s\n' "$luci_notice"
            [ -z "${DDNSTO_FLOW_DIR:-}" ] || printf '%s\n' "$luci_notice" >> "$DDNSTO_FLOW_DIR/notice"
            return 0
        fi
    fi
    ddnsto_luci_scan || return $?
    if ! ddnsto_ow_has_package luci-base && ! ddnsto_ow_has_package luci; then
        ddnsto_luci_note not_applicable
        [ -z "${DDNSTO_FLOW_DIR:-}" ] || printf '%s\n' 'LuCI：系统未安装 LuCI，未额外安装管理页面。' >> "$DDNSTO_FLOW_DIR/notice"
        return 0
    fi
    if [ "$LUCI_APP_NEEDED:$LUCI_LANGUAGE_NEEDED" != 0:0 ] || [ ! -s /usr/lib/lua/luci/cbi.lua ]; then
        ddnsto_luci_note repairing
        printf '%s\n' 'DDNSTO：客户端已启动，正在补齐 LuCI 管理页面…'
        if ! ddnsto_luci_repair; then
            ddnsto_luci_note failed
            if [ -z "${DDNSTO_FLOW_DIR:-}" ] || [ ! -f "$DDNSTO_FLOW_DIR/reason" ]; then
                ddnsto_flow_error E_LUCI 'LuCI 页面补齐未完成，客户端此前已启动' '检查安装锁、存储、包管理器及上述错误后重试，无需卸载客户端' || :
            fi
            return 2
        fi
    fi
    ddnsto_luci_note ready
    [ -z "${DDNSTO_FLOW_DIR:-}" ] || printf '%s\n' 'LuCI：DDNSTO 插件和页面文件已就绪，请刷新路由器管理页面。' >> "$DDNSTO_FLOW_DIR/notice"
}
