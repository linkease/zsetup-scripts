# Default OpenWrt workflow; package ownership and UCI stay authoritative.
ddnsto_ow_account_help() {
    # Static instructions only: never print or persist either account Token.
    # UCI instructions also work when only an uninstalled config remains;
    # --action configure requires installed package/service files.
    if [ -n "${DDNSTO_FLOW_DIR:-}" ]; then
        ddnsto_ow_account_instructions > "$DDNSTO_FLOW_DIR/manual"
    else
        ddnsto_ow_account_instructions >&2
    fi
}

ddnsto_ow_account_instructions() {
    cat <<'DDNSTO_ACCOUNT_HELP'
设备保存的是绑定 Token，脚本无法反查原账号的手机号、邮箱或用户名。

1. 查看原绑定（只读）：
   uci -q get 'ddnsto.@ddnsto[0].token'
   配置文件：/etc/config/ddnsto；若装有管理页，也可在路由器“服务 → DDNSTO”查看。
   将原 Token 与 DDNSTO 控制台中账号 Token 对比。保留原绑定时，用原 Token 重跑安装。

2. 确认要改绑到当前账号：
   在路由器“服务 → DDNSTO”修改 Token 并保存；没有页面时，单独复制执行以下命令：
(
  printf '请输入要绑定账号的 Token: '
  IFS= read -r new_token || exit 1
  case "$new_token" in ''|*[!a-zA-Z0-9_-]*) printf 'Token 格式无效，未修改\n'; exit 1 ;; esac
  pending=$(uci -q changes ddnsto) || exit 1
  [ -z "$pending" ] || { printf '有未保存的 UCI 修改，请先保存或撤销\n'; exit 1; }
  backup=$(mktemp /etc/config/ddnsto.backup.XXXXXX) || exit 1
  chmod 600 "$backup" && cp /etc/config/ddnsto "$backup" || exit 1
  uci set "ddnsto.@ddnsto[0].token=$new_token" && uci commit ddnsto || exit 1
  printf '绑定配置已保存，备份：%s\n请使用新账号 Token 重新执行安装命令，完成安装和启动。\n' "$backup"
)
改绑会改变此设备连接的账号；上述命令不会删除设备配置，也不会立即启停客户端。
DDNSTO_ACCOUNT_HELP
}

ddnsto_ensure_ow_account() {
    ddnsto_openwrt_protected || {
        ddnsto_flow_error E_OWNERSHIP '现有路由器安装文件归属不明或权限不安全' '请检查包管理器记录及配置权限；不会覆盖'; return 2;
    }
    ddnsto_ensure_ow_config_account
}

ddnsto_ensure_ow_config_account() {
    ensure_pending=$(uci -c "${config%/*}" -q changes ddnsto 2>/dev/null) && [ -z "$ensure_pending" ] || {
        ddnsto_flow_error E_CONFIG '存在尚未提交的 UCI 修改，无法安全处理' '请在路由器管理界面保存或撤销修改后重试'; return 2;
    }
    [ "$(uci -c "${config%/*}" -q get 'ddnsto.@ddnsto[0]' 2>/dev/null)" = ddnsto ] &&
        ! uci -c "${config%/*}" -q get 'ddnsto.@ddnsto[1]' >/dev/null 2>&1 || {
        ddnsto_flow_error E_CONFIG '配置中缺少唯一的 DDNSTO 服务段' '请人工核对 UCI 配置；不会自动合并或覆盖'; return 2;
    }
    ensure_account=$(uci -c "${config%/*}" -q get 'ddnsto.@ddnsto[0].token' 2>/dev/null) || ensure_account=
    if [ -z "$ensure_account" ] || [ "$ensure_account" != "$ENSURE_TOKEN" ]; then
        if [ -z "$ensure_account" ]; then
            account_reason='已有配置缺少绑定 Token，无法确认账号'
        else
            account_reason='已有配置中的 Token 与本次 Token 不一致'
        fi
        unset ensure_account
        ddnsto_ow_account_help
        ddnsto_flow_error E_ACCOUNT "$account_reason" '按下方指引查看原绑定，或明确修改 Token 后重新安装；未自动换绑'; return 2
    fi
    unset ensure_account
}

ddnsto_ensure_ow_version() (
    if [ "$package_manager" = opkg ]; then
        listing=$(opkg list-installed 2>/dev/null) || exit 2
        count=0; installed=
        while read -r name dash version rest; do
            [ "$name" = ddnsto ] || continue
            [ "$dash" = - ] || exit 2
            count=$((count + 1)); installed=$version
        done <<EOF
$listing
EOF
        [ "$count" = 1 ] || exit 2
    elif [ "$package_manager" = apk ]; then
        # apk info -v NAME prints description/URL/size on apk-tools 3, not
        # NAME-VERSION. Query only installed packages; never infer a version
        # from repository candidates or fall back to a coexisting opkg shim.
        listing=$(LC_ALL=C apk list --installed ddnsto 2>/dev/null) || exit 2
        count=0; installed=
        while read -r name package_arch details; do
            [ -n "$name" ] || continue
            case "$name" in ddnsto-*) ;; *) exit 2 ;; esac
            case "$package_arch" in ''|*[!a-zA-Z0-9_-]*) exit 2 ;; esac
            case "$details" in *' [installed]') ;; *) exit 2 ;; esac
            count=$((count + 1)); installed=${name#ddnsto-}
        done <<EOF
$listing
EOF
        [ "$count" = 1 ] || exit 2
    else
        exit 2
    fi
    # Some opkg builds encode the architecture with a hyphen instead of ~.
    # Normalize only known tags; the device match and revision checks below
    # still reject mismatched architectures and prerelease strings.
    case "$installed" in
        *-aa64-*|*-aa32-*|*-8664-*|*-1b0c-*)
            installed="${installed%%-*}~${installed#*-}"
            ;;
    esac
    # Official OpenWrt packages use PKG_SOURCE_DATE~ARCH_HEXCODE-rREV.
    # Accept only the publisher's exact architecture tag, not arbitrary
    # tilde/prerelease versions, and compare the underlying client release.
    case "$installed" in
        *~*)
            case "${arch:-}" in
                x86_64) arch_tag=8664 ;; aarch64) arch_tag=aa64 ;;
                armv7) arch_tag=aa32 ;; mipsel) arch_tag=1b0c ;;
                *) exit 2 ;;
            esac
            case "${installed#*~}" in "$arch_tag"-*) ;; *) exit 2 ;; esac
            suffix=${installed#*~}
            suffix=${suffix#"$arch_tag"-}
            installed="${installed%%~*}-$suffix"
            ;;
    esac
    case "$installed" in ''|*[!0-9.r-]*) exit 2 ;; esac
    release=${installed%%-*}
    if [ "$release" != "$installed" ]; then
        revision=${installed#*-}
        revision=${revision#r}
        case "$revision" in ''|*[!0-9]*) exit 2 ;; esac
    fi
    ddnsto_version_parts "$release" >/dev/null || exit 2
    printf '%s\n' "$release"
)

ddnsto_ensure_ow_pid() {
    # Do not log the ubus document: service command arguments may be sensitive.
    ensure_procd=$(ubus call service list '{"name":"ddnsto"}' 2>/dev/null) || return 13
    printf '%s\n' "$ensure_procd" | jsonfilter -e '@.ddnsto.instances.*.pid' 2>/dev/null
}

ddnsto_ensure_ow_running() {
    ensure_previous_pid=; ensure_stable=0; ensure_probe=0
    while [ "$ensure_probe" -lt 10 ]; do
        ensure_pid=$(ddnsto_ensure_ow_pid) || ensure_pid=
        case "$ensure_pid" in ''|0|*[!0-9]*) ensure_pid= ;; esac
        if [ -n "$ensure_pid" ] && "$service_path" status >/dev/null 2>&1; then
            if [ "$ensure_pid" = "$ensure_previous_pid" ]; then
                ensure_stable=$((ensure_stable + 1))
            else ensure_stable=1; fi
            ensure_previous_pid=$ensure_pid
            [ "$ensure_stable" -lt 3 ] || return 0
        else
            ensure_stable=0; ensure_previous_pid=
        fi
        ensure_probe=$((ensure_probe + 1))
        [ "$ensure_probe" = 10 ] || sleep 1
    done
    ddnsto_flow_error E_SERVICE_STABILITY '未能在启动等待期内确认服务和同一 PID 连续稳定运行' '请检查 /etc/init.d/ddnsto status 和 procd 状态；服务可能稍后启动，保留配置，不要卸载' || :
    return 13
}

ddnsto_ensure_ow_start() {
    ddnsto_ensure_ow_account || return $?
    ddnsto_flow_note starting
    ( ACTION=start; TOKEN=; ddnsto_openwrt_local ) || {
        ensure_start_rc=$?
        ddnsto_flow_error E_SERVICE_START '路由器服务启用或启动检查失败' '请检查 /etc/init.d/ddnsto status 和服务日志；配置保留' || :
        return "$ensure_start_rc"
    }
    ddnsto_ensure_ow_running || return 13
}

# Package preparation exports a transaction-scoped TMPDIR. Cleanup removes
# that directory; restore the caller's value before any later opkg/UCI probe.
# Keep the existing coordinator in this shell (including its signal handling).
ddnsto_ensure_ow_install() {
    ensure_ow_tmp_set=${TMPDIR+x}
    ensure_ow_tmp_value=${TMPDIR-}
    ensure_ow_install_rc=0
    ddnsto_install "$@" || ensure_ow_install_rc=$?
    if [ "$ensure_ow_tmp_set" = x ]; then
        TMPDIR=$ensure_ow_tmp_value; export TMPDIR
    else
        unset TMPDIR
    fi
    unset ensure_ow_tmp_set ensure_ow_tmp_value
    return "$ensure_ow_install_rc"
}

ddnsto_ensure_openwrt() {
    case "$arch:$package_manager" in
        x86_64:opkg|aarch64:opkg|armv7:opkg|mipsel:opkg|x86_64:apk|aarch64:apk|armv7:apk|mipsel:apk) ;;
        *) ddnsto_flow_error E_ARCH '此路由器架构或包管理器不受支持' '请使用设备厂商支持的安装方式'; return 2 ;;
    esac
    for ensure_tool in uci ubus jsonfilter; do
        command -v "$ensure_tool" >/dev/null 2>&1 || {
            ddnsto_flow_error E_DEPENDENCY '缺少路由器 UCI/procd 状态检查工具' '请恢复固件自带的 uci、ubus、jsonfilter 后重试'; return 2;
        }
    done
    ddnsto_openwrt_repair_root || return $?
    ddnsto_openwrt_paths
    ow_packages=$(ddnsto_ow_packages) || return 2
    ensure_current=
    if ddnsto_ow_has_package ddnsto; then
        ddnsto_ensure_ow_account || return $?
        ensure_current=$(ddnsto_ensure_ow_version) || {
            ddnsto_flow_error E_VERSION '无法识别当前路由器客户端版本' '请检查包管理器记录；不会强制覆盖'; return 2;
        }
    else
        for ensure_path in "$binary" "$service_path"; do
            [ ! -e "$ensure_path" ] && [ ! -L "$ensure_path" ] || {
                ddnsto_flow_error E_OWNERSHIP '发现未归属的历史安装或配置' '请先确认原安装来源；不会自动覆盖'; return 2;
            }
        done
        if [ -e "$config" ] || [ -L "$config" ]; then
            ddnsto_ow_reinstall_config || return $?
        fi
    fi
    ensure_ow_target=$(ddnsto_pinned_version standard) || return $?
    if [ -n "$ensure_current" ] && command -v ddnsto_openwrt_existing_zig >/dev/null 2>&1 && ddnsto_openwrt_existing_zig; then
        ensure_ow_target=$(ddnsto_pinned_version zig) || return $?
    fi
    ddnsto_ensure_decision "$ensure_current" "$ensure_ow_target" || return $?
    if [ "$ENSURE_ACTION" != start ]; then
        ddnsto_flow_note installing
        if [ "$ENSURE_ACTION" = install ]; then
            ddnsto_ensure_ow_install --action install --token "$ENSURE_TOKEN" || return $?
        else ddnsto_ensure_ow_install --action update || return $?; fi
    fi
    ddnsto_flow_note installed
    ddnsto_machine_locked ddnsto_ensure_ow_start || return $?
    ddnsto_flow_note started
    ddnsto_ensure_luci
}

ddnsto_ensure_ow_locked() {
    [ "${DDNSTO_ENSURE_ACTIVE:-0}" = 1 ] || return 0
    [ "${ACTION:-}" = update ] || return 0
    ddnsto_ensure_ow_account || return $?
    ensure_current=$(ddnsto_ensure_ow_version) || return 2
    ensure_order=$(ddnsto_version_order "$ensure_current" "$(ddnsto_pinned_version "${SELECTED_VERSION:-standard}")") || return 2
    [ "$ensure_order" != 1 ] || {
        ddnsto_flow_error E_VERSION '执行期间已安装版本变为更高版本' '请重新执行；不会降级'; return 2;
    }
}
