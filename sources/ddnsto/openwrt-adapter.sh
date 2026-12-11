# OpenWrt owns its package files and procd service, not a Linux systemd unit.
# Plan from reviewed, digest-bound package sizes before the common transaction.
# Include all three packages, a compressed PM scratch copy, 4 MiB for package
# database/config/metadata work, and the shared 10% + 8 MiB reserve. With proven
# tmpfs scratch, persistent storage excludes downloads; temporary storage keeps
# the full peak. Existing files/caches reduce free space; never credit deletion.
# Diagnose the merged root inode; emit manual advice only for audited layouts.
# Never change system-root permissions or weaken ancestor validation.
ddnsto_openwrt_root_reject() (
    # Only filesystem metadata from fixed probes, never config contents or argv.
    observed=${3:-unknown}
    case "$observed" in *[!a-zA-Z0-9_./:=,-]*) observed=unprintable ;; esac
    [ "${#observed}" -le 160 ] || observed=oversized
    detail="root_layout check=$1 path=$2 observed=$observed"
    printf '检查详情：%s\n' "$detail" >&2
    if [ -n "${DDNSTO_FLOW_DIR:-}" ]; then
        printf '%s\n' "$detail" > "$DDNSTO_FLOW_DIR/protection"
        printf '%s\n' "$detail" >> "$DDNSTO_FLOW_DIR/events.log"
    fi
    return 1
)

ddnsto_openwrt_root_evidence() (
    caller=$(id -u)
    [ "$caller" = 0 ] || { ddnsto_openwrt_root_reject caller / "$caller"; return 1; }
    [ -f "/etc/openwrt_release" ] && [ ! -L "/etc/openwrt_release" ] || { ddnsto_openwrt_root_reject release /etc/openwrt_release missing_or_symlink; return 1; }
    for marker in "/.dockerenv" "/run/.containerenv"; do
        [ ! -e "$marker" ] || { ddnsto_openwrt_root_reject container "$marker" present; return 1; }
    done
    pid1=$(cat "/proc/1/comm" 2>/dev/null) || pid1=unreadable
    [ "$pid1" = procd ] || { ddnsto_openwrt_root_reject pid1 /proc/1/comm "$pid1"; return 1; }
    for map in "/proc/self/uid_map" "/proc/self/gid_map"; do
        set -f
        set -- $(cat "$map")
        [ "$#" = 3 ] && [ "$1:$2:$3" = 0:0:4294967295 ] || { ddnsto_openwrt_root_reject identity_map "$map" "${1:-missing}:${2:-missing}:${3:-missing}"; return 1; }
    done
    for path in "/rom" "/overlay" "/overlay/work" "/etc" "/etc/config" "/etc/init.d" "/usr" "/usr/sbin" "/bin" "/sbin"; do
        [ -d "$path" ] && [ ! -L "$path" ] || { ddnsto_openwrt_root_reject directory_type "$path" not_real_directory; return 1; }
        path_uid=$(ddnsto_stat -c %u "$path") || path_uid=unreadable
        [ "$path_uid" = 0 ] || { ddnsto_openwrt_root_reject directory_owner "$path" "$path_uid"; return 1; }
        path_mode=$(ddnsto_stat -c %a "$path") || path_mode=unreadable
        case "$path_mode" in [0-7][0-7][0-7]|[0-7][0-7][0-7][0-7]) ;; *) ddnsto_openwrt_root_reject directory_mode "$path" "$path_mode"; return 1 ;; esac
        [ "$((0$path_mode & 0022))" = 0 ] || { ddnsto_openwrt_root_reject directory_mode "$path" "$path_mode"; return 1; }
    done
    [ -d "/overlay/upper" ] && [ ! -L "/overlay/upper" ] || { ddnsto_openwrt_root_reject upper_type /overlay/upper not_real_directory; return 1; }
    upper_uid=$(ddnsto_stat -c %u "/overlay/upper") || upper_uid=unreadable
    upper_mode=$(ddnsto_stat -c %a "/overlay/upper") || upper_mode=unreadable
    [ "$upper_uid:$upper_mode" = "$root_uid:$root_mode" ] || { ddnsto_openwrt_root_reject upper_match /overlay/upper "$upper_uid:$upper_mode"; return 1; }
    [ -r "/proc/self/mountinfo" ] || { ddnsto_openwrt_root_reject mountinfo /proc/self/mountinfo unreadable; return 1; }
    roots=0; roms=0
    while read -r mid parent dev mount_root point options rest; do
        case "$point" in /|/rom) ;; *) continue ;; esac
        [ "$mount_root" = / ] || { ddnsto_openwrt_root_reject mount_root "$point" "$mount_root"; return 1; }
        set -f
        set -- $rest
        while [ "$#" -gt 0 ] && [ "$1" != - ]; do shift; done
        [ "$#" = 4 ] || { ddnsto_openwrt_root_reject mount_fields "$point" "$#"; return 1; }
        if [ "$point" = / ]; then
            roots=$((roots + 1))
            [ "$2:$3" = overlay:overlayfs:/overlay ] || { ddnsto_openwrt_root_reject root_filesystem / "$2:$3"; return 1; }
            case ",$options," in *,rw,*) ;; *) ddnsto_openwrt_root_reject root_options / "$options"; return 1 ;; esac
            old_ifs=$IFS; IFS=,; set -- $4; IFS=$old_ifs
            lower=0; upper=0; work=0
            for option do
                case "$option" in
                    lowerdir=/) lower=$((lower + 1)) ;;
                    upperdir=/overlay/upper) upper=$((upper + 1)) ;;
                    workdir=/overlay/work) work=$((work + 1)) ;;
                    lowerdir=*|upperdir=*|workdir=*) ddnsto_openwrt_root_reject overlay_option / "$option"; return 1 ;;
                esac
            done
            [ "$lower:$upper:$work" = 1:1:1 ] || { ddnsto_openwrt_root_reject overlay_paths / "$lower:$upper:$work"; return 1; }
        else
            roms=$((roms + 1))
            [ "$2" = squashfs ] || { ddnsto_openwrt_root_reject rom_filesystem /rom "$2"; return 1; }
            # mountinfo separates per-mount flags (options) from superblock
            # flags ($4). OpenWrt can expose /rom as rw,relatime while its
            # squashfs superblock remains read-only. Do not conflate them.
            case ",$4," in *,rw,*) ddnsto_openwrt_root_reject rom_super_options /rom "$4"; return 1 ;;
                *,ro,*) ;; *) ddnsto_openwrt_root_reject rom_super_options /rom "$4"; return 1 ;; esac
        fi
    done < "/proc/self/mountinfo"
    [ "$roots:$roms" = 1:1 ] || { ddnsto_openwrt_root_reject mount_count /proc/self/mountinfo "$roots:$roms"; return 1; }
)

ddnsto_openwrt_repair_root() (
    root_uid=$(ddnsto_stat -c %u "/") || return 2
    root_mode=$(ddnsto_stat -c %a "/") || return 2
    # Preserve already protected roots, including deliberately private modes.
    case "$root_mode" in
        [0-7][0-7][0-7]|[0-7][0-7][0-7][0-7])
            if [ "$root_uid" = 0 ] && [ "$((0$root_mode & 0022))" = 0 ]; then return 0; fi ;;
    esac
    if [ "$root_mode" != 775 ]; then
        ddnsto_openwrt_root_reject root_mode / "$root_mode" || :
        ddnsto_flow_error E_ROOT_LAYOUT '根目录权限不属于已验证的修复场景' '未修改根目录或 DDNSTO 配置；请提供检查详情'; return 2
    fi
    if ! ddnsto_openwrt_root_evidence; then
        printf '%s\n' '只读诊断：ls -ldn / /rom /overlay /overlay/upper /overlay/work /etc /etc/config /usr /bin /sbin' "只读诊断：awk '\$5 == \"/\" || \$5 == \"/rom\" {print}' /proc/self/mountinfo" >&2
        ddnsto_flow_error E_ROOT_LAYOUT '根目录所有者或权限异常，未能确认可提供修复指引的 OpenWrt Overlay 结构' '未修改根目录或 DDNSTO 配置；请提供检查详情'; return 2
    fi
    # System-root ownership is an operator decision, never an installer repair.
    manual='系统级手动修复（只改根目录自身，不递归）：chown 0:0 / && chmod 0755 /'
    printf '%s\n' "$manual" '复查：ls -ldn / /overlay/upper；应为 0:0、drwxr-xr-x，然后重跑原安装命令。' >&2
    if [ -n "${DDNSTO_FLOW_DIR:-}" ]; then
        printf '%s\n' "$manual" '复查：ls -ldn / /overlay/upper；确认后重新执行原命令。' > "$DDNSTO_FLOW_DIR/manual"
    fi
    ddnsto_flow_error E_ROOT_MANUAL '已识别根目录权限异常；系统级修改需要人工执行' '请阅读手动修复命令；脚本未修改根目录或配置'
    return 2
)

ddnsto_luci_select() {
    LUCI_LEGACY=0
    LUCI_APP_PATH="openwrt/luci-app-ddnsto.$pkg_ext"
    LUCI_LANGUAGE_PATH="openwrt/luci-i18n-ddnsto-zh-cn.$pkg_ext"
    if [ "$package_manager" = opkg ] && [ -s /usr/lib/lua/luci/cbi.lua ]; then
        ow_packages=$(ddnsto_ow_packages) || return 2
        if ! ddnsto_ow_has_package luci-lua-runtime; then
            LUCI_LEGACY=1
            LUCI_APP_PATH=openwrt/backup/luci-app-ddnsto.ipk
            # The legacy page embeds Chinese text. The modern translation
            # package is not required and may pull in the modern UI package.
            LUCI_LANGUAGE_PATH=
        fi
    fi
}

# Bound flash cost to the reviewed package plus package database rewrites.
# Download, extraction and package-manager scratch remain in verified tmpfs.
ddnsto_openwrt_database_bytes() (
    total=16384 # new package records, config and directory metadata
    case "$package_manager" in
        apk) set -- /lib/apk/db/installed /lib/apk/db/scripts.tar.gz /lib/apk/db/triggers /etc/apk/world ;;
        opkg) set -- /usr/lib/opkg/status ;;
        *) return 12 ;;
    esac
    for db do
        [ ! -L "$db" ] || return 12
        [ -e "$db" ] || continue
        [ -f "$db" ] || return 12
        size=$(wc -c < "$db") || return 12
        set -f; set -- $size
        [ "$#" = 1 ] || return 12
        case "$1" in ''|*[!0-9]*) return 12 ;; esac
        [ "$1" -le 8388608 ] || return 12
        total=$((total + (($1 + 4095) / 4096) * 4096))
    done
    printf '%s\n' "$total"
)

ddnsto_openwrt_existing_zig() (
    command -v ddnsto_openwrt_zig_sha >/dev/null 2>&1 || return 1
    [ -n "${ZSETUP_BIN:-}" ] || return 1
    zig_binary=${DDNSTO_OPENWRT_BIN_PATH:-/usr/sbin/ddnstod}
    [ -f "$zig_binary" ] && [ ! -L "$zig_binary" ] || return 1
    zig_expected=$(ddnsto_openwrt_zig_sha "$arch") || return 1
    zig_actual=$("$ZSETUP_BIN" checksum "$zig_binary" 2>/dev/null) || return 1
    [ "$zig_actual" != "$zig_expected" ] || return 0
    command -v ddnsto_openwrt_legacy_zig_sha >/dev/null 2>&1 || return 1
    zig_legacy=$(ddnsto_openwrt_legacy_zig_sha "$arch") || return 1
    [ "$zig_actual" = "$zig_legacy" ]
)

ddnsto_openwrt_budget() {
    version_num=$(ddnsto_pinned_version "$SELECTED_VERSION") || return $?
    version_folder=$SELECTED_VERSION
    [ "$SELECTED_VERSION" != zig ] || version_folder=lite
    [ "$pkg_ext" != apk ] || version_folder="$version_folder-apk"
    relative_folder="openwrt/$version_folder/$version_num"
    main_package="ddnsto_$package_arch.$pkg_ext"
    ui_package="luci-app-ddnsto.$pkg_ext"
    language_package="luci-i18n-ddnsto-zh-cn.$pkg_ext"
    ddnsto_luci_select || return $?
    if [ "$SELECTED_VERSION" = zig ]; then LUCI_APP_PATH=; LUCI_LANGUAGE_PATH=; fi
    OW_DOWNLOAD_BYTES=0; OW_EXPANDED_BYTES=0
    for ow_budget_path in "$relative_folder/$main_package" "$LUCI_APP_PATH" "$LUCI_LANGUAGE_PATH"; do
        [ -n "$ow_budget_path" ] || continue
        ow_sizes=$(ddnsto_pinned_package_sizes "$ow_budget_path") || return 11
        set -- $ow_sizes
        [ "$#" = 2 ] || return 11
        for ow_size in "$@"; do
            case "$ow_size" in ''|0*|*[!0-9]*) return 11 ;; esac
            [ "${#ow_size}" -le 9 ] && [ "$ow_size" -le 134217728 ] || return 11
        done
        OW_DOWNLOAD_BYTES=$((OW_DOWNLOAD_BYTES + $1))
        OW_EXPANDED_BYTES=$((OW_EXPANDED_BYTES + $2))
    done
    installer_space_budget "$OW_DOWNLOAD_BYTES" "$OW_EXPANDED_BYTES" "$OW_DOWNLOAD_BYTES" 4194304 || return $?
    OW_REQUIRED_BYTES=$INSTALLER_REQUIRED_BYTES
    OW_TEMP_REQUIRED_BYTES=$OW_REQUIRED_BYTES
    if [ "${OW_TMP_MODE:-0}" = 1 ]; then
        installer_space_budget 0 "$OW_EXPANDED_BYTES" 0 4194304 || return $?
        OW_REQUIRED_BYTES=$INSTALLER_REQUIRED_BYTES
    fi
    if [ "$SELECTED_VERSION" = zig ]; then
        [ "${OW_TMP_MODE:-0}" = 1 ] || return 12
        OW_DATABASE_BYTES=$(ddnsto_openwrt_database_bytes) || return 12
        OW_REQUIRED_BYTES=$((OW_EXPANDED_BYTES + OW_DATABASE_BYTES + 65536))
        OW_LOWSPACE=1
    fi
}

ddnsto_openwrt_plan() {
    OW_TMP_MODE=0; OW_LOWSPACE=0; OW_REINSTALL=0
    # Custom work paths retain their established persistent-storage contract.
    # Only a proven separate memory filesystem receives the split budget.
    if [ -z "${installer_work_dir:-${ZSETUP_WORK_DIR:-}}" ] &&
        [ "$("$ZSETUP_BIN" storage /tmp get memory_backed 2>/dev/null)" = true ]; then
        OW_TMP_MODE=1
    fi
    case "$package_manager" in opkg) pkg_ext=ipk ;; apk) pkg_ext=apk ;; *) return 2 ;; esac
    case "$arch" in
        x86_64|aarch64|mipsel) package_arch=$arch ;;
        armv7|arm) package_arch=arm ;;
        *) return 2 ;;
    esac
    SELECTED_VERSION=${FORCE_VERSION:-}
    if [ -z "$SELECTED_VERSION" ]; then
        mem_mb=${DDNSTO_MEM_MB:-${ZSETUP_MEMORY_TOTAL_MB:-$("$ZSETUP_BIN" context get memory_total_mb)}}
        case "$mem_mb" in ''|*[!0-9]*) mem_mb=0 ;; esac
        if [ "$mem_mb" -gt 0 ] && [ "$mem_mb" -lt 900 ]; then SELECTED_VERSION=lite; else SELECTED_VERSION=standard; fi
    fi
    case "$SELECTED_VERSION" in lite|standard) ;; *) return 2 ;; esac
    # Keep a verified Zig installation on its implementation during upgrades.
    if [ -z "${FORCE_VERSION:-}" ] && [ -n "${ensure_current:-}" ] && ddnsto_openwrt_existing_zig; then
        SELECTED_VERSION=zig
    fi
    ddnsto_openwrt_budget || return $?
    ow_available=$("$ZSETUP_BIN" storage / get available_bytes) || return 12
    case "$ow_available" in ''|*[!0-9]*)
        ddnsto_openwrt_storage_error 'available space is unknown'; return 12 ;;
    esac
    ow_tmp_available=$OW_TEMP_REQUIRED_BYTES
    if [ "$OW_TMP_MODE" = 1 ]; then
        ow_tmp_available=$("$ZSETUP_BIN" storage /tmp get available_bytes) || return 12
        case "$ow_tmp_available" in ''|*[!0-9]*) ddnsto_openwrt_storage_error 'temporary space unknown'; return 12 ;; esac
    fi
    if { [ "$ow_available" -lt "$OW_REQUIRED_BYTES" ] || [ "$ow_tmp_available" -lt "$OW_TEMP_REQUIRED_BYTES" ]; } &&
        [ -z "${FORCE_VERSION:-}" ] && [ "$SELECTED_VERSION" = standard ]; then
        ow_standard_required=$OW_REQUIRED_BYTES
        ow_standard_temp=$OW_TEMP_REQUIRED_BYTES
        SELECTED_VERSION=lite
        ddnsto_openwrt_budget || return $?
        if [ "$OW_REQUIRED_BYTES" -lt "$ow_standard_required" ] &&
            [ "$OW_TEMP_REQUIRED_BYTES" -le "$ow_standard_temp" ]; then
            printf '%s\n' 'DDNSTO：安装空间不足以使用 standard，正在检查 lite 安装包…' >&2
        else
            # The 4.2.8 exception means lite is not smaller on every architecture.
            SELECTED_VERSION=standard
            ddnsto_openwrt_budget || return $?
        fi
    fi
    if [ "$ow_available" -lt "$OW_REQUIRED_BYTES" ] && [ "$OW_TMP_MODE" = 1 ] &&
        [ "${FORCE_VERSION:-}" != standard ]; then
        # Fresh/retained installs may choose the reviewed small Zig package.
        # Never downgrade a newer installed client to fit flash.
        ow_zig_version=$(ddnsto_pinned_version zig) || return $?
        ow_can_zig=1
        if [ "${ACTION:-install}" = update ] && [ -z "${ensure_current:-}" ]; then
            # Explicit update must identify its installed version too.
            if command -v ddnsto_ensure_ow_version >/dev/null 2>&1; then
                ensure_current=$(ddnsto_ensure_ow_version) || ow_can_zig=0
            else ow_can_zig=0; fi
        fi
        if [ -n "${ensure_current:-}" ]; then
            ow_order=$(ddnsto_version_order "$ensure_current" "$ow_zig_version") || return 2
            [ "$ow_order" != 1 ] || ow_can_zig=0
        fi
        if [ "$ow_can_zig" = 1 ]; then
            SELECTED_VERSION=zig
            ddnsto_openwrt_budget || return $?
        fi
    fi
    if [ "$ow_available" -lt "$OW_REQUIRED_BYTES" ] &&
        command -v ddnsto_reinstall_eligible >/dev/null 2>&1 && ddnsto_reinstall_eligible; then
        # Only preparation needs this floor. Audited remove/reinstall can free
        # the prior client; preserve full RAM budgets and authenticated rollback.
        OW_REINSTALL=1
        OW_DOWNLOAD_BYTES=$((OW_DOWNLOAD_BYTES + 1048576))
        OW_REQUIRED_BYTES=$((OW_DATABASE_BYTES + 65536))
        OW_TEMP_REQUIRED_BYTES=$((OW_TEMP_REQUIRED_BYTES + 8388608))
        printf '%s\n' 'DDNSTO：将检查低空间卸载重装条件；备份和下载完成前不会停止现有服务。' >&2
    fi
    if [ "$ow_available" -lt "$OW_REQUIRED_BYTES" ]; then
        is_path=/; is_needed=$OW_REQUIRED_BYTES; is_available=$ow_available
        ddnsto_openwrt_storage_error 'insufficient space at /'
        return 12
    fi
    if [ "$OW_TMP_MODE" = 1 ]; then
        if [ "$ow_tmp_available" -lt "$OW_TEMP_REQUIRED_BYTES" ]; then
            is_path=/tmp; is_needed=$OW_TEMP_REQUIRED_BYTES; is_available=$ow_tmp_available
            ddnsto_openwrt_storage_error 'insufficient space at /tmp'; return 12
        fi
        printf 'DDNSTO：临时空间预算 %s 字节，可用 %s 字节（/tmp）；下载缓存不占用闪存。\n' "$OW_TEMP_REQUIRED_BYTES" "$ow_tmp_available" >&2
    fi
    printf 'DDNSTO：选择 %s %s；安装空间预算 %s 字节，可用 %s 字节。\n' \
        "$SELECTED_VERSION" "$version_num" "$OW_REQUIRED_BYTES" "$ow_available" >&2
}

ddnsto_openwrt_package_preflight() {
    if [ "${OW_TMP_MODE:-0}" != 1 ]; then
        installer_package_persistent_preflight "$@"; return $?
    fi
    installer_storage_check "$INSTALLER_PREFIX" "$OW_REQUIRED_BYTES" 1 1 || return $?
    [ "$("$ZSETUP_BIN" storage "$INSTALLER_PREFIX" get system_protected)" = true ] || return 12
    ddnsto_bootstrap_safe_ancestors /tmp || return 12
    installer_storage_check /tmp "$OW_TEMP_REQUIRED_BYTES" 1 1 temporary || return $?
    # Fixed private root preserves verified recovery inputs across retries;
    # sticky /tmp plus root ownership prevents replacement by another user.
    INSTALLER_WORK_ROOT=/tmp/ddnsto-package-stage
    ddnsto_bootstrap_private_dir "$INSTALLER_WORK_ROOT" || return 12
    [ "$("$ZSETUP_BIN" storage "$INSTALLER_WORK_ROOT" get private_directory)" = true ] || return 12
}

ddnsto_openwrt_cache_location() {
    if [ "${OW_TMP_MODE:-0}" = 1 ]; then
        ip_cache_root="$INSTALLER_WORK_ROOT/.packages"
        [ ! -L "$ip_cache_root" ] || return 12
    else ip_cache_root="$INSTALLER_PREFIX/.packages"; fi
}

ddnsto_openwrt_cache_protected() {
    if [ "${OW_TMP_MODE:-0}" = 1 ]; then
        case "$1" in "$INSTALLER_WORK_ROOT"/.packages/*) ;; *) return 12 ;; esac
        [ ! -L "$1" ] && [ ! -L "$INSTALLER_WORK_ROOT/.packages" ] || return 12
        ddnsto_bootstrap_private_dir "$INSTALLER_WORK_ROOT" || return 12
    else [ "$("$ZSETUP_BIN" storage "$1" get system_protected)" = true ]; fi
}

ddnsto_openwrt_work_check() {
    if [ "${OW_TMP_MODE:-0}" = 1 ]; then
        installer_storage_check "$INSTALLER_WORK_ROOT" "$INSTALLER_RESERVE" 1 1 temporary
    else installer_storage_check "$INSTALLER_WORK_ROOT" "$INSTALLER_RESERVE" 0 1; fi
}

ddnsto_openwrt_package_policy() {
    [ "$1" = ddnsto ] || return 2
    INSTALLER_DOWNLOAD_BYTES=0; INSTALLER_EXPANDED_BYTES=0; INSTALLER_FILE_COUNT=0
    INSTALLER_RESERVE=8388608
    [ "${OW_LOWSPACE:-0}" != 1 ] || INSTALLER_RESERVE=65536
    INSTALLER_MAX_DOWNLOAD=$OW_DOWNLOAD_BYTES
    INSTALLER_MAX_EXPANDED=$OW_EXPANDED_BYTES
    INSTALLER_MAX_FILES=16
    INSTALLER_REQUIRED_BYTES=$OW_REQUIRED_BYTES
}

# Only curated storage facts reach the human result; do not capture arbitrary
# child stdout/stderr (package hooks may print credentials). Shared helpers and
# other applications keep their original policy and diagnostics.
ddnsto_openwrt_storage_error() {
    ow_storage_code=E_STORAGE
    case "$*" in
        'insufficient space at '*)
            ow_storage_code=E_SPACE
            ow_storage_reason="路径 $is_path 可用空间不足：需要 $is_needed 字节，可用 $is_available 字节" ;;
        'memory filesystem at '*) ow_storage_reason="路径 $is_path 位于内存文件系统，不能作为持久安装目录" ;;
        'cannot establish persistent backing at '*) ow_storage_reason="无法确认路径 $is_path 的持久存储类型" ;;
        'read-only or unknown mount at '*) ow_storage_reason="路径 $is_path 只读或无法确认挂载读写状态" ;;
        'execution is unavailable at '*) ow_storage_reason="路径 $is_path 不允许执行程序或无法确认执行权限" ;;
        'write permission is required at '*) ow_storage_reason="路径 $is_path 不可写或无法确认写权限" ;;
        'no free inodes at '*) ow_storage_reason="路径 $is_path 的可用 inode 为 0，无法确认是否还能创建文件" ;;
        'inode availability is unknown at '*) return 0 ;;
        *) ow_storage_reason='无法完成安装目录存储检查（路径、权限或 zsetup 存储探测异常）' ;;
    esac
    if command -v ddnsto_flow_error >/dev/null 2>&1; then
        ddnsto_flow_error "$ow_storage_code" "$ow_storage_reason" '请保留诊断记录，检查对应存储及权限；不要删除 DDNSTO 配置或放宽目录权限' || :
    else
        printf 'DDNSTO [%s]：%s\n' "$ow_storage_code" "$ow_storage_reason" >&2
    fi
}

ddnsto_openwrt_prepare() {
    # The process is already committed to the OpenWrt adapter. Replace only its
    # policy/error and workspace callbacks; keep common locking and recovery.
    installer_policy() { ddnsto_openwrt_package_policy "$@"; }
    installer_storage_error() { ddnsto_openwrt_storage_error "$@"; }
    installer_package_preflight() { ddnsto_openwrt_package_preflight "$@"; }
    installer_package_work_check() { ddnsto_openwrt_work_check; }
    installer_package_cache_location() { ddnsto_openwrt_cache_location; }
    installer_package_cache_protected() { ddnsto_openwrt_cache_protected "$@"; }
    ow_storage_reason=
    if command -v ddnsto_flow_note >/dev/null 2>&1; then ddnsto_flow_note checking; fi
    ddnsto_openwrt_plan || return $?
    ow_prepare_rc=0
    installer_package_prepare ddnsto || ow_prepare_rc=$?
    if [ "$ow_prepare_rc" != 0 ]; then
        if [ "$ow_prepare_rc" = 12 ] && [ -z "$ow_storage_reason" ]; then
            ddnsto_openwrt_storage_error 'package preparation failed'
        fi
        return "$ow_prepare_rc"
    fi
    if command -v ddnsto_flow_note >/dev/null 2>&1; then ddnsto_flow_note installing; fi
}

ddnsto_openwrt_paths() {
    binary=${DDNSTO_OPENWRT_BIN_PATH:-/usr/sbin/ddnstod}
    config=${DDNSTO_CONFIG_PATH:-/etc/config/ddnsto}
    service_path=${DDNSTO_SERVICE_PATH:-/etc/init.d/ddnsto}
}

# Only bounded metadata, never command output, configuration bytes or Token.
ddnsto_ow_protection_failure() (
    check=$1 path=$2 probe_exit=$3 observed=${4:-unknown}
    case "$path" in ''|*[!a-zA-Z0-9_./-]*) path=redacted ;; esac
    [ "${#path}" -le 192 ] || path=redacted
    case "$observed" in ''|*[!0-9]*) observed=unknown ;; esac
    [ "${#observed}" -le 16 ] || observed=unknown
    pm=${package_manager:-unknown}
    case "$pm" in opkg|apk) ;; *) pm=unknown ;; esac
    metadata=ls
    if command -v stat >/dev/null 2>&1; then metadata=stat; fi
    detail="openwrt_protection check=$check path=$path probe_exit=$probe_exit observed=$observed package_manager=$pm metadata=$metadata"
    printf 'DDNSTO: %s\n' "$detail" >&2
    if [ -n "${DDNSTO_FLOW_DIR:-}" ]; then
        printf '%s\n' "$detail" >> "$DDNSTO_FLOW_DIR/events.log" || :
        printf '%s\n' "$detail" > "$DDNSTO_FLOW_DIR/protection" || :
    fi
)

ddnsto_openwrt_protected() {
    for ow_target in "$binary" "$config" "$service_path"; do
        ddnsto_ow_safe_path "$ow_target" || { ddnsto_ow_protection_failure path "$ow_target" "$?"; return 2; }
        ddnsto_bootstrap_safe_ancestors "${ow_target%/*}" || { ddnsto_ow_protection_failure ancestors "${ow_target%/*}" "$?"; return 12; }
        [ -f "$ow_target" ] || { ddnsto_ow_protection_failure file_type "$ow_target" "$?"; return 2; }
        ow_uid=$(ddnsto_stat -c %u "$ow_target") || { ddnsto_ow_protection_failure owner_read "$ow_target" "$?"; return 2; }
        [ "$ow_uid" = "$(id -u)" ] || { ddnsto_ow_protection_failure owner "$ow_target" "$?" "$ow_uid"; return 2; }
        ow_mode=$(ddnsto_stat -c %a "$ow_target") || { ddnsto_ow_protection_failure mode_read "$ow_target" "$?"; return 12; }
        [ "$((0$ow_mode & 0022))" = 0 ] || { ddnsto_ow_protection_failure mode "$ow_target" "$?" "$ow_mode"; return 12; }
        ddnsto_ow_owned "$ow_target" || { ddnsto_ow_protection_failure package_owner "$ow_target" "$?"; return 2; }
    done
    ow_bytes=$(wc -c < "$config") || { ddnsto_ow_protection_failure config_size_read "$config" "$?"; return 12; }
    [ "$ow_bytes" -le 16384 ] || { ddnsto_ow_protection_failure config_size "$config" "$?" "$ow_bytes"; return 11; }
}

# A package-manager uninstall can leave only its conffile, without our marker.
# Explicit account agreement is mandatory; revalidate under the install lease
# and again immediately before the existing backup/package/restore transaction.
ddnsto_ow_reinstall_config() (
    [ "${DDNSTO_ENSURE_ACTIVE:-0}" = 1 ] && [ -n "${ENSURE_TOKEN:-}" ] || return 2
    ow_packages=$(ddnsto_ow_packages) || return 2
    ! ddnsto_ow_has_package ddnsto || return 2
    for ow_missing in "$binary" "$service_path"; do
        ddnsto_ow_safe_path "$ow_missing" && [ ! -e "$ow_missing" ] && [ ! -L "$ow_missing" ] || return 2
    done
    ddnsto_ow_safe_path "$config" && [ -f "$config" ] &&
        ddnsto_bootstrap_safe_ancestors "${config%/*}" &&
        [ "$(ddnsto_stat -c %u "$config")" = "$(id -u)" ] || {
        ddnsto_flow_error E_OWNERSHIP '保留配置的路径或所有者不安全' '保留原文件，未执行重装'; return 2;
    }
    ow_mode=$(ddnsto_stat -c %a "$config") || return 12
    [ "$((0$ow_mode & 0022))" = 0 ] || {
        ddnsto_flow_error E_OWNERSHIP '保留配置允许其他用户写入' '保留原文件，未执行重装'; return 2;
    }
    ow_bytes=$(wc -c < "$config") || return 12
    [ "$ow_bytes" -le 16384 ] || return 11
    ow_marker=${config%/*}/.uninstalled-openwrt-v1
    if [ -e "$ow_marker" ] || [ -L "$ow_marker" ]; then
        ddnsto_openwrt_retained_state_valid || return 2
    fi
    ddnsto_ensure_ow_config_account
)

ddnsto_openwrt_preflight() {
    ddnsto_openwrt_paths
    DDNSTO_OW_RETAINED=0
    if [ "${ACTION:-install}" = update ]; then
        ddnsto_openwrt_protected || return 2
        if command -v ddnsto_ensure_ow_locked >/dev/null 2>&1; then
            ddnsto_ensure_ow_locked || return $?
        fi
        return 0
    fi
    ow_packages=$(ddnsto_ow_packages) || return 2
    if ddnsto_ow_has_package ddnsto; then
        ddnsto_error 'DDNSTO package already registered; use update or configure'; return 2
    fi
    if [ -e "$config" ] || [ -L "$config" ]; then
        if [ "${DDNSTO_ENSURE_ACTIVE:-0}" = 1 ]; then
            ddnsto_ow_reinstall_config || return $?
            DDNSTO_OW_RETAINED=2
            return 0
        fi
        ddnsto_openwrt_retained_state_valid && [ -z "$TOKEN" ] || {
            ddnsto_error 'existing OpenWrt configuration: use update or configure; automatic rebinding refused'; return 2;
        }
        [ ! -e "$binary" ] && [ ! -L "$binary" ] && [ ! -e "$service_path" ] && [ ! -L "$service_path" ] || return 2
        ddnsto_bootstrap_safe_ancestors "${config%/*}" || return 12
        [ "$(ddnsto_stat -c %u "$config")" = "$(id -u)" ] || return 2
        ow_mode=$(ddnsto_stat -c %a "$config") || return 12
        [ "$((0$ow_mode & 0022))" = 0 ] || return 12
        DDNSTO_OW_RETAINED=1
    fi
}

# Called under the same machine lease as package installation. No downloads or
# zsetup are needed to operate an already installed OpenWrt package.
ddnsto_openwrt_local() {
    ddnsto_openwrt_paths
    case "$ACTION" in status|start|stop|restart|repair|configure|uninstall) ;; *) return 2 ;; esac
    ddnsto_openwrt_protected || { ddnsto_error 'complete protected package-owned OpenWrt installation required'; return 2; }
    if [ "$ACTION" = status ]; then
        ow_status=0
        "$service_path" status >/dev/null 2>&1 || ow_status=$?
        case "$ow_status" in 0) ow_state=running ;; 1|3) ow_state=stopped ;; *) return 13 ;; esac
        printf 'local_service=%s cloud_status=unverified\n' "$ow_state"
        return 0
    fi
    if [ "$ACTION" = configure ] && [ -z "$TOKEN" ]; then
        TOKEN=$(ddnsto_prompt_token) || return $?
    fi
    ddnsto_openwrt_lifecycle
}

# All artifacts have already passed the shared bounded downloader. Preserve
# UCI bytes before package hooks, including disabled state and identity fields.
ddnsto_openwrt_apply() {
    ddnsto_openwrt_paths
    if [ -e "$config" ] || [ -L "$config" ]; then
        [ "${ACTION:-install}" = update ] || [ "${DDNSTO_OW_RETAINED:-0}" = 1 ] || [ "${DDNSTO_OW_RETAINED:-0}" = 2 ] || {
            ddnsto_error 'existing OpenWrt configuration: use update or configure; automatic rebinding refused'; return 2;
        }
        if [ "${DDNSTO_OW_RETAINED:-0}" = 2 ]; then
            ddnsto_ow_reinstall_config || return $?
        elif [ "${DDNSTO_OW_RETAINED:-0}" = 1 ]; then
            ddnsto_openwrt_retained_state_valid || return 2
        else ddnsto_openwrt_protected || return 2; fi
        ddnsto_openwrt_with_retained_config ddnsto_openwrt_apply_packages || return $?
        ddnsto_openwrt_resume_config || return $?
        if [ "${DDNSTO_OW_RETAINED:-0}" = 1 ]; then
            ddnsto_openwrt_retained_state_valid || return 2
            rm -f "${config%/*}/.uninstalled-openwrt-v1" || return 12
        fi
        if [ "${DDNSTO_OW_RETAINED:-0}" = 2 ] && [ -f "${config%/*}/.uninstalled-openwrt-v1" ]; then
            ddnsto_openwrt_retained_state_valid || return 2
            rm -f "${config%/*}/.uninstalled-openwrt-v1" || return 12
        fi
    else
        [ "${ACTION:-install}" = install ] || { ddnsto_error 'update requires existing configuration'; return 2; }
        # Missing files must not authorize replacing a registered foreign or
        # damaged installation. Recovery must be inspected explicitly.
        ow_packages=$(ddnsto_ow_packages) || return 2
        if ddnsto_ow_has_package ddnsto; then return 2; fi
        ddnsto_openwrt_apply_packages || return $?
        if [ -n "$TOKEN" ]; then
            ( ACTION=configure; ddnsto_openwrt_local ) || return $?
        fi
    fi
    if [ "${VERIFY_STATUS:-0}" = 1 ]; then
        ddnsto_ow_wait_service running || return 13
        "$binary" -w >/dev/null 2>&1 || return 13
    fi
    printf 'operation=%s config=retained cloud_status=unverified\n' "$ACTION"
}
