# Compatibility for the official flat Linux installation. Legacy JSON is data,
# not executable provenance. Never manufacture an old managed-version receipt.
ddnsto_legacy_data() {
    [ -f "$1" ] && [ ! -L "$1" ] || return 2
    [ "$(ddnsto_stat -c %u "$1")" = 0 ] && [ "$(ddnsto_stat -c %h "$1")" = 1 ] || return 2
    ddnsto_bootstrap_safe_ancestors "${1%/*}" || return 2
    legacy_size=$(wc -c < "$1") || return 2
    [ "$legacy_size" -gt 0 ] && [ "$legacy_size" -le 16384 ]
}

ddnsto_legacy_config() {
    ddnsto_legacy_data "$SERVICE_CONFIG" || return 2
    DDNSTO_EXPECTED_ACCOUNT="$ENSURE_TOKEN" jq -e -s '
      length == 1 and (.[0] | type == "object" and
      (keys - ["token", "routeridx", "supplierCode"] | length == 0) and
      (.token | type == "string" and length > 0) and
      .token == env.DDNSTO_EXPECTED_ACCOUNT and
      ((has("routeridx") | not) or (.routeridx | type == "number" and . >= 0 and . <= 2147483647 and floor == .)) and
      ((has("supplierCode") | not) or (.supplierCode | type == "string")))
    ' "$SERVICE_CONFIG" >/dev/null 2>&1
}

ddnsto_legacy_service() {
    legacy_load=$(ddnsto_managed_property LoadState) || return 2
    legacy_fragment=$(ddnsto_managed_property FragmentPath) || return 2
    legacy_active=$(ddnsto_managed_property ActiveState) || return 2
    SERVICE_HAD_UNIT=0; SERVICE_WAS_ACTIVE=0; SERVICE_WAS_ENABLED=0
    case "$legacy_load" in
        not-found)
            [ -z "$legacy_fragment" ] && [ "$legacy_active" = inactive ] || return 2
            [ ! -e "$SERVICE_UNIT" ] && [ ! -L "$SERVICE_UNIT" ] || return 2
            ;;
        loaded)
            [ "$legacy_fragment" = "$SERVICE_UNIT" ] && [ -f "$SERVICE_UNIT" ] && [ ! -L "$SERVICE_UNIT" ] || return 2
            [ "$("$ZSETUP_BIN" storage "$SERVICE_UNIT" get system_protected)" = true ] || return 2
            [ "$(wc -c < "$SERVICE_UNIT")" -le 16384 ] || return 2
            [ "$(ddnsto_managed_property NeedDaemonReload)" = no ] || return 2
            for legacy_property in DropInPaths ExecCondition ExecStartPre ExecStartPost ExecStop ExecStopPost ExecReload RootDirectory RootImage Environment User Group WorkingDirectory BindPaths BindReadOnlyPaths; do
                legacy_value=$(ddnsto_managed_property "$legacy_property") || return 2
                [ -z "$legacy_value" ] || return 2
            done
            legacy_value=$(ddnsto_managed_property EnvironmentFiles) || return 2
            case "$legacy_value" in
                '') ;;
                '/etc/sysconfig/com.linkease.ddnstoshell (ignore_errors=yes)')
                    [ ! -e /etc/sysconfig/com.linkease.ddnstoshell ] && [ ! -L /etc/sysconfig/com.linkease.ddnstoshell ] || return 2 ;;
                *) return 2 ;;
            esac
            legacy_value=$(ddnsto_managed_property ExecStart) || return 2
            case "$legacy_value" in
                "{ path=$LEGACY_BINARY ; argv[]=$LEGACY_BINARY run ; ignore_errors=no ; "*' }') ;;
                *) return 2 ;;
            esac
            [ -z "${legacy_value#*\}}" ] || return 2
            legacy_starts=0; legacy_section=
            while IFS= read -r legacy_line || [ -n "$legacy_line" ]; do
                case "$legacy_line" in
                    '['*']') legacy_section=$legacy_line ;;
                    ExecStart=*)
                        [ "$legacy_section" = '[Service]' ] || return 2
                        case "$legacy_line" in
                            "ExecStart=$LEGACY_BINARY run"|"ExecStart=$LEGACY_BINARY \"run\""|"ExecStart=\"$LEGACY_BINARY\" run"|"ExecStart=\"$LEGACY_BINARY\" \"run\"") ;;
                            *) return 2 ;;
                        esac
                        legacy_starts=$((legacy_starts + 1)) ;;
                esac
            done < "$SERVICE_UNIT"
            [ "$legacy_starts" = 1 ] || return 2
            SERVICE_HAD_UNIT=1
            case "$legacy_active" in active) SERVICE_WAS_ACTIVE=1 ;; inactive|failed) ;; *) return 2 ;; esac
            legacy_enabled=$(ddnsto_managed_property UnitFileState) || return 2
            case "$legacy_enabled" in enabled) SERVICE_WAS_ENABLED=1 ;; disabled) ;; *) return 2 ;; esac
            ;;
        *) return 2 ;;
    esac
}

ddnsto_legacy_register() {
    # No -u / -daemon: both rewrite routeridx and supplierCode in old clients.
    ddnsto_legacy_config || return 2
    # Publish a private validated snapshot atomically. chmod alone would leave
    # an unprivileged writer's already-open descriptor attached to live config.
    (SERVICE_CONFIG=$transaction_dir/old-config; ddnsto_legacy_config) || return 2
    installer_exec_native "$ZSETUP_BIN" capture -o "$SERVICE_CONFIG" --max-bytes 16384 -- cat "$transaction_dir/old-config" || return $?
    chmod 0600 "$SERVICE_CONFIG" || return 12
    if [ "$SERVICE_HAD_UNIT" = 1 ]; then
        ddnsto_managed_rewrite_unit || return $?
    else
        installer_service_escape_exec "${SERVICE_EXEC%/*}/.service-run"
        printf '[Unit]\nDescription=DDNSTO\nAfter=network-online.target\n[Service]\nType=simple\nExecStart=/bin/sh "%s"\nRestart=always\nRestartSec=5\n[Install]\nWantedBy=multi-user.target\n' "$service_escaped" > "$transaction_dir/legacy-new-unit" || return 12
        installer_exec_native "$ZSETUP_BIN" capture -o "$SERVICE_UNIT" --max-bytes 16384 -- cat "$transaction_dir/legacy-new-unit" || return $?
    fi
    ddnsto_linux_register_environment || return $?
    ddnsto_layout_activate
}

ddnsto_legacy_probe() {
    ddnsto_legacy_config || {
        ddnsto_flow_error E_LEGACY_CONFIG '旧配置无法安全迁移：账号不一致、字段不支持或文件归属异常' '请核对原账号；不会删除或覆盖旧配置'; return 2;
    }
    LEGACY_BINARY=/usr/local/bin/ddnsto
    ddnsto_legacy_service || {
        ddnsto_flow_error E_LEGACY_SERVICE '无法确认旧服务：systemd 查询失败、返回空值或存在自定义启动配置' '请提供 com.linkease.ddnstoshell.service 的状态及诊断记录；旧服务未修改'; return 2;
    }
    if [ -e "$LEGACY_BINARY" ] || [ -L "$LEGACY_BINARY" ]; then
        [ -f "$LEGACY_BINARY" ] && [ ! -L "$LEGACY_BINARY" ] && [ -x "$LEGACY_BINARY" ] &&
            [ "$("$ZSETUP_BIN" storage "$LEGACY_BINARY" get system_protected)" = true ] || {
            ddnsto_flow_error E_LEGACY_BINARY '旧客户端文件或路径权限不安全' '不会执行或覆盖该文件；请提供旧客户端路径及权限'; return 2;
        }
        legacy_version=$(installer_exec_native "$ZSETUP_BIN" run -- "$LEGACY_BINARY" -v) || return 2
        legacy_order=$(ddnsto_version_order "$legacy_version" "$(ddnsto_pinned_version standard linux)") || {
            ddnsto_flow_error E_VERSION '无法识别旧 Linux 客户端版本' '请提供旧客户端 -v 的结果；不会强制覆盖'; return 2;
        }
        [ "$legacy_order" != 1 ] || {
            ddnsto_flow_error E_VERSION '旧客户端版本高于当前推荐版本' '已保留旧安装，不执行降级'; return 2;
        }
    else
        [ "$SERVICE_HAD_UNIT" = 0 ] || return 2
    fi
    legacy_main=$(ddnsto_managed_property MainPID) || return 2
    case "$legacy_main" in ''|*[!0-9]*) return 2 ;; esac
    if [ "$SERVICE_WAS_ACTIVE" = 1 ]; then
        [ "$legacy_main" != 0 ] && [ "$(readlink "/proc/$legacy_main/exe")" = "$LEGACY_BINARY" ] || return 2
    else [ "$legacy_main" = 0 ] || return 2; fi
    # Do not kill by process name. Only the authenticated systemd unit can be
    # stopped/restarted transactionally; unrelated foreground daemons conflict.
    for legacy_proc in /proc/[0-9]*/comm; do
        [ -f "$legacy_proc" ] || continue
        legacy_name=$(cat "$legacy_proc" 2>/dev/null) || continue
        case "$legacy_name" in ddnsto|ddnstod) ;; *) continue ;; esac
        legacy_pid=${legacy_proc%/comm}; legacy_pid=${legacy_pid##*/}
        [ "$legacy_pid" = "$legacy_main" ] || {
            ddnsto_flow_error E_LEGACY_PROCESS '发现不属于已确认 systemd 服务的 DDNSTO 进程' '请提供该进程的可执行文件路径及启动来源；不会按名称强杀进程'; return 2;
        }
    done
    LEGACY_BOOT=${SERVICE_CONFIG%/*}/.ddnsto_boot.cfg
    if [ -e "$LEGACY_BOOT" ] || [ -L "$LEGACY_BOOT" ]; then
        ddnsto_legacy_data "$LEGACY_BOOT" || return 2
    fi
    [ "${BUSINESS_ENV:-production}" = production ] || {
        ddnsto_flow_error E_ENV '旧 Linux 安装首次接管只支持原正式业务环境' '请先完成接管，再单独切换业务环境'; return 2;
    }
}

ddnsto_legacy_before_activate() {
    # Revalidate after downloading, before the first stop or permission change.
    ddnsto_legacy_probe || return $?
    cmp -s "$SERVICE_CONFIG" "$transaction_dir/old-config" || return 2
    if [ "$SERVICE_HAD_UNIT" = 1 ]; then cmp -s "$SERVICE_UNIT" "$transaction_dir/old-unit" || return 2; fi
    [ ! -e "$INSTALLER_PREFIX/.managed" ] && [ ! -L "$INSTALLER_PREFIX/.managed" ] || return 2
    (set -C; printf 'ddnsto\n' > "$INSTALLER_PREFIX/.managed") || return 12
    LEGACY_MARKER_CREATED=1
    # Shared activation sets this after stop; legacy recovery must also run
    # if stopping the old daemon partially succeeds and returns failure.
    SERVICE_CHANGED=1
}

ddnsto_legacy_cleanup() {
    if [ "$SERVICE_CHANGED" = 1 ]; then
        installer_service_manager stop || return 1
        case "$(ddnsto_managed_property ActiveState)" in inactive|failed) ;; *) return 1 ;; esac
        ddnsto_layout_restore || return 1
    fi
    installer_service_cleanup || return 1
    if [ "$LEGACY_MARKER_CREATED" = 1 ] && [ "$SERVICE_GOOD" != 1 ]; then
        [ ! -L "$INSTALLER_PREFIX/.managed" ] && [ "$(cat "$INSTALLER_PREFIX/.managed")" = ddnsto ] || return 1
        rm -f "$INSTALLER_PREFIX/.managed" || return 1
    fi
    if [ "${DDNSTO_GLOBAL_HELD:-0}" = 1 ]; then
        ddnsto_managed_lock_owner "$DDNSTO_GLOBAL_LOCK" || return 1
        rm -f "$DDNSTO_GLOBAL_LOCK/owner" && rmdir "$DDNSTO_GLOBAL_LOCK" || return 1
        DDNSTO_GLOBAL_HELD=0
    fi
}

ddnsto_legacy_alias_prepare() {
    SERVICE_COMMAND="${HOME:?}/.local/bin/ddnsto"; SERVICE_ALIAS_USER=
    case "${SUDO_UID:-0}" in ''|*[!0-9]*) return 2 ;; esac
    if [ "${SUDO_UID:-0}" != 0 ]; then
        command -v getent >/dev/null 2>&1 && command -v runuser >/dev/null 2>&1 || return 2
        installer_exec_native "$ZSETUP_BIN" capture -o "$transaction_dir/passwd" --max-bytes 4096 --timeout 5s -- getent passwd "$SUDO_UID" || return 2
        IFS=: read -r service_user service_pass service_uid service_gid service_gecos service_home service_shell < "$transaction_dir/passwd" || return 2
        [ "$service_uid" = "$SUDO_UID" ] && [ "$service_uid" != 0 ] && [ -n "$service_user" ] || return 2
        installer_valid_directory "$service_home" || return 2
        SERVICE_ALIAS_USER=$service_user; SERVICE_COMMAND="$service_home/.local/bin/ddnsto"
    else
        [ "$("$ZSETUP_BIN" storage "${SERVICE_COMMAND%/*}" get system_protected)" = true ] || return 2
        if [ -e "$SERVICE_COMMAND" ] || [ -L "$SERVICE_COMMAND" ]; then
            [ -L "$SERVICE_COMMAND" ] && [ "$(readlink "$SERVICE_COMMAND")" = "$INSTALLER_PREFIX/current/bin/ddnsto" ] || return 2
        fi
    fi
}

ddnsto_legacy_migrate() {
    installer_require_root || return $?
    LINUX_VARIANT=standard
    case "${FORCE_VERSION:-}" in ''|standard) ;; *)
        ddnsto_flow_error E_PRODUCT '旧标准版接管不同时切换产品类型' '请先完成旧安装迁移'; return 2 ;;
    esac
    DDNSTO_VERSION=$(ddnsto_pinned_version standard linux) || return 2
    installer_policy ddnsto || return $?
    installer_preflight ddnsto system "$INSTALLER_REQUIRED_BYTES" 1 || return $?
    [ "$INSTALLER_SCOPE" = system ] || return 2
    for legacy_target in "$INSTALLER_PREFIX" "$INSTALLER_PREFIX/versions" "$INSTALLER_WORK_ROOT" "$SERVICE_UNIT"; do
        [ "$("$ZSETUP_BIN" storage "$legacy_target" get system_protected)" = true ] || return 12
    done
    SERVICE_OLD=; SERVICE_CHANGED=0; SERVICE_NEW_VERSION=0; SERVICE_CANDIDATE=; SERVICE_GOOD=0
    SERVICE_DEST_LOCK_HELD=0; SERVICE_CONFIG_TOUCHED=0; SERVICE_HAD_CONFIG=1
    LEGACY_MARKER_CREATED=0; LAYOUT_READY=0; LAYOUT_CHANGED=0
    LEGACY_BOOT=${SERVICE_CONFIG%/*}/.ddnsto_boot.cfg
    SERVICE_COMMAND="${HOME:?}/.local/bin/ddnsto"; SERVICE_ALIAS_USER=
    mkdir -p "$INSTALLER_PREFIX/versions" || return 12
    installer_transaction_begin || return $?
    INSTALLER_CLEANUP_HOOK=ddnsto_legacy_cleanup
    ddnsto_legacy_alias_prepare || return $?
    legacy_lock_rc=0
    ddnsto_service_lock || legacy_lock_rc=$?
    INSTALLER_CLEANUP_HOOK=ddnsto_legacy_cleanup
    [ "$legacy_lock_rc" = 0 ] || return "$legacy_lock_rc"
    [ ! -e "$INSTALLER_PREFIX/.managed" ] && [ ! -L "$INSTALLER_PREFIX/.managed" ] &&
        [ ! -e "$INSTALLER_PREFIX/current" ] && [ ! -L "$INSTALLER_PREFIX/current" ] || return 2
    mkdir "$INSTALLER_PREFIX/.service-lock" || return 2
    SERVICE_DEST_LOCK_HELD=1
    printf '%s\n' "$$" > "$INSTALLER_PREFIX/.service-lock/owner" || return 12
    ddnsto_legacy_probe || return $?
    cp -p "$SERVICE_CONFIG" "$transaction_dir/old-config" || return 12
    if [ "$SERVICE_HAD_UNIT" = 1 ]; then cp -p "$SERVICE_UNIT" "$transaction_dir/old-unit" || return 12; fi
    ddnsto_layout_prepare || return $?
    LINUX_VARIANT=standard; ACTION=install; TOKEN=$ENSURE_TOKEN
    status 'DDNSTO：检测到旧 Linux 安装，正在保留账号和设备身份并迁移服务…'
    ddnsto_flow_note installing
    ddnsto_linux || return $?
    installer_transaction_finish || return $?
    ddnsto_flow_note installed
    ddnsto_flow_note started
}
