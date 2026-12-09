# Versioned, read-only rule runner. No service/config/permission mutations here.
# Records contain stable identifiers, not raw command output or credentials.
ddnsto_doctor_result() {
    case "$1" in ''|*[!A-Z0-9_]*) return 2 ;; esac
    case "$2" in pass|blocked|pending|repairable|repaired|failed) ;; *) return 2 ;; esac
    [ "$2" != blocked ] || DOCTOR_BLOCKED=$((DOCTOR_BLOCKED + 1))
    printf '[%s] %s：%s\n' "$1" "$2" "$3"
    [ -z "${DOCTOR_LOG:-}" ] || printf 'rule=%s state=%s\n' "$1" "$2" >> "$DOCTOR_LOG"
}

ddnsto_doctor_tools() {
    for doctor_tool do
        if type "$doctor_tool" >/dev/null 2>&1; then
            ddnsto_doctor_result CORE_TOOLS pass "可用：$doctor_tool"
        else
            ddnsto_doctor_result CORE_TOOLS blocked "缺少：$doctor_tool；请恢复固件组件或使用系统包管理器安装，不会自动换源"
            printf '只读检查：type %s\n' "$doctor_tool"
        fi
    done
}

ddnsto_doctor_quote() {
    # Reject terminal-control characters before generating a copyable command.
    case "$1" in *[![:print:]]*) return 2 ;; esac
    printf "'"; printf '%s' "$1" | sed "s/'/'\\\\''/g"; printf "'"
}

ddnsto_doctor_path() (
    # Subshell for traversal locals; caller counts the returned failure once.
    path=$1
    case "$path" in /*) ;; *) return 1 ;; esac
    while :; do
        [ ! -L "$path" ] || { printf '%s' "$path"; return 1; }
        if [ -e "$path" ]; then
            owner=$(ddnsto_stat -c %u "$path") || { printf '%s' "$path"; return 1; }
            mode=$(ddnsto_stat -c %a "$path") || { printf '%s' "$path"; return 1; }
            case "$mode" in [0-7][0-7][0-7]|[0-7][0-7][0-7][0-7]) ;; *) printf '%s' "$path"; return 1 ;; esac
            [ "$owner" = 0 ] || [ "$owner" = "$(id -u)" ] || { printf '%s' "$path"; return 1; }
            if [ "$((0$mode & 022))" != 0 ]; then
                [ -d "$path" ] && [ "$owner" = 0 ] && [ "$((0$mode & 01000))" != 0 ] || { printf '%s' "$path"; return 1; }
            fi
        fi
        [ "$path" != / ] || break
        path=${path%/*}; [ -n "$path" ] || path=/
    done
)

ddnsto_doctor_paths() {
    doctor_root_pending=0
    for doctor_path do
        if doctor_bad=$(ddnsto_doctor_path "$doctor_path"); then
            ddnsto_doctor_result CORE_PATH pass '安装路径归属及父目录检查通过'
        else
            if [ "${DOCTOR_ROOT_BLOCKED:-0}" = 1 ] && [ "$doctor_bad" = / ]; then
                if [ "$doctor_root_pending" = 0 ]; then
                    ddnsto_doctor_result CORE_PATH pending '路径检查受 OW_ROOT 阻塞；根目录问题仅计一次，修复后重新检查'
                    doctor_root_pending=1
                fi
                continue
            fi
            ddnsto_doctor_result CORE_PATH blocked '安装路径或父目录归属/权限不安全；未修改'
            doctor_quoted=$(ddnsto_doctor_quote "${doctor_bad:-$doctor_path}") || doctor_quoted=
            [ -z "$doctor_quoted" ] || printf '只读检查命令：ls -ldn %s\n' "$doctor_quoted"
        fi
    done
}

ddnsto_doctor_jq() {
    if command -v jq >/dev/null 2>&1; then
        ddnsto_doctor_result LINUX_JQ pass 'JSON 检查工具可用'
    else
        ddnsto_doctor_result LINUX_JQ blocked '需要 jq 验证已有账号或配置；不会自动安装系统组件'
        doctor_admin=
        if [ "$(id -u)" != 0 ]; then
            if command -v sudo >/dev/null 2>&1; then doctor_admin='sudo '
            else printf '%s\n' '请让管理员执行下面的系统依赖安装命令。'; fi
        fi
        if command -v apt-get >/dev/null 2>&1; then printf '手动修复（安装系统依赖）：%sapt-get install jq\n' "$doctor_admin"
        elif command -v dnf >/dev/null 2>&1; then printf '手动修复（安装系统依赖）：%sdnf install jq\n' "$doctor_admin"
        elif command -v yum >/dev/null 2>&1; then printf '手动修复（安装系统依赖）：%syum install jq\n' "$doctor_admin"
        fi
        printf '%s\n' '复查命令：jq --version'
    fi
}

ddnsto_doctor_collect() {
    DOCTOR_BLOCKED=0
    DOCTOR_ROOT_BLOCKED=0
    printf 'DDNSTO 自检：platform=%s；仅验证本地安装条件，不检查云端在线。\n' "$detected_platform"
    [ -z "${DOCTOR_LOG:-}" ] || printf 'schema=1 installer=%s platform=%s\n' "${DDNSTO_INSTALLER_VERSION:-standalone}" "$detected_platform" >> "$DOCTOR_LOG"
    ddnsto_doctor_tools sed awk df
    case "$detected_platform" in
        openwrt)
            ddnsto_doctor_tools uci ubus jsonfilter
            if command -v opkg >/dev/null 2>&1 || command -v apk >/dev/null 2>&1; then
                ddnsto_doctor_result OW_PACKAGE_MANAGER pass '包管理器可用'
            else ddnsto_doctor_result OW_PACKAGE_MANAGER blocked '缺少 opkg/apk；不会改为裸二进制安装'; fi
            if ddnsto_openwrt_repair_root; then ddnsto_doctor_result OW_ROOT pass '根目录权限正常'
            else DOCTOR_ROOT_BLOCKED=1; ddnsto_doctor_result OW_ROOT blocked '系统根目录需人工检查或修复，详见检查详情'; fi
            ddnsto_doctor_paths /etc/config/ddnsto /etc/init.d/ddnsto /usr/sbin/ddnstod
            ddnsto_doctor_result OW_LUCI pending '客户端启动后检查 LuCI；附加页面失败单独报告'
            ;;
        linux)
            if [ -d /run/systemd/system ] && command -v systemctl >/dev/null 2>&1; then
                ddnsto_doctor_result LINUX_SERVICE pass '使用 systemd'
                ddnsto_doctor_paths /etc/ddnsto/ddnsto-config.json "${installer_prefix:-/opt/linkease/ddnsto}"
                [ ! -e /etc/ddnsto/ddnsto-config.json ] || ddnsto_doctor_jq
            else
                ddnsto_doctor_result LINUX_SERVICE pass '使用用户目录进程模式；不保证重启恢复'
                ddnsto_doctor_paths "${HOME:-}/.local/share/ddnsto"
            fi
            case "$(uname -m)" in x86_64|amd64|aarch64|arm64) ddnsto_doctor_result CORE_ARCH pass '支持的架构' ;;
                *) ddnsto_doctor_result CORE_ARCH blocked 'Linux 架构未支持';; esac
            ;;
        macos)
            ddnsto_doctor_tools launchctl plutil tar shasum stat
            if [ "$(id -u)" = 0 ]; then ddnsto_doctor_result MAC_USER blocked '请使用图形登录用户，不要 sudo/root'
            elif launchctl print "gui/$(id -u)" >/dev/null 2>&1; then ddnsto_doctor_result MAC_SESSION pass '图形登录会话可用'
            else ddnsto_doctor_result MAC_SESSION blocked '请先在此 Mac 登录桌面后重新执行'; fi
            ddnsto_doctor_paths "$INSTALL_DIR" "$CONFIG_DIR" "$AGENTS_DIR"
            if [ -f "$AGENTS_DIR/com.ddnsto.client.plist" ]; then
                if plutil -lint "$AGENTS_DIR/com.ddnsto.client.plist" >/dev/null 2>&1; then ddnsto_doctor_result MAC_PLIST pass '服务文件语法有效'
                else ddnsto_doctor_result MAC_PLIST blocked '服务文件语法异常，归属确认前不覆盖'; fi
            fi
            ;;
        synology)
            if [ -x /usr/syno/bin/synopkg ]; then ddnsto_doctor_result DSM_TOOL pass '套件管理器可用'
            else ddnsto_doctor_result DSM_TOOL blocked '缺少 DSM 套件管理器'; fi
            ddnsto_doctor_paths /var/packages
            ddnsto_doctor_result DSM_PACKAGE pending 'DSM 版本、机型、套件归属和账号由套件事务复核；doctor 不提权'
            ;;
        asus)
            ddnsto_doctor_tools nvram dbus tar openssl curl
            if ddnsto_asus_anchor; then ddnsto_doctor_result ASUS_STORAGE pass 'JFFS 存储锚点检查通过'
            else ddnsto_doctor_result ASUS_STORAGE blocked 'JFFS 挂载或权限不符合已验证条件；不会自动修改'; fi
            ddnsto_doctor_result ASUS_CHANNEL pending '软件中心渠道、插件归属和账号由插件事务复核'
            ;;
        *) ddnsto_doctor_result CORE_PLATFORM blocked '未支持此环境；不会套用其他平台修复' ;;
    esac
    ddnsto_doctor_result ACCOUNT pending '账号、版本、空间预算和服务归属须在实际安装事务内复核；本次仅报告检查结果'
    printf '自检结束：阻塞项=%s；修复后重新运行原命令，按设备实际状态复查。\n' "$DOCTOR_BLOCKED"
    [ "$DOCTOR_BLOCKED" = 0 ]
}

ddnsto_doctor_entry() (
    set +x
    umask 077
    if [ "${detected_platform:-}" = asus ]; then
        ddnsto_asus_storage || { printf '%s\n' '[ASUS_STORAGE] blocked：无法创建私有诊断目录；未修改服务或配置' >&2; return 12; }
        doctor_report=$(ddnsto_asus_mktemp "$ASUS_STATE") || return 12
    else
        doctor_report=$(mktemp -d "${TMPDIR:-/tmp}/ddnsto-doctor.XXXXXX") || return 12
    fi
    DOCTOR_LOG=$doctor_report/checks.log
    doctor_rc=0
    ddnsto_doctor_collect || doctor_rc=2
    printf '脱敏自检记录：%s\n' "$DOCTOR_LOG"
    return "$doctor_rc"
)
