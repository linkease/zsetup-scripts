# Fixed system command and fixed service data for migrated standard clients.
# Backups belong to the existing transaction; no old executable stays on PATH.
ddnsto_layout_paths() {
    LAYOUT_ALIAS=/usr/local/bin/ddnsto
    LAYOUT_RUNTIME=${SERVICE_CONFIG%/*}/.ddnsto-standard.yaml
    LAYOUT_BOOT=${SERVICE_CONFIG%/*}/.ddnsto_boot.cfg
}

ddnsto_layout_wrapper() {
    installer_service_replace "$INSTALLER_PREFIX/current/bin/ddnsto" "'" "'\\''"
    layout_exec=$service_replaced
    installer_service_replace "${SERVICE_CONFIG%/*}/.ddnsto-standard.yaml" "'" "'\\''"
    printf '#!/bin/sh\nexec '\''%s'\'' run --config '\''%s'\''\n' "$layout_exec" "$service_replaced"
}

ddnsto_layout_enabled() (
    ddnsto_layout_paths
    [ -f "$INSTALLER_PREFIX/current/bin/.service-run" ] || exit 1
    [ "$(cat "$INSTALLER_PREFIX/current/bin/.service-run")" = "$(ddnsto_layout_wrapper)" ]
)

ddnsto_layout_snapshot() {
    layout_path=$1
    layout_slot=$LAYOUT_BACKUP/$LAYOUT_COUNT
    printf '%s\n' "$layout_path" > "$layout_slot.path" || return 12
    if [ -e "$layout_path" ] || [ -L "$layout_path" ]; then
        [ -f "$layout_path" ] || [ -L "$layout_path" ] || return 2
        cp -pP "$layout_path" "$layout_slot.file" || return 12
    fi
    LAYOUT_COUNT=$((LAYOUT_COUNT + 1))
}

ddnsto_layout_identity() {
    LAYOUT_SOURCE=
    for layout_boot do
        [ -e "$layout_boot" ] || [ -L "$layout_boot" ] || continue
        ddnsto_legacy_data "$layout_boot" || return 2
        if [ -n "$LAYOUT_SOURCE" ] && ! cmp -s "$LAYOUT_SOURCE" "$layout_boot"; then
            ddnsto_error 'E_IDENTITY_CONFLICT: multiple different boot records; no identity was replaced'
            return 2
        fi
        LAYOUT_SOURCE=$layout_boot
    done
}

ddnsto_layout_prepare() {
    ddnsto_layout_paths
    LAYOUT_CHANGED=0; LAYOUT_READY=0; LAYOUT_COUNT=0; LAYOUT_SOURCE=
    [ "$("$ZSETUP_BIN" storage "${LAYOUT_ALIAS%/*}" get system_protected)" = true ] || return 12
    if [ -L "$LAYOUT_ALIAS" ]; then
        [ "$(readlink "$LAYOUT_ALIAS")" = "$INSTALLER_PREFIX/current/bin/ddnsto" ] || return 2
    elif [ -e "$LAYOUT_ALIAS" ]; then
        [ "${DDNSTO_LEGACY_MIGRATION:-0}" = 1 ] && [ -f "$LAYOUT_ALIAS" ] &&
            [ "$("$ZSETUP_BIN" storage "$LAYOUT_ALIAS" get system_protected)" = true ] || return 2
    fi
    [ ! -L "$LAYOUT_RUNTIME" ] && { [ ! -e "$LAYOUT_RUNTIME" ] || [ -f "$LAYOUT_RUNTIME" ]; } || return 2
    [ "$("$ZSETUP_BIN" storage "$LAYOUT_RUNTIME" get system_protected)" = true ] || return 12
    # Refuse divergent records instead of choosing one silently. The shared
    # /tmp fallback is data only, never executed; root ownership is mandatory.
    set -- "$LAYOUT_BOOT"
    if [ "${DDNSTO_LEGACY_MIGRATION:-0}" = 1 ]; then
        set -- "$@" "${LAYOUT_ALIAS%/*}/.ddnsto_boot.cfg" /tmp/.ddnsto_boot.cfg
    fi
    ddnsto_layout_identity "$@" || return $?
    LAYOUT_BACKUP=$(mktemp -d "$transaction_dir/layout.XXXXXX") || return 12
    for layout_path in "$LAYOUT_ALIAS" "$LAYOUT_RUNTIME" "$@"; do
        ddnsto_layout_snapshot "$layout_path" || return $?
    done
    if [ -n "$LAYOUT_SOURCE" ]; then cp -p "$LAYOUT_SOURCE" "$LAYOUT_BACKUP/identity" || return 12; fi
    LAYOUT_READY=1
}

ddnsto_layout_render() {
    # JSON is authoritative; JSON-quoted scalar values are also valid YAML.
    jq -e -s 'length == 1 and (.[0] | type == "object" and
      (.token | type == "string" and length > 0) and
      ((has("routeridx") | not) or (.routeridx | type == "number" and . >= 0 and . <= 2147483647 and floor == .)) and
      ((has("supplierCode") | not) or (.supplierCode | type == "string")))' "$SERVICE_CONFIG" >/dev/null || return 2
    jq -er --arg boot "$LAYOUT_BOOT" --arg logs "${SERVICE_CONFIG%/*}/logs" '
      "userToken: " + (.token | tojson),
      "routerIdx: " + ((.routeridx // 0) | tostring),
      "supplierCode: " + ((.supplierCode // "") | tojson),
      "bootConfigPath: " + ($boot | tojson),
      "logPath: " + ($logs | tojson)
    ' "$SERVICE_CONFIG"
}

ddnsto_layout_refresh() {
    ddnsto_layout_paths
    [ ! -L "$LAYOUT_RUNTIME" ] && [ "$("$ZSETUP_BIN" storage "$LAYOUT_RUNTIME" get system_protected)" = true ] || return 12
    ddnsto_layout_render > "$transaction_dir/layout-runtime" || return 2
    installer_exec_native "$ZSETUP_BIN" capture -o "$LAYOUT_RUNTIME" --max-bytes 32768 -- cat "$transaction_dir/layout-runtime" || return $?
    chmod 0600 "$LAYOUT_RUNTIME"
}

ddnsto_layout_activate() {
    [ "${LAYOUT_READY:-0}" = 1 ] || return 2
    if [ "${DDNSTO_LEGACY_MIGRATION:-0}" = 1 ]; then
        # The old service is now stopped. Capture its last data writes, not a
        # snapshot taken before the potentially long artifact download.
        ddnsto_layout_identity "$LAYOUT_BOOT" "${LAYOUT_ALIAS%/*}/.ddnsto_boot.cfg" /tmp/.ddnsto_boot.cfg || return $?
        layout_index=2
        while [ "$layout_index" -lt "$LAYOUT_COUNT" ]; do
            layout_slot=$LAYOUT_BACKUP/$layout_index
            IFS= read -r layout_path < "$layout_slot.path" || return 12
            if [ -f "$layout_path" ]; then cp -p "$layout_path" "$layout_slot.file" || return 12
            else rm -f "$layout_slot.file" || return 12; fi
            layout_index=$((layout_index + 1))
        done
        if [ -n "$LAYOUT_SOURCE" ]; then cp -p "$LAYOUT_SOURCE" "$LAYOUT_BACKUP/identity" || return 12
        else rm -f "$LAYOUT_BACKUP/identity" || return 12; fi
    fi
    ddnsto_layout_snapshot "${SERVICE_EXEC%/*}/.service-run" || return $?
    LAYOUT_CHANGED=1
    if [ "${DDNSTO_LEGACY_MIGRATION:-0}" = 1 ] && [ -f "$LAYOUT_BACKUP/identity" ]; then
        installer_exec_native "$ZSETUP_BIN" capture -o "$LAYOUT_BOOT" --max-bytes 16384 -- cat "$LAYOUT_BACKUP/identity" || return $?
        chmod 0600 "$LAYOUT_BOOT" || return 12
        set --
        if [ "${DDNSTO_LEGACY_MIGRATION:-0}" = 1 ]; then
            set -- "${LAYOUT_ALIAS%/*}/.ddnsto_boot.cfg" /tmp/.ddnsto_boot.cfg
        fi
        for layout_old_boot do
            if [ -e "$layout_old_boot" ]; then
                [ ! -L "$layout_old_boot" ] && cmp -s "$layout_old_boot" "$LAYOUT_BACKUP/identity" || return 2
                rm -f "$layout_old_boot" || return 12
            fi
        done
    fi
    ddnsto_layout_refresh || return $?
    ddnsto_layout_wrapper > "$transaction_dir/layout-wrapper" || return 12
    installer_exec_native "$ZSETUP_BIN" capture -o "${SERVICE_EXEC%/*}/.service-run" --max-bytes 4096 -- cat "$transaction_dir/layout-wrapper" || return $?
    chmod 0755 "${SERVICE_EXEC%/*}/.service-run" || return 12
    layout_link="$LAYOUT_ALIAS.installing.$$"
    ln -s "$INSTALLER_PREFIX/current/bin/ddnsto" "$layout_link" || return 12
    mv -fT "$layout_link" "$LAYOUT_ALIAS" || { rm -f "$layout_link"; return 12; }
}

ddnsto_layout_uninstall() {
    [ "${LAYOUT_READY:-0}" = 1 ] || return 2
    [ -L "$LAYOUT_ALIAS" ] && [ "$(readlink "$LAYOUT_ALIAS")" = "$INSTALLER_PREFIX/current/bin/ddnsto" ] || return 2
    LAYOUT_CHANGED=1
    rm -f "$LAYOUT_ALIAS"
}

ddnsto_layout_restore() {
    [ "${LAYOUT_CHANGED:-0}" = 1 ] && [ "${SERVICE_GOOD:-0}" != 1 ] || return 0
    layout_index=0
    while [ "$layout_index" -lt "$LAYOUT_COUNT" ]; do
        layout_slot=$LAYOUT_BACKUP/$layout_index
        IFS= read -r layout_path < "$layout_slot.path" || return 1
        if [ -e "$layout_slot.file" ] || [ -L "$layout_slot.file" ]; then
            cp -pP "$layout_slot.file" "$layout_path.restore.$$" || return 1
            mv -fT "$layout_path.restore.$$" "$layout_path" || return 1
        else
            [ ! -d "$layout_path" ] || return 1
            rm -f "$layout_path" || return 1
        fi
        layout_index=$((layout_index + 1))
    done
    LAYOUT_CHANGED=0
}
