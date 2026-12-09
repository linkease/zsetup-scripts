# Standard-entry preflight: runs before native bootstrap, not inside its payload.
# Reuse the business filesystem checks; never remount DSM /tmp or chmod strangers.
ddnsto_entry_check_token() (
    # Byte-oriented validation before Rust env::args can reject malformed UTF-8.
    # Keep the caller's arguments unchanged and never print their contents.
    LC_ALL=C
    export LC_ALL
    case "$1" in
        ''|*[!a-zA-Z0-9_-]*)
            printf '%s\n' 'DDNSTO [E_TOKEN]：Token 为空或包含无效字符（可能有粘贴残留）；请从控制台重新复制完整 Token；尚未执行安装。' >&2
            return 2 ;;
    esac
)

ddnsto_entry_check_arguments() (
    while [ "$#" -gt 0 ]; do
        case "$1" in
            --token)
                shift
                ddnsto_entry_check_token "${1:-}" || return 2
                ;;
            --token=*) ddnsto_entry_check_token "${1#--token=}" || return 2 ;;
        esac
        shift
    done
)

ddnsto_entry_check_arguments "$@" || exit 2

ddnsto_entry_private_storage() {
    ddnsto_bootstrap_safe_ancestors "${1%/*}" &&
        ddnsto_bootstrap_private_dir "$1" || {
        printf '%s\n' 'DDNSTO: unsafe installer cache; check ownership/permissions or run as a DSM administrator; code=12' >&2
        return 12
    }
    WORK_ROOT=$1
    ZSETUP_ROOT=$WORK_ROOT
    ZSETUP_MANAGED_ROOT=$WORK_ROOT/managed
    ZSETUP_CACHE_DIR=$WORK_ROOT/installers
    export ZSETUP_ROOT ZSETUP_MANAGED_ROOT ZSETUP_CACHE_DIR
}

ddnsto_entry_storage() {
    DDNSTO_ENTRY_APPLIANCE=
    DDNSTO_ENTRY_LEGACY=0
    if [ -f /etc.defaults/VERSION ] && [ -x /usr/syno/bin/synopkg ]; then
        DDNSTO_ENTRY_APPLIANCE=synology
        if [ -n "${ZSETUP_ROOT:-}" ]; then
            ddnsto_entry_private_storage "$ZSETUP_ROOT"
        elif [ "$(id -u)" = 0 ]; then
            ddnsto_entry_private_storage /var/lib/ddnsto-installer
        else
            # DSM's home entry can be a symlink into the actual data volume.
            # Resolve it first, then validate every real ancestor.
            entry_home=$(CDPATH= cd -P -- "${HOME:?}" && pwd -P) || return 12
            ddnsto_entry_private_storage "$entry_home/.ddnsto-installer"
        fi
    elif [ -x /bin/nvram ] && [ -x /usr/bin/dbus ] && [ -d /koolshare ]; then
        DDNSTO_ENTRY_APPLIANCE=asus
        ddnsto_asus_storage || {
            printf '%s\n' 'DDNSTO: unsafe ASUS installer storage; check /jffs; code=12' >&2
            return 12
        }
        WORK_ROOT=$ASUS_STATE/entry-bootstrap
        ddnsto_asus_private_dir "$WORK_ROOT" || return 12
        ZSETUP_ROOT=$WORK_ROOT
        export ZSETUP_ROOT
        case "$(uname -r)" in 2.6.*) DDNSTO_ENTRY_LEGACY=1 ;; esac
    fi
}

ddnsto_entry_storage
