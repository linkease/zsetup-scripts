#!/bin/sh
# The published coordinator compares index min_version with its legacy 0.1.0
# ABI. Enforce the application's real runtime floor before any business code.
ddnsto_require_native_version() (
    value=$("${ZSETUP_BIN:?}" --version) || exit 2
    case "$value" in 'zsetup '*) value=${value#zsetup } ;; *) exit 2 ;; esac
    old_ifs=$IFS; IFS=.; set -- $value; IFS=$old_ifs
    [ "$#" = 3 ] || exit 2
    for part in "$@"; do
        case "$part" in ''|*[!0-9]*|0[0-9]*) exit 2 ;; esac
        [ "${#part}" -le 6 ] || exit 2
    done
    [ "$1" -gt 0 ] || {
        [ "$1" = 0 ] && { [ "$2" -gt 5 ] || {
            [ "$2" = 5 ] && [ "$3" -ge 0 ];
        }; }
    }
)
if [ "${ZSETUP_INSTALLER_MODE:-0}" = 1 ]; then
    ddnsto_require_native_version || {
        printf '%s\n' 'DDNSTO: zsetup >=0.5.0 required; no client changes; code=2' >&2
        exit 2
    }
fi
# DDNSTO native floor end

#!/bin/sh
DDNSTO_INSTALLER_VERSION=0.4.11
if [ "$(uname -s)" = Darwin ]; then
(
#!/bin/sh
# Generated from templates/install-macos.sh.in and platform-releases.json; edit those sources, then run scripts/build-entrypoints.py.
# Engineering candidate: bootstraps zsetup automatically; native canary pending.
set -eu
set +x
umask 077
#!/bin/sh
set -eu

WORK_ROOT=${ZSETUP_ROOT:-/tmp/zsetup}
DEFAULT_PRIMARY_BASES="https://dl.istoreos.com/binary https://fw.d4ctech.com/binary https://fw20.koolcenter.com/binary"
DEFAULT_FALLBACK_BASE="https://fw.koolcenter.com/binary"
if [ -n "${ZSETUP_BOOTSTRAP_BASES:-}" ]; then
    BOOTSTRAP_BASES=$ZSETUP_BOOTSTRAP_BASES
    DIRECT_PRIMARY_BASES=$ZSETUP_BOOTSTRAP_BASES
    DIRECT_FALLBACK_BASE=
else
    BOOTSTRAP_BASES="$DEFAULT_PRIMARY_BASES $DEFAULT_FALLBACK_BASE"
    DIRECT_PRIMARY_BASES=$DEFAULT_PRIMARY_BASES
    DIRECT_FALLBACK_BASE=$DEFAULT_FALLBACK_BASE
fi
INSECURE_CONFIRMED=0

status() {
    printf '%s\n' "$*" >&2
}

bootstrap_notice() {
    if command -v zsetup_bootstrap_progress >/dev/null 2>&1; then
        zsetup_bootstrap_progress "$@"
    fi
    return 0
}

bootstrap_mips_byte_order() {
    type od >/dev/null 2>&1 || return 1
    set -- $(od -An -tu1 -N6 /bin/sh 2>/dev/null)
    [ "$#" -eq 6 ] && [ "$1" = 127 ] && [ "$2" = 69 ] && [ "$3" = 76 ] && [ "$4" = 70 ] && [ "$6" = 1 ]
}

bootstrap_arch() {
    case "$(uname -m 2>/dev/null || true)" in
        x86_64|amd64) ZSETUP_ARCH=x86_64 ;;
        aarch64|arm64) ZSETUP_ARCH=aarch64 ;;
        armv7l|armv7) ZSETUP_ARCH=armv7 ;;
        mipsel|mipsle) ZSETUP_ARCH=mipsel ;;
        mips)
            # uname alone does not identify byte order. ELF EI_DATA=1 is little endian.
            bootstrap_mips_byte_order || { echo "zsetup: MIPS byte order is unsupported or unknown" >&2; return 2; }
            ZSETUP_ARCH=mipsel ;;
        *) echo "zsetup: unsupported architecture" >&2; return 2 ;;
    esac
    case "$(uname -s 2>/dev/null || true)" in
        Darwin)
            ZSETUP_ARTIFACT="zsetup-macos-$ZSETUP_ARCH"
            ZSETUP_STABLE_PATH=zsetup/stable-macos ;;
        Linux)
            ZSETUP_ARTIFACT="zsetup-linux-$ZSETUP_ARCH"
            ZSETUP_STABLE_PATH=zsetup/stable ;;
        *) echo "zsetup: unsupported operating system" >&2; return 2 ;;
    esac
}

bootstrap_url() {
    scheme=$1
    base=$2
    path=$3
    authority_path=${base#*://}
    printf '%s://%s/%s\n' "$scheme" "${authority_path%/}" "$path"
}

bootstrap_fetch_from_base() {
    scheme=$1
    base=$2
    remote_path=$3
    destination=$4
    found=0
    url=$(bootstrap_url "$scheme" "$base" "$remote_path")
    bootstrap_notice source "$base"
    if type curl >/dev/null 2>&1; then
        found=1
        rm -f "$destination" 2>/dev/null || true
        if curl -fsSL --connect-timeout 10 --max-time 30 -o "$destination" "$url"; then
            return 0
        fi
        bootstrap_notice retry
    fi
    if type wget >/dev/null 2>&1; then
        found=1
        rm -f "$destination" 2>/dev/null || true
        if wget -q -T 10 -O "$destination" "$url"; then
            return 0
        fi
        bootstrap_notice retry
    fi
    [ "$found" -eq 1 ] || echo "zsetup: curl or wget is required for first bootstrap" >&2
    return 1
}

bootstrap_fetch() {
    scheme=$1
    remote_path=$2
    destination=$3
    for base in $BOOTSTRAP_BASES; do
        if bootstrap_fetch_from_base "$scheme" "$base" "$remote_path" "$destination"; then
            return 0
        fi
    done
    return 1
}

confirm_insecure_http() {
    [ "$INSECURE_CONFIRMED" -eq 0 ] || return 0
    echo "zsetup: all HTTPS bootstrap sources failed." >&2
    echo "WARNING: HTTP can be intercepted; both zsetup and checksum metadata may be replaced." >&2
    printf 'Continue with insecure HTTP bootstrap? [y/N] ' >&2
    confirm_file=${ZSETUP_CONFIRM_FILE:-/dev/tty}
    answer=
    if ! IFS= read -r answer < "$confirm_file"; then
        echo >&2
        echo "zsetup: HTTP bootstrap refused because no interactive confirmation is available" >&2
        return 1
    fi
    case "$answer" in
        y|Y|yes|YES) INSECURE_CONFIRMED=1; echo "zsetup: user accepted insecure HTTP bootstrap" >&2 ;;
        *) echo "zsetup: insecure HTTP bootstrap declined" >&2; return 1 ;;
    esac
}

read_stable_version() {
    file=$1
    IFS= read -r RESCUE_VERSION < "$file" || return 1
    case "$RESCUE_VERSION" in
        ''|*[!0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz._+-]*) return 1 ;;
    esac
    [ -n "$RESCUE_VERSION" ] && [ "${#RESCUE_VERSION}" -le 64 ] || return 1
    compatibility_version=${RESCUE_VERSION%%[-+]*}
    compatibility_major=${compatibility_version%%.*}
    compatibility_rest=${compatibility_version#*.}
    compatibility_minor=${compatibility_rest%%.*}
    compatibility_patch=${compatibility_rest#*.}
    case "$compatibility_major:$compatibility_minor:$compatibility_patch" in *[!0123456789:]*|::*|*::*) return 1 ;; esac
    if [ "$compatibility_major" -eq 0 ]; then
        [ "$compatibility_minor" -ge 5 ] || return 1
    fi
}

read_expected_sha256() {
    file=$1
    EXPECTED_SHA256=
    while IFS=' ' read -r digest name remainder; do
        name=${name#\*}
        if [ "$name" = "$ZSETUP_ARTIFACT" ] && [ -z "${remainder:-}" ]; then
            EXPECTED_SHA256=$digest
            break
        fi
    done < "$file"
    [ "${#EXPECTED_SHA256}" -eq 64 ] || return 1
    case "$EXPECTED_SHA256" in *[!0123456789abcdefABCDEF]*) return 1 ;; esac
}

have_hash_tool() {
    type sha256sum >/dev/null 2>&1 || type openssl >/dev/null 2>&1 ||
        type shasum >/dev/null 2>&1
}

hash_matches() {
    [ -f "$1" ] || return 1
    if [ -z "${EXPECTED_SHA256:-}" ]; then
        echo "zsetup: bootstrap SHA-256 verification skipped; HTTPS transport remains required" >&2
        return 0
    fi
    if type sha256sum >/dev/null 2>&1; then
        actual=$(sha256sum "$1")
        actual=${actual%% *}
    elif type openssl >/dev/null 2>&1; then
        actual=$(openssl dgst -sha256 "$1")
        actual=${actual##*= }
    elif type shasum >/dev/null 2>&1; then
        actual=$(shasum -a 256 "$1")
        actual=${actual%% *}
    else
        echo "zsetup: bootstrap SHA-256 tool disappeared before verification" >&2
        return 1
    fi
    [ "$actual" = "$EXPECTED_SHA256" ]
}

is_expected_zsetup() {
    [ -x "$1" ] && [ "$("$1" --version 2>/dev/null || true)" = "zsetup $RESCUE_VERSION" ]
}

find_existing_zsetup() {
    if [ -n "${ZSETUP_BIN:-}" ] && is_expected_zsetup "$ZSETUP_BIN"; then
        ACTIVE_ZSETUP=$ZSETUP_BIN
        return 0
    fi
    if is_expected_zsetup "$WORK_ROOT/rescue/$RESCUE_VERSION/zsetup"; then
        ACTIVE_ZSETUP="$WORK_ROOT/rescue/$RESCUE_VERSION/zsetup"
        return 0
    fi
    if command -v zsetup >/dev/null 2>&1; then
        system_zsetup=$(command -v zsetup)
        if is_expected_zsetup "$system_zsetup"; then
            ACTIVE_ZSETUP=$system_zsetup
            return 0
        fi
    fi
    return 1
}

fetch_bootstrap_metadata() {
    scheme=$1
    stable_file=$2
    sums_file=$3
    metadata_incomplete=0
    for base in $BOOTSTRAP_BASES; do
        bootstrap_fetch_from_base "$scheme" "$base" "$ZSETUP_STABLE_PATH" "$stable_file" || continue
        read_stable_version "$stable_file" || continue
        EXPECTED_SHA256=
        ZSETUP_RELEASE_PATH="zsetup/$RESCUE_VERSION"
        if [ "$ZSETUP_STABLE_PATH" = zsetup/stable-macos ]; then
            # macOS releases have their own namespace. Keep the historical
            # flat layout usable, but select binary and checksum as one pair.
            have_hash_tool || {
                echo "zsetup: macOS bootstrap requires a SHA-256 verification tool" >&2
                return 11
            }
            for release_path in "zsetup/macos/$RESCUE_VERSION" "zsetup/$RESCUE_VERSION"; do
                if bootstrap_fetch_from_base "$scheme" "$base" "$release_path/SHA256SUMS" "$sums_file" &&
                    read_expected_sha256 "$sums_file"; then
                    ZSETUP_RELEASE_PATH=$release_path
                    return 0
                fi
            done
            echo "zsetup: stable $RESCUE_VERSION has no valid checksum for $ZSETUP_ARTIFACT in macOS or flat release directories" >&2
            metadata_incomplete=1
            continue
        fi
        if have_hash_tool && bootstrap_fetch_from_base "$scheme" "$base" "$ZSETUP_RELEASE_PATH/SHA256SUMS" "$sums_file"; then
            # A fetched manifest which omits this platform is a broken release,
            # not permission to execute an unverified artifact from it.
            read_expected_sha256 "$sums_file" || {
                echo "zsetup: stable $RESCUE_VERSION does not publish $ZSETUP_ARTIFACT; release metadata must be repaired" >&2
                metadata_incomplete=1
                continue
            }
        fi
        return 0
    done
    [ "$metadata_incomplete" = 0 ] || return 11
    echo "zsetup: no source returned valid stable metadata over $scheme" >&2
    return 1
}

bootstrap_zsetup() {
    bootstrap_arch
    state_dir="$WORK_ROOT/bootstrap"
    mkdir -p "$state_dir"
    stable_file="$state_dir/.stable.$$"
    sums_file="$state_dir/.SHA256SUMS.$$"
    trap 'rm -f "$stable_file" "$sums_file" "${candidate:-}" 2>/dev/null || true' EXIT
    trap 'exit 129' HUP
    trap 'exit 130' INT
    trap 'exit 143' TERM

    metadata_scheme=https
    if fetch_bootstrap_metadata https "$stable_file" "$sums_file"; then
        :
    else
        metadata_rc=$?
        # An authenticated release missing this platform cannot be repaired by
        # HTTP, a different architecture, or silently downgrading the runtime.
        [ "$metadata_rc" != 11 ] || return 11
        confirm_insecure_http
        metadata_scheme=http
        fetch_bootstrap_metadata http "$stable_file" "$sums_file"
    fi

    if find_existing_zsetup; then
        bootstrap_notice cached
        trap - EXIT HUP INT TERM
        rm -f "$stable_file" "$sums_file" 2>/dev/null || true
        return 0
    fi

    rescue_dir="$WORK_ROOT/rescue/$RESCUE_VERSION"
    bootstrap_notice download
    rescue_bin="$rescue_dir/zsetup"
    candidate="$rescue_dir/.zsetup-download.$$"
    mkdir -p "$rescue_dir"
    if ! bootstrap_fetch https "$ZSETUP_RELEASE_PATH/$ZSETUP_ARTIFACT" "$candidate"; then
        confirm_insecure_http
        bootstrap_fetch http "$ZSETUP_RELEASE_PATH/$ZSETUP_ARTIFACT" "$candidate"
    fi
    hash_matches "$candidate" || {
        echo "zsetup: bootstrap checksum mismatch" >&2
        return 1
    }
    chmod 0755 "$candidate"
    is_expected_zsetup "$candidate" || {
        echo "zsetup: downloaded bootstrap has the wrong product or version" >&2
        return 1
    }
    mv -f "$candidate" "$rescue_bin"
    ACTIVE_ZSETUP=$rescue_bin
    trap - EXIT HUP INT TERM
    rm -f "$stable_file" "$sums_file" 2>/dev/null || true
    [ "$metadata_scheme" = https ] || echo "zsetup: insecure HTTP bootstrap completed with user consent" >&2
}

# Return the verified native path while confining bootstrap's temporary signal
# traps to a subprocess. Long-running installers can call this after installing
# their own transaction cleanup traps without losing those handlers.
bootstrap_zsetup_path() (
    bootstrap_zsetup
    printf '%s\n' "$ACTIVE_ZSETUP"
)
# Metadata for DDNSTO only. Prefer native stat, but minimal OpenWrt firmware
# may omit both stat and its BusyBox applet. Never replace checks with success.
ddnsto_file_fields() (
    [ "$#" = 1 ] && [ ! -L "$1" ] || return 1
    if command -v stat >/dev/null 2>&1; then
        # BSD stat L contains only rwx; M is required for sticky/set-ID bits.
        if [ "$(uname -s)" = Darwin ]; then stat -f '%u %Mp%Lp %l' "$1"
        else stat -c '%u %a %h' "$1"; fi
        return $?
    fi
    # Only unambiguous paths and regular files/directories. Reject ACL markers,
    # unexpected listing formats and symlinks rather than guessing permissions.
    case "$1" in /*) ;; *) return 1 ;; esac
    case "$1" in *[!a-zA-Z0-9_./-]*) return 1 ;; esac
    expected_path=$1
    listing=$(LC_ALL=C TIME_STYLE=locale ls -dn "$1") || return 1
    set -f
    IFS=$(printf ' \t\n_')
    IFS=${IFS%_}
    set -- $listing
    [ "$#" = 9 ] && [ "$9" = "$expected_path" ] || return 1
    permissions=$1 links=$2 owner=$3
    case "$owner:$links" in *[!0-9:]*) return 1 ;; esac
    [ -n "$owner" ] && [ -n "$links" ] && [ "$links" -gt 0 ] || return 1
    case "$permissions" in
        [-d][r-][w-][xsS-][r-][w-][xsS-][r-][w-][xtT-]) ;;
        *) return 1 ;;
    esac
    bits=${permissions#?} mode=0 special=0 position=0
    while [ -n "$bits" ]; do
        character=${bits%"${bits#?}"}; bits=${bits#?}
        position=$((position + 1))
        case "$character" in -|S|T) bit=0 ;; *) bit=1 ;; esac
        mode=$((mode * 2 + bit))
        case "$position:$character" in
            3:s|3:S) special=$((special + 2048)) ;;
            6:s|6:S) special=$((special + 1024)) ;;
            9:t|9:T) special=$((special + 512)) ;;
        esac
    done
    printf '%s %o %s\n' "$owner" "$((mode + special))" "$links"
)

# Restricted interface used by Linux/OpenWrt protection checks. This is not a
# replacement stat executable and is never installed into the system PATH.
ddnsto_stat() (
    [ "$#" = 3 ] && [ "$1" = -c ] || return 1
    format=$2
    fields=$(ddnsto_file_fields "$3") || return 1
    set -- $fields
    [ "$#" = 3 ] || return 1
    case "$format" in
        %u) printf '%s\n' "$1" ;;
        %a) printf '%s\n' "$2" ;;
        %h) printf '%s\n' "$3" ;;
        *) return 1 ;;
    esac
)

# Validate storage ancestors before privileged DDNSTO adapters create or
# replace files.  These are filesystem-safety primitives, not zsetup version
# policy, so they live with the portable metadata implementation.
ddnsto_bootstrap_safe_ancestors() (
    case "$1" in /*) ;; *) return 1 ;; esac
    case "$1/" in *//*|*/./*|*/../*) [ "$1" = / ] || return 1 ;; esac
    directory=$1
    while :; do
        [ -d "$directory" ] && [ ! -L "$directory" ] || return 1
        owner=$(ddnsto_stat -c %u "$directory") || return 1
        mode=$(ddnsto_stat -c %a "$directory") || return 1
        [ "$owner" = 0 ] || [ "$owner" = "$(id -u)" ] || return 1
        if [ "$((0$mode & 0022))" -ne 0 ]; then
            [ "$owner" = 0 ] && [ "$((0$mode & 01000))" -ne 0 ] || return 1
        fi
        [ "$directory" != / ] || break
        directory=${directory%/*}
        [ -n "$directory" ] || directory=/
    done
)

ddnsto_bootstrap_private_dir() (
    [ ! -L "$1" ] || return 1
    if [ ! -e "$1" ]; then
        (umask 077; mkdir "$1") || return 1
    fi
    [ -d "$1" ] && [ "$(ddnsto_stat -c %u "$1")" = "$(id -u)" ] &&
        [ "$(ddnsto_stat -c %a "$1")" = 700 ]
)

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

VERSION=${DDNSTO_VERSION:-4.2.9}
INSTALL_DIR=${DDNSTO_INSTALL_DIR:-$HOME/.local/bin}
CONFIG_DIR=${DDNSTO_CONFIG_DIR:-$HOME/Library/Application Support/DDNSTO}
AGENTS_DIR=${DDNSTO_LAUNCH_AGENTS_DIR:-$HOME/Library/LaunchAgents}
LABEL=com.ddnsto.client
TOKEN=
TOKEN_FILE=
REQUESTED_PLATFORM=auto
REQUESTED_METHOD=auto
PLAN_ONLY=0
ACTION=ensure
BUSINESS_ENV=production
SWITCH_ENVIRONMENT=0
mac_plist_env=production
environment_change=0
diagnostic_path=
diagnostic_write_failed=0
diagnostic_event() {
    [ -n "$diagnostic_path" ] || return 0
    # Only literals from this allowlist enter the diagnostic stream. Never
    # accept a reason, command output, config value, argv or user path here.
    case "$1" in checking|account|version|installing|starting|stable|rollback|recovery_failed) ;; *) return 0 ;; esac
    printf 'stage=%s\n' "$1" >&9 || diagnostic_write_failed=1
    return 0
}
diagnostic_finish() {
    [ -n "$diagnostic_path" ] || return 0
    case "$1" in ''|*[!0-9]*) diagnostic_code=1 ;; *) diagnostic_code=$1 ;; esac
    if [ "$diagnostic_code" != 0 ]; then
        printf '%s\n' 'error=E_EXECUTOR' >&9 || diagnostic_write_failed=1
    fi
    printf 'exit_code=%s\n' "$diagnostic_code" >&9 || diagnostic_write_failed=1
    exec 9>&-
    [ "$diagnostic_write_failed" = 0 ] || printf '%s\n' 'DDNSTO：诊断记录写入不完整。' >&2
    printf '脱敏诊断记录：%s\n' "$diagnostic_path" >&2
    diagnostic_path=
    return 0
}
fail() {
    # Historical advanced actions share the same concise localized result.
    case "$1" in
        [!a-zA-Z]*) reason=$1 ;;
        token*|existing\ token*|configure\ requires*|choose\ either*|*credentials*) reason='Token 缺失、不一致或格式无效，请通过 --token 或 --token-file 传入' ;;
        *unmanaged*|*ownership*|*symlink*|*regular*|*unexpected\ files*) reason='已有安装归属不明或文件不安全，未覆盖' ;;
        *lock*|*active*) reason='另一个安装或管理操作正在进行，请稍后重试' ;;
        *checksum*|*download*|*binary*|*zsetup*) reason='下载或程序校验失败，请检查网络和安装凭据' ;;
        *launchd*|*service*|*plist*|*process*) reason='本地服务检查失败，请检查 launchd 状态与本地日志' ;;
        *argument*|*action*|*method*|*platform*|*macOS*|*architecture*|*version*|*paths*|*--plan*) reason='参数或运行环境不支持，请检查 --help 并使用 macOS 登录用户' ;;
        installation\ changed*) reason='安装状态已变化，请重新运行' ;;
        no\ existing\ installation*|no\ managed\ installation*) reason='没有可管理的安装，请先安装' ;;
        installation\ removed*) reason='程序已卸载，请传入原账号 Token 重新安装' ;;
        *) reason=$1 ;;
    esac
    printf 'DDNSTO：%s；状态=%s；下一步：检查当前用户、安装凭据和配置后重试；code=%s\n' "$reason" "${state:-未更改}" "${2:-2}" >&2
    if [ -z "$diagnostic_path" ] && { [ "$ACTION" = ensure ] || [ "${default_install:-0}" = 1 ]; }; then
        printf '%s\n' '诊断限制：未建立私有诊断记录。' >&2
    fi
    exit "${2:-2}"
}
while [ "$#" -gt 0 ]; do
    case "$1" in
        --token|--token-file|--version|--platform|--method|--action|--env)
            [ "$#" -ge 2 ] || fail 'argument requires a value'
            case "$1" in --token) TOKEN=$2 ;; --token-file) TOKEN_FILE=$2 ;;
                --platform) REQUESTED_PLATFORM=$2 ;; --method) REQUESTED_METHOD=$2 ;;
                --action) ACTION=$2 ;; --env) BUSINESS_ENV=$2 ;; *) VERSION=$2 ;; esac
            shift 2 ;;
        --token=*) TOKEN=${1#--token=}; shift ;;
        --env=*) BUSINESS_ENV=${1#--env=}; shift ;;
        --switch-environment) SWITCH_ENVIRONMENT=1; shift ;;
        --plan) PLAN_ONLY=1; shift ;;
        --help|-h) printf '%s\n' 'Usage: install-macos.sh [--plan] [--action ensure|install|update|status|start|stop|restart|repair|uninstall|configure] [--platform auto|macos] [--method auto|native] [--token TOKEN | --token-file FILE] [--version 4.2.9]' '默认 ensure：自动安装、升级或启动同账号服务，保留配置和设备身份，不降级。请传入 Token，不提供交互菜单。' 'configure 显式更换 Token；uninstall 保留配置和身份。'; exit 0 ;;
        *) fail 'unknown argument' ;;
    esac
done
case "$BUSINESS_ENV" in production|test) ;; *) fail '--env must be test or production' ;; esac
mac_plist_env=$BUSINESS_ENV
[ "$(uname -s)" = Darwin ] || fail 'this installer requires macOS'
case "$REQUESTED_PLATFORM" in auto|macos) ;; *) fail 'platform mismatch: this device is macos' ;; esac
case "$REQUESTED_METHOD" in auto|native) ;; docker) fail 'Docker installer is not available for macOS' ;; *) fail 'unknown installation method' ;; esac
case "$ACTION" in doctor|ensure|install|update|status|start|stop|restart|repair|uninstall|configure) ;; *) fail 'unknown action' ;; esac
detected_platform=macos
if [ "$ACTION" = doctor ]; then
    [ -z "$TOKEN$TOKEN_FILE" ] && [ "$PLAN_ONLY" = 0 ] && [ "$SWITCH_ENVIRONMENT" = 0 ] || fail 'doctor 不接受凭据或修改参数'
    ddnsto_doctor_entry
    exit "$?"
fi
if [ "$ACTION" != install ] && [ "$ACTION" != ensure ]; then
    [ "$ACTION" = configure ] || [ -z "$TOKEN$TOKEN_FILE" ] || fail 'service actions do not accept credentials'
    [ "$PLAN_ONLY" = 0 ] || fail '--plan cannot be combined with service actions'
fi
case "$(uname -m)" in x86_64|amd64) member=ddnsto_cli.amd64 ;; arm64|aarch64) member=ddnsto_cli.arm64 ;; *) fail 'unsupported macOS architecture' ;; esac
[ "$VERSION" = 4.2.9 ] || fail 'no pinned artifact for requested version'
if [ "$PLAN_ONLY" = 1 ]; then
    [ -z "$TOKEN$TOKEN_FILE" ] || fail '--plan does not accept credentials'
    printf '%s\n' 'facts_source=local-preflight' 'platform=macos' "arch=${member#ddnsto_cli.}" \
        "client_version=$VERSION" 'zsetup_channel=zsetup/stable-macos' 'zsetup_min_version=0.5.0' \
        'native_status=requires-launchd-preflight' \
        'docker_installable=false' 'installation_performed=false'
    exit 0
fi
default_install=0
if [ "$ACTION" = ensure ] && [ "$PLAN_ONLY" = 0 ]; then
    ddnsto_doctor_entry || fail '自检未通过，尚未修改客户端，请按上方检查详情处理' "$?"
    printf '%s\n' 'DDNSTO：后续事务将复核账号；必要时短暂重启本客户端服务。'
fi
if [ "$ACTION" = ensure ]; then default_install=1; ACTION=install; fi
archive_sha=cecd3c528d09e340486c1974908b1bd436063d1ef96817f02110d0d92bf1c6ed
ZSETUP_BIN=${ZSETUP_BIN:-}
for tool in launchctl tar sed grep stat shasum awk; do command -v "$tool" >/dev/null || fail "缺少依赖：$tool"; done
uid=$(id -u)
[ "$uid" != 0 ] || fail '请在已登录的普通用户终端运行，不要使用 sudo/root'
domain="gui/$uid"
for directory in "$INSTALL_DIR" "$CONFIG_DIR" "$AGENTS_DIR"; do
    case "$directory" in /*) ;; *) fail 'installation paths must be absolute' ;; esac
    [ ! -L "$directory" ] || fail 'installation directories must not be symlinks'
done
config="$CONFIG_DIR/ddnsto.yaml"
binary="$INSTALL_DIR/ddnsto"
plist="$AGENTS_DIR/$LABEL.plist"
marker="$CONFIG_DIR/.installer-macos-v1"
receipt="$CONFIG_DIR/.installer-macos-version"
# Use filesystem ownership, never shell-source a receipt or credential file.
protected_path() {
    [ ! -L "$1" ] || fail '安装路径包含符号链接，归属不明'
    [ -e "$1" ] || return 0
    metadata=$(stat -f '%u %Lp' "$1") || fail '无法读取文件归属'
    owner=${metadata%% *}; mode=${metadata#* }
    [ "$owner" = "$uid" ] || fail '安装文件不属于当前用户'
    case "$mode" in ''|*[!0-7]*) fail '无法确认文件权限' ;; esac
    [ "$((0$mode & 022))" = 0 ] || fail '安装文件可被其他用户修改'
    if [ "${2:-}" = private ]; then
        [ "$((0$mode & 077))" = 0 ] || fail '配置或凭据未受私有权限保护'
    fi
}
protected_parents() (
    parent=$1
    while [ "$parent" != / ]; do
        [ ! -L "$parent" ] || fail '安装路径包含符号链接，归属不明'
        if [ -e "$parent" ]; then
            [ -d "$parent" ] || fail '安装路径不是目录'
            metadata=$(stat -f '%u %Lp' "$parent") || fail '无法读取目录归属'
            owner=${metadata%% *}; mode=${metadata#* }
            case "$mode" in ''|*[!0-7]*) fail '无法确认目录权限' ;; esac
            [ "$owner" = 0 ] || [ "$owner" = "$uid" ] || fail '上级目录归属不明'
            # Sticky system temporary directories protect child ownership.
            [ "$((0$mode & 022))" = 0 ] || [ "$((0$mode & 01000))" != 0 ] || fail '上级目录可被其他用户修改'
        fi
        parent=${parent%/*}
        [ -n "$parent" ] || parent=/
    done
)
check_account() {
    diagnostic_event account
    [ -n "$TOKEN" ] || fail '缺少 Token，请通过 --token 或 --token-file 传入'
    # Only the installer scalar is accepted. Duplicates, YAML aliases/merges,
    # alternate documents or quoted keys make ownership ambiguous.
    [ "$(grep -c 'userToken' "$config")" = 1 ] &&
        grep -F -x -q -- "$token_line" "$config" || fail '账号不一致或 Token 配置不明，已停止'
    check_config_shape
}
check_config_shape() {
    # A flat mapping is the format we write. Do not interpret escaped keys,
    # explicit keys or multiline YAML as proof of account ownership.
    awk '/^[A-Za-z][A-Za-z0-9_]*:/ {next}
         /^[[:space:]]*(#.*)?$/ {next}
         {exit 1}' "$config" || fail '配置结构无法确认账号归属，请人工核对配置'
    if grep -E -q '(^[[:space:]]*(---|\.\.\.|%|<<:)|[[:space:]][&*][^[:space:]])' "$config"; then
        fail '配置包含无法确认归属的 YAML 定义'
    fi
}
check_version() {
    diagnostic_event version
    if [ ! -f "$receipt" ]; then
        # Historical installers did not write a version receipt. Recognize
        # reviewed official bytes without executing the old program or writing
        # a receipt ahead of the transaction. Rechecked after the install lock;
        # rollback must leave an originally absent receipt absent.
        [ "$state" = installed ] || fail '仅有保留配置且缺少版本记录，无法确认原客户端版本'
        digest=$(shasum -a 256 "$binary") || fail '无法校验已安装程序'
        case "$member:${digest%% *}" in
            ddnsto_cli.arm64:42b1daf64fcbec4b99623d0585ed80b7184d9f7b25772b5929957ba9de37afa6|ddnsto_cli.amd64:6bc92030748aed5ec639eddf543c5b68c9a8efdca83147e10db4e30a9f4edb51)
                installed_version=4.2.1
                diagnostic_event legacy-official-binary
                ;;
            *) fail '旧客户端缺少版本记录且未匹配已知官方文件，已保留原安装；请反馈诊断记录以补充自动迁移支持' ;;
        esac
    else
        installed_version=$(sed -n 's/^\([0-9][0-9]*\.[0-9][0-9]*\.[0-9][0-9]*\) [0-9a-f]*$/\1/p' "$receipt")
    fi
    printf '%s\n' "$installed_version" | grep -E -q '^[0-9]{1,6}\.[0-9]{1,6}\.[0-9]{1,6}$' || fail '版本凭据无效'
    if [ "$state" = installed ]; then
        digest=$(shasum -a 256 "$binary") || fail '无法校验已安装程序'
        if [ -f "$receipt" ]; then
            [ "$(cat "$receipt")" = "$installed_version ${digest%% *}" ] || fail '程序与版本凭据不一致，已停止'
        fi
    else
        [ "$(wc -l < "$receipt" | tr -d ' ')" = 1 ] &&
            grep -E -q '^[0-9]+\.[0-9]+\.[0-9]+ [0-9a-f]{64}$' "$receipt" || fail '版本凭据无效'
    fi
    older=$(awk -v old="$installed_version" -v target="$VERSION" 'BEGIN {
        split(old,a,"."); split(target,b,".");
        for(i=1;i<=3;i++) { if(a[i]+0<b[i]+0) {print 1;exit}; if(a[i]+0>b[i]+0) {print 0;exit} }
        print 0
    }')
    if [ "$state" = retained ] && [ "$older" = 0 ] && [ "$installed_version" != "$VERSION" ]; then
        fail '保留配置来自更新版本，不能降级安装，请使用对应新版安装器'
    fi
}
wait_job_unloaded() {
    unload_attempt=0
    while launchctl print "$domain/$LABEL" >/dev/null 2>&1; do
        [ "$unload_attempt" -lt 10 ] || fail 'service still loaded after stop' 1
        unload_attempt=$((unload_attempt + 1))
        sleep 1
    done
}
check_runtime_identity() {
    identity="$CONFIG_DIR/.ddnsto_boot.cfg"
    [ -e "$identity" ] || [ -L "$identity" ] || return 0
    protected_path "$CONFIG_DIR" private
    [ -f "$identity" ] && [ ! -L "$identity" ] || fail 'runtime identity must be regular'
    metadata=$(stat -f '%u %l' "$identity") || fail 'cannot inspect runtime identity'
    [ "$metadata" = "$uid 1" ] || fail 'runtime identity ownership or hardlink mismatch'
}
protect_runtime_identity() {
    check_runtime_identity
    [ -e "$identity" ] || return 0
    # Published CLI 4.2.8 explicitly chmods its boot file to 0777. It lives
    # inside our owner-only directory; tighten only this owned regular file.
    chmod 600 "$identity" || fail 'cannot protect runtime identity'
}
stable_running() {
    previous_pid=
    observation=0
    attempt=0
    while [ "$attempt" -lt 30 ]; do
        attempt=$((attempt + 1))
        sleep 1
        job=$(launchctl print "$domain/$LABEL" 2>/dev/null) || fail '本地服务未运行，请检查本地日志后重试' 1
        validate_job
        # launchctl also prints nested coalition states. The first state is
        # the service's own state; initial server reassignment may relaunch it.
        job_state=$(printf '%s\n' "$job" | awk '$1 == "state" && $2 == "=" {print $3; exit}')
        if [ "$job_state" != running ]; then observation=0; previous_pid=; continue; fi
        current_pid=$(printf '%s\n' "$job" | sed -n 's/^[[:space:]]*pid = \([1-9][0-9]*\)[[:space:]]*$/\1/p')
        case "$current_pid" in ''|*[!0-9]*) fail '本地服务没有有效进程，请检查本地日志' 1 ;; esac
        if [ "$previous_pid" != "$current_pid" ]; then observation=0; fi
        previous_pid=$current_pid
        observation=$((observation + 1))
        if [ "$observation" -ge 3 ]; then
            protect_runtime_identity
            diagnostic_event stable
            return 0
        fi
    done
    fail '本地服务在 30 秒观察窗口内未稳定运行，请检查本地日志' 1
}
xml() { printf '%s' "$1" | sed 's/\&/\&amp;/g; s/</\&lt;/g; s/>/\&gt;/g; s/"/\&quot;/g'; }
mac_environment_xml() {
    case "$mac_plist_env" in
        legacy) return 0 ;;
        production) assignment='{"serverDomain":"kooldns.cn","legacyControlAddr":"tunnel.kooldns.cn:4445"}' ;;
        test) assignment='{"serverDomain":"toany.net","legacyControlAddr":"tunnel.toany.net:4445","controlWssURLs":["wss://web.toany.net:9445/ws/control"],"publicWssURLs":["wss://web.toany.net:9445/__ws/public"]}' ;;
    esac
    printf '<key>EnvironmentVariables</key><dict><key>DDNSTO_TEST_SERVER_ASSIGNMENT_JSON</key><string>%s</string></dict>' "$(xml "$assignment")"
}
check_loaded_environment() {
    # Compare with the CURRENT authenticated definition, not the requested
    # target, so an explicitly authorized switch can inspect the old job.
    expected_assignment=
    if [ ! -f "$plist" ]; then
        # Repair may recover a removed definition from the still-loaded owned
        # job. Its program/path/config have already been authenticated.
        for job_environment in production test; do
            loaded_assignment=$(mac_plist_env=$job_environment; mac_environment_xml >/dev/null; printf '%s' "$assignment")
            if printf '%s\n' "$normalized" | grep -F -x -q "DDNSTO_TEST_SERVER_ASSIGNMENT_JSON => $loaded_assignment"; then
                if [ "$job_environment" != "$BUSINESS_ENV" ]; then
                    [ "$SWITCH_ENVIRONMENT" = 1 ] || fail '已加载服务的业务环境不同；确认后使用 --switch-environment'
                    environment_change=1
                fi
                return 0
            fi
        done
        if printf '%s\n' "$normalized" | grep -F -q DDNSTO_TEST_SERVER_ASSIGNMENT_JSON; then
            fail '服务定义缺失且加载环境无法确认；未修改设备'
        fi
        if [ "$BUSINESS_ENV" != production ]; then
            [ "$SWITCH_ENVIRONMENT" = 1 ] || fail '已加载服务默认 production；确认后使用 --switch-environment'
            environment_change=1
        fi
        return 0
    fi
    for job_environment in production test; do
        expected_xml=$(mac_plist_env=$job_environment; mac_environment_xml)
        if grep -F -x -q "$expected_xml" "$plist"; then
            expected_assignment=$(mac_plist_env=$job_environment; mac_environment_xml >/dev/null; printf '%s' "$assignment")
            break
        fi
    done
    if [ -n "$expected_assignment" ]; then
        printf '%s\n' "$normalized" | grep -F -x -q "DDNSTO_TEST_SERVER_ASSIGNMENT_JSON => $expected_assignment" ||
            fail '已加载服务的业务环境与受管定义不同；未修改设备，请核对 launchd 状态'
    elif printf '%s\n' "$normalized" | grep -F -q DDNSTO_TEST_SERVER_ASSIGNMENT_JSON; then
        fail '历史服务继承了未确认的业务环境；未修改设备'
    fi
}
managed_plist() {
    cat <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>Label</key><string>$LABEL</string>
<key>ProgramArguments</key><array><string>$(xml "$binary")</string><string>--config</string><string>$(xml "$config")</string></array>
<key>WorkingDirectory</key><string>$(xml "$CONFIG_DIR")</string>
$(mac_environment_xml)
<key>RunAtLoad</key><true/><key>KeepAlive</key><true/>
<key>StandardOutPath</key><string>$(xml "$CONFIG_DIR/stdout.log")</string>
<key>StandardErrorPath</key><string>$(xml "$CONFIG_DIR/stderr.log")</string>
</dict></plist>
EOF
}
check_state() {
    state=absent
    for directory in "$INSTALL_DIR" "$CONFIG_DIR" "$AGENTS_DIR"; do
        protected_parents "$directory"
        protected_path "$directory"
    done
    for file in "$config" "$binary" "$plist" "$marker" "$receipt"; do
        [ ! -L "$file" ] || fail 'managed files must not be symlinks'
        [ ! -e "$file" ] || [ -f "$file" ] || fail 'managed files must be regular'
        protected_path "$file"
    done
    protected_path "$config" private
    protected_path "$marker" private
    protected_path "$receipt" private
    # The client may restore 0777 on a later launch. Accept only this owned,
    # single-link identity inside an owner-private directory; never relax the
    # checks for configuration, receipts, executable or service definition.
    check_runtime_identity
    if [ -e "$binary" ] || [ -e "$config" ] || [ -e "$plist" ] || [ -e "$marker" ] || [ -e "$receipt" ] || [ -e "$CONFIG_DIR/.ddnsto_boot.cfg" ]; then
        [ -f "$marker" ] && [ -f "$config" ] || fail 'existing unmanaged or incomplete installation'
        retained_environment=
        case "$(cat "$marker")" in
            ddnsto-macos-v1) state=installed ;;
            ddnsto-macos-v1-retained) state=retained; retained_environment=production ;;
            ddnsto-macos-v1-retained:production) state=retained; retained_environment=production ;;
            ddnsto-macos-v1-retained:test) state=retained; retained_environment=test ;;
            *) fail 'unrecognized ownership marker' ;;
        esac
        if [ "$state" = retained ]; then
            [ ! -e "$binary" ] && [ ! -e "$plist" ] || fail 'retained installation contains unexpected files'
            if [ -n "$retained_environment" ] && [ "$retained_environment" != "$BUSINESS_ENV" ]; then
                [ "$SWITCH_ENVIRONMENT" = 1 ] && [ "$ACTION" = install ] || fail '保留配置的业务环境不同；确认重新安装并切换后使用 --switch-environment'
                environment_change=1
            fi
        else
            [ -f "$binary" ] || fail 'managed binary missing'
            if [ ! -f "$plist" ]; then
                # Recreate only an otherwise owned installation's definition.
                case "$ACTION" in install|repair|uninstall|status) ;; *) fail 'managed plist missing; use --action repair' ;; esac
            else
                # Only our complete generated definition is owned. Matching a
                # few XML fragments lets Program override the executable and
                # misses duplicate keys, environment and working-directory edits.
                # Preserve the existing repair contract for a disabled KeepAlive.
                actual_plist=$(sed 's,<key>KeepAlive</key><false/>,<key>KeepAlive</key><true/>,' "$plist")
                existing_environment=
                for mac_plist_env in production test legacy; do
                    expected_plist=$(managed_plist)
                    # Historical plist has no blank environment line.
                    [ "$mac_plist_env" != legacy ] || expected_plist=$(printf '%s\n' "$expected_plist" | sed '/^$/d')
                    if [ "$actual_plist" = "$expected_plist" ]; then existing_environment=$mac_plist_env; break; fi
                done
                mac_plist_env=$BUSINESS_ENV
                [ -n "$existing_environment" ] || fail 'existing unmanaged plist; migrate it before retrying'
                if [ "$existing_environment" = legacy ]; then
                    existing_environment=production
                fi
                if [ "$existing_environment" != "$BUSINESS_ENV" ]; then
                    [ "$SWITCH_ENVIRONMENT" = 1 ] || fail '业务环境不同；确认切换后使用 --switch-environment；未修改设备'
                    case "$ACTION" in install|update|repair) ;; *) fail '环境切换需要 ensure/install/update/repair，维护动作不会隐式切换' ;; esac
                    environment_change=1
                fi
            fi
        fi
    fi
    if [ -f "$config" ]; then
        check_config_shape
        if grep -E -i -q '^[[:space:]]*(remote_?addr|server_?addr|serverAssignment|serverDomain|bootConfigPath)[[:space:]]*:' "$config"; then
            fail '配置包含自定义服务器或启动记录路径，业务环境无法确认；未修改设备'
        fi
    fi
    if [ "$state" != absent ] && { [ -e "$CONFIG_DIR/.ddnsto_boot.cfg" ] ||
        { [ ! -f "$plist" ] && [ -z "${retained_environment:-}" ]; }; }; then
        # Confirm both the installation and any loaded job before chmod.
        # Preserve identity bytes and avoid restarting an already healthy job.
        check_job
        if [ ! -f "$plist" ] && [ -z "${retained_environment:-}" ] && [ "$job_present" = 0 ]; then
            if [ "$BUSINESS_ENV" != production ]; then
                [ "$SWITCH_ENVIRONMENT" = 1 ] || fail '历史安装默认 production；确认后使用 --switch-environment'
                environment_change=1
            fi
        fi
        if [ -e "$CONFIG_DIR/.ddnsto_boot.cfg" ]; then protect_runtime_identity; fi
    fi
}
check_job() {
    job_present=0
    job=$(launchctl print "$domain/$LABEL" 2>/dev/null) || return 0
    job_present=1
    [ "$state" = installed ] || fail 'existing unmanaged launchd job'
    validate_job
}
validate_job() {
    # Fail closed if a same-label job does not describe our exact file paths.
    normalized=$(printf '%s\n' "$job" | sed 's/^[[:space:]]*//; s/[[:space:]]*$//')
    printf '%s\n' "$normalized" | grep -F -x -q "program = $binary" &&
    printf '%s\n' "$normalized" | grep -F -x -q "path = $plist" &&
    printf '%s\n' "$normalized" | grep -F -x -q "$config" || fail 'existing unmanaged launchd job'
    check_loaded_environment
}
check_state
if [ "$default_install" = 1 ]; then
    # Ownership preflight precedes all diagnostic writes. Use a fresh private
    # directory, never a caller-provided log filename or an existing log file.
    mkdir -p "$CONFIG_DIR" || fail '无法创建私有诊断目录' 12
    protected_path "$CONFIG_DIR" private
    diagnostic_dir=$(mktemp -d "$CONFIG_DIR/.diagnostic.XXXXXX") || fail '无法创建私有诊断目录' 12
    diagnostic_path="$diagnostic_dir/events.log"
    if ! exec 9>"$diagnostic_path"; then
        diagnostic_path=
        fail '无法创建私有诊断记录' 12
    fi
    trap 'diagnostic_rc=$?; trap - EXIT; diagnostic_finish "$diagnostic_rc"; exit "$diagnostic_rc"' EXIT
    trap 'exit 129' HUP
    trap 'exit 130' INT
    trap 'exit 143' TERM
    diagnostic_event checking
fi
# Default diagnostics never capture raw external output, and child errors are
# not exposed as installer diagnostics. Structured launchd queries still return
# their data to the caller; explicit advanced actions retain their output.
launchctl() {
    if [ "$default_install" = 1 ]; then
        case "$1" in
            print|print-disabled) command launchctl "$@" 2>/dev/null ;;
            *) command launchctl "$@" >/dev/null 2>&1 ;;
        esac
    else
        command launchctl "$@"
    fi
}
installer_command() {
    if [ "${DDNSTO_HUMAN_OUTPUT:-0}" = 1 ] && [ "${2:-}" = download ]; then "$@"
    elif [ "$default_install" = 1 ]; then "$@" >/dev/null 2>&1
    else "$@"; fi
}
installer_output() {
    if [ "$default_install" = 1 ]; then "$@" 2>/dev/null
    else "$@"; fi
}
if [ "$ACTION" = update ] && [ ! -f "$marker" ]; then fail 'no existing installation; install first'; fi
if [ "$state" = retained ]; then
    case "$ACTION" in install|uninstall|status) ;; *) fail 'installation removed; use --action install to reuse retained configuration' ;; esac
fi
uninstall_managed() (
    # The caller holds the shared lock. Keep recoverable copies until every
    # owned file and the retained-state marker have been updated successfully.
    work=$(mktemp -d "${TMPDIR:-/tmp}/ddnsto-uninstall.XXXXXX")
    removed=0
    unloaded=0
    override_changed=0
    was_disabled=0
    was_loaded=0
    had_plist=0
    uninstall_cleanup() {
        code=$?
        trap - EXIT HUP INT TERM
        recovery_failed=0
        if [ "$code" != 0 ]; then
            if [ "$removed" = 1 ]; then
                cp -p "$work/binary" "$binary" || recovery_failed=1
                cp -p "$work/marker" "$marker" || recovery_failed=1
                if [ "$had_plist" = 1 ]; then cp -p "$work/plist" "$plist" || recovery_failed=1; fi
            fi
            if [ "$unloaded" = 1 ]; then
                launchctl enable "$domain/$LABEL" >&2 || recovery_failed=1
                launchctl bootstrap "$domain" "$plist" >&2 || recovery_failed=1
            fi
            if [ "$override_changed" = 1 ]; then
                if [ "$was_disabled" = 1 ]; then
                    launchctl disable "$domain/$LABEL" >&2 || recovery_failed=1
                else
                    launchctl enable "$domain/$LABEL" >&2 || recovery_failed=1
                fi
            fi
        fi
        if [ "$recovery_failed" = 1 ]; then
            printf 'DDNSTO：卸载恢复未完成；状态=需人工检查；下一步：保留并检查备份 %s；code=1\n' "$work" >&2
            exit 1
        fi
        rm -rf "$work"
        exit "$code"
    }
    trap uninstall_cleanup EXIT
    trap 'exit 129' HUP
    trap 'exit 130' INT
    trap 'exit 143' TERM
    cp -p "$binary" "$work/binary"
    cp -p "$marker" "$work/marker"
    if [ -f "$plist" ]; then cp -p "$plist" "$work/plist"; had_plist=1; fi
    launchctl print-disabled "$domain" > "$work/disabled" || fail 'cannot inspect launchd disabled state'
    if grep -E -q '^[[:space:]]*"com\.ddnsto\.client"[[:space:]]*=>[[:space:]]*(disabled|true)[[:space:]]*[;,]?[[:space:]]*$' "$work/disabled"; then was_disabled=1; fi
    if launchctl print "$domain/$LABEL" >/dev/null 2>&1; then was_loaded=1; fi
    # A missing on-disk definition cannot be restored after unloading. Repair
    # it first so uninstall retains a complete rollback path.
    [ "$was_loaded" = 0 ] || [ "$had_plist" = 1 ] || fail 'loaded service has no plist; use --action repair before uninstall'
    override_changed=1
    launchctl disable "$domain/$LABEL" || fail 'could not disable service'
    if [ "$was_loaded" = 1 ]; then
        launchctl bootout "$domain/$LABEL" || fail 'could not stop service'
        unloaded=1
    fi
    wait_job_unloaded
    removed=1
    rm -f "$binary" "$plist"
    printf 'ddnsto-macos-v1-retained:%s\n' "$BUSINESS_ENV" > "$marker"
    printf '%s\n' 'operation=uninstall local_service=not-installed configuration=retained cloud_status=unverified' '卸载完成：保留配置、设备身份和日志。默认重装请传入原账号 Token。'
)
manage_service() (
    # The parent owns the diagnostic exit record, including early failures.
    trap - EXIT
    domain="gui/$(id -u)"
    check_job
    if [ "$state" != installed ]; then
        if launchctl print "$domain/$LABEL" >/dev/null 2>&1; then fail 'existing unmanaged launchd job'; fi
        case "$ACTION" in status|uninstall) ;; *) fail 'no managed installation; install first' ;; esac
        printf 'local_service=not-installed configuration=%s cloud_status=unverified\n' "$state"
        exit 0
    fi
    launchctl print-disabled "$domain" >/dev/null || fail 'cannot access user launchd domain'
    if [ "$ACTION" = status ]; then
        if launchctl print "$domain/$LABEL" 2>/dev/null | grep -E -q 'pid = [1-9][0-9]*'; then
            printf '%s\n' 'local_service=running cloud_status=unverified'
        elif [ ! -f "$plist" ]; then
            printf '%s\n' 'local_service=needs-repair cloud_status=unverified'
        else
            printf '%s\n' 'local_service=stopped cloud_status=unverified'
        fi
        exit 0
    fi
    mkdir "$CONFIG_DIR/.install-lock" 2>/dev/null || fail 'another installation or service action is active'
    trap 'rmdir "$CONFIG_DIR/.install-lock"' EXIT
    trap 'exit 129' HUP
    trap 'exit 130' INT
    trap 'exit 143' TERM
    check_state
    if [ "$default_install" = 1 ]; then check_account; check_version; fi
    check_job
    if [ "$ACTION" = uninstall ]; then uninstall_managed; exit "$?"; fi
    if [ "$ACTION" = stop ]; then
        launchctl disable "$domain/$LABEL" || fail 'could not disable service'
        if launchctl print "$domain/$LABEL" >/dev/null 2>&1; then
            launchctl bootout "$domain/$LABEL" || fail 'could not stop service'
        fi
        wait_job_unloaded
        printf '%s\n' 'local_service=stopped cloud_status=unverified' '已停止并禁用登录启动。使用 --action start 恢复。'
        exit 0
    fi
    diagnostic_event starting
    [ "$default_install" != 1 ] || printf '%s\n' 'DDNSTO：正在启动并检查服务…' >&2
    launchctl enable "$domain/$LABEL" || fail 'could not enable service'
    if [ "$ACTION" = restart ] && launchctl print "$domain/$LABEL" >/dev/null 2>&1; then
        launchctl bootout "$domain/$LABEL" || fail 'could not stop service for restart'
        wait_job_unloaded
    fi
    if ! launchctl print "$domain/$LABEL" >/dev/null 2>&1; then
        launchctl bootstrap "$domain" "$plist" || fail 'could not load service'
    fi
    launchctl kickstart "$domain/$LABEL" || fail 'could not start service'
    stable_running
    printf '%s\n' 'DDNSTO：启动成功，本地服务稳定运行，已启用登录启动。'
    if [ "${DDNSTO_HUMAN_OUTPUT:-0}" != 1 ] || [ "$default_install" != 1 ]; then
        printf '%s\n' 'local_service=running cloud_status=unverified'
    fi
)
case "$ACTION" in install|update|repair|configure) ;; *) manage_service; exit "$?" ;; esac
case "$ACTION" in repair|configure) [ "$state" = installed ] || fail 'no managed installation';; esac
if [ -n "$TOKEN_FILE" ]; then
    [ -z "$TOKEN" ] || fail 'choose either token or token-file'
    [ -f "$TOKEN_FILE" ] && [ ! -L "$TOKEN_FILE" ] || fail 'token file must be regular'
    TOKEN=$(cat "$TOKEN_FILE"; printf '.')
    TOKEN=${TOKEN%.}
    TOKEN=${TOKEN%"
"}
fi
case "$TOKEN" in *"
"*|*"$(printf '\r')"*) fail 'token must be one line' ;; esac
yaml_token=$(printf '%s' "$TOKEN" | sed "s/'/''/g")
token_line="userToken: '$yaml_token'"
if [ "$default_install" = 1 ]; then
    [ -n "$TOKEN" ] || fail '缺少 Token，请通过 --token 或 --token-file 传入'
    [ "$state" = absent ] || check_account
fi
if [ "$ACTION" = configure ]; then
    [ -n "$TOKEN" ] || fail 'configure requires --token or --token-file'
elif [ -f "$config" ]; then
    [ -z "$TOKEN" ] || grep -F -x -q -- "$token_line" "$config" || fail 'existing token differs; edit configuration explicitly before reinstalling'
else
    [ -n "$TOKEN" ] || fail 'token is required on first installation'
fi
[ "$default_install" != 1 ] || printf '%s\n' 'DDNSTO：正在检查客户端版本…' >&2
if [ "$state" = installed ] && { [ "$ACTION" = install ] || [ "$ACTION" = update ]; }; then
    check_version
    if [ "$older" = 0 ] && { [ "$ACTION" = install ] || [ "$installed_version" != "$VERSION" ]; }; then
        if [ "$installed_version" = "$VERSION" ]; then
            printf 'DDNSTO：当前已是 %s，无需重新下载客户端。\n' "$installed_version" >&2
        else
            printf 'DDNSTO：保留已安装的较新版本 %s，不降级。\n' "$installed_version" >&2
        fi
        # Repair the owned definition as needed, without replacing newer bytes.
        if [ "$environment_change" = 1 ] || [ ! -f "$plist" ] || [ "$(cat "$plist")" != "$(managed_plist)" ]; then
            ACTION=repair
        else
            ACTION=start
            manage_service
            exit "$?"
        fi
    else
        ACTION=update
    fi
fi
if [ "$state" = retained ]; then check_version; fi
launchctl print "$domain" >/dev/null 2>&1 || fail '当前用户没有可用的图形登录会话，请登录 macOS 后重试'
if [ "$state" != absent ]; then check_job; fi
uid=$(id -u)
domain="gui/$uid"
work=$(mktemp -d "${TMPDIR:-/tmp}/ddnsto.XXXXXX")
changed=0
had_old=0
had_config=0
had_plist=0
had_marker=0
had_receipt=0
was_running=0
was_disabled=0
restore_disabled=0
candidate=
locked=0
cleanup() {
    code=$?
    trap - EXIT HUP INT TERM
    recovery_failed=0
    if [ "$changed" = 1 ]; then
        diagnostic_event rollback
        if job=$(launchctl print "$domain/$LABEL" 2>/dev/null); then
            if (validate_job) >/dev/null 2>&1; then
                launchctl bootout "$domain/$LABEL" >/dev/null 2>&1 || recovery_failed=1
                if launchctl print "$domain/$LABEL" >/dev/null 2>&1; then recovery_failed=1; fi
            else
                recovery_failed=1
            fi
        fi
        # Never replace files underneath a candidate that could still be live.
        # A failed stop retains all recovery material and reports uncertainty.
        if [ "$recovery_failed" = 1 ]; then
            printf '%s\n' 'DDNSTO：无法安全停止当前任务，未覆盖正在使用的文件。' >&2
        elif [ "$had_old" = 1 ]; then
            cp -p "$work/old-binary" "$binary" || recovery_failed=1
            cp -p "$work/old-config" "$config" || recovery_failed=1
            if [ "$had_plist" = 1 ]; then
                cp -p "$work/old-plist" "$plist" || recovery_failed=1
            elif [ "$was_running" = 1 ]; then
                # Recreate the known managed definition just long enough to
                # reload the prior job; then restore the missing-file state.
                cp -p "$work/plist" "$plist" || recovery_failed=1
            else
                rm -f "$plist" || recovery_failed=1
            fi
            if [ "$was_running" = 1 ]; then launchctl bootstrap "$domain" "$plist" >&2 || recovery_failed=1; fi
            if [ "$had_plist" = 0 ]; then rm -f "$plist" || recovery_failed=1; fi
        else
            rm -f "$binary" "$plist" || recovery_failed=1
            if [ "$had_config" = 0 ]; then rm -f "$config" "$marker" || recovery_failed=1; fi
        fi
        if [ "$recovery_failed" = 0 ] && [ "$had_marker" = 1 ]; then
            cp -p "$work/old-marker" "$marker" || recovery_failed=1
        fi
        if [ "$recovery_failed" = 0 ]; then
            if [ "$had_receipt" = 1 ]; then
                cp -p "$work/old-receipt" "$receipt" || recovery_failed=1
            else
                rm -f "$receipt" || recovery_failed=1
            fi
        fi
    fi
    # Also restore the override if enable itself failed before any file/job change.
    if [ "$code" != 0 ] && [ "$restore_disabled" = 1 ]; then
        launchctl disable "$domain/$LABEL" >&2 || recovery_failed=1
    fi
    [ -z "$candidate" ] || rm -f "$candidate"
    [ "$locked" = 0 ] || rmdir "$CONFIG_DIR/.install-lock"
    if [ "$recovery_failed" = 1 ]; then
        diagnostic_event recovery_failed
        printf 'DDNSTO：恢复未完成；状态=需人工检查；下一步：保留并检查备份 %s；code=1\n' "$work" >&2
        diagnostic_finish 1
        exit 1
    fi
    rm -rf "$work"
    [ "$code" = 0 ] || printf 'DDNSTO：操作失败，已尝试恢复；状态=需检查；下一步：检查本地服务及日志后重试；code=%s\n' "$code" >&2
    diagnostic_finish "$code"
    exit "$code"
}
trap cleanup EXIT
trap 'exit 129' HUP
trap 'exit 130' INT
trap 'exit 143' TERM
# Kept identical in the three standalone DDNSTO bootstrap sources; tested together.
# Only installer/native bootstrap uses this transport. Products use zsetup.
ddnsto_https_fetch() (
    case "$1" in https://*) ;; *) return 42 ;; esac
    url=$1 destination=$2 limit=$3
    ulimit -c 0 || return 42
    # POSIX shells use 512-byte blocks (some shells use 1024). Bound body AND
    # response diagnostics; final byte count is exact even for chunked bodies.
    ulimit -f "$(((limit + 511) / 512 + 128))" || return 42
    code=0 status=
    if command -v curl >/dev/null 2>&1; then
        status=$(curl -q --silent --proto '=https' --proto-redir '=https' \
            --connect-timeout 5 --max-time 20 --max-filesize "$limit" \
            --output "$destination" --write-out '%{http_code}' "$url" 2>/dev/null) || code=$?
        case "$code" in 0) ;; 6|7|28) return 41 ;; *) return 42 ;; esac
        case "$status" in 404|500|502|503|504) return 41 ;; esac
    else
        # --no-config must cover system wgetrc, ~/.wgetrc AND WGETRC. A plain
        # -e check_certificate=on cannot neutralize input/output/redirect config.
        version=$(LC_ALL=C wget --no-config --version 2>/dev/null) || version=
        case "$version" in
            'GNU Wget '*)
                case "$version" in *+https*) ;; *) version= ;; esac ;;
            *) version= ;;
        esac
        if [ -z "$version" ]; then
            printf '%s\n' 'DDNSTO: TLS certificate validation requires curl or GNU Wget with HTTPS and --no-config; BusyBox/uclient wget is unsupported' >&2
            return 42
        fi
        log="$destination.wget-response"
        pid= timer=
        finish_fetch() {
            [ -z "$pid" ] || { kill "$pid" 2>/dev/null || :; wait "$pid" 2>/dev/null || :; }
            [ -z "$timer" ] || { kill "$timer" 2>/dev/null || :; wait "$timer" 2>/dev/null || :; }
            rm -f "$log"
        }
        trap finish_fetch EXIT
        trap 'exit 42' HUP INT TERM
        LC_ALL=C wget --no-config --execute=check_certificate=on \
            --https-only --max-redirect=0 --tries=1 --timeout=5 \
            --no-netrc --no-hsts --no-verbose --server-response \
            -O "$destination" "$url" 2>"$log" &
        pid=$!
        # Wget's timeout is an idle timeout, not a total deadline. Reap both
        # watchdog and sleeper on success, failure, and signal.
        (
            sleeper=
            trap '[ -z "$sleeper" ] || { kill "$sleeper" 2>/dev/null; wait "$sleeper" 2>/dev/null; }; exit 0' HUP INT TERM
            sleep 20 & sleeper=$!
            wait "$sleeper" || exit 0
            kill "$pid" 2>/dev/null || :
        ) </dev/null >/dev/null 2>&1 &
        timer=$!
        wait "$pid" || code=$?
        pid=
        kill "$timer" 2>/dev/null || :
        wait "$timer" 2>/dev/null || :
        timer=
        # C-locale TLS diagnostics only veto fallback; HTTP status is parsed
        # structurally. Never expose response headers/URLs. GNU
        # --server-response emits indented HTTP status lines; headers cannot
        # masquerade as status lines without an HTTP/ prefix.
        set -f
        tls_error=0
        while IFS= read -r line; do
            # Exit 5 already rejects certificate errors below. Exit 4 also
            # covers handshake failures: recognize only GNU's nonindented
            # diagnostics, never TLS words in response headers or URLs.
            if [ "$code" = 4 ]; then
                case "$line" in
                    'Unable to establish SSL connection.'*|'GnuTLS: '*|'OpenSSL: '*) tls_error=1 ;;
                esac
            fi
            set -- $line
            case "${1:-}" in HTTP/*) status=${2:-} ;; esac
        done < "$log"
        [ "$tls_error" = 0 ] || return 42
        case "$code" in 0|8)
            case "$status" in 404|500|502|503|504) return 41 ;; esac ;;
        esac
        case "$status" in ''|200) ;; *) return 42 ;; esac
        case "$code" in 0) ;; 4|143) return 41 ;; *) return 42 ;; esac
    fi
    [ "$status" = 200 ] || return 42
    [ -f "$destination" ] && [ "$(wc -c < "$destination")" -le "$limit" ] || return 42
)

ensure_zsetup() {
    ZSETUP_BIN=$(installer_output bootstrap_zsetup_path) || fail 'zsetup stable bootstrap download/checksum failed; no client changes made' 11
}
printf 'DDNSTO：本次安装目标版本 %s。\n' "$VERSION" >&2
if [ "$ACTION" != repair ] && [ "$ACTION" != configure ]; then
    diagnostic_event installing
    # Bootstrap before taking the DDNSTO transaction lock. The shared
    # bootstrap owns temporary signal traps while it verifies the core.
    ensure_zsetup
fi
mkdir -p "$CONFIG_DIR"
mkdir "$CONFIG_DIR/.install-lock" 2>/dev/null || fail 'another installation is active'
locked=1
if [ "$ACTION" != repair ] && [ "$ACTION" != configure ]; then
    printf '%s\n' 'DDNSTO：正在下载并校验客户端…' >&2
    installer_command "$ZSETUP_BIN" download -o "$work/client.tar.gz" --sha256 "$archive_sha" \
        "https://fw.koolcenter.com/binary/ddnsto/macOS/ddnsto_darwin_cli_${VERSION}.tar.gz"
    installer_command tar -xzf "$work/client.tar.gz" -C "$work" "$member"
    [ -f "$work/$member" ] && [ ! -L "$work/$member" ] || fail 'missing regular client binary' 11
fi
# Revalidate ownership after locking; another installer may have just finished.
initial_state=$state
check_state
[ "$initial_state" = "$state" ] || fail 'installation changed; retry'
if [ "$default_install" = 1 ] && [ "$state" != absent ]; then check_account; fi
if [ "$ACTION" = update ] || [ "$state" = retained ] || { [ "$default_install" = 1 ] && [ "$state" != absent ]; }; then
    selected_version=$installed_version
    check_version
    [ "$selected_version" = "$installed_version" ] || fail '版本凭据已变化，请重新运行'
fi
check_job
mkdir -p "$CONFIG_DIR" "$INSTALL_DIR" "$AGENTS_DIR"
chmod 700 "$CONFIG_DIR"
if [ "$state" != absent ]; then
    [ "$ACTION" = configure ] || [ -z "$TOKEN" ] || grep -F -x -q -- "$token_line" "$config" || fail 'existing token differs'
elif launchctl print "$domain/$LABEL" >/dev/null 2>&1; then
    fail 'existing unmanaged launchd job; migrate it before retrying'
else
    [ -n "$TOKEN" ] || fail 'token is required on first installation'
fi
if [ -f "$binary" ]; then
    cp -p "$binary" "$work/old-binary"
    cp -p "$config" "$work/old-config"
    if [ -f "$plist" ]; then cp -p "$plist" "$work/old-plist"; had_plist=1; fi
    had_old=1
    if launchctl print "$domain/$LABEL" >/dev/null 2>&1; then was_running=1; fi
fi
if [ -f "$config" ]; then had_config=1; fi
if [ -f "$marker" ]; then
    cp -p "$marker" "$work/old-marker"
    had_marker=1
fi
if [ -f "$receipt" ]; then cp -p "$receipt" "$work/old-receipt"; had_receipt=1; fi
# Disabled overrides survive bootout and removal of the plist. Read them before
# changing files/services; macOS reports either "disabled" or "true".
launchctl print-disabled "$domain" > "$work/disabled-status" || fail 'cannot inspect launchd disabled state; no client changes made'
if grep -E -q '^[[:space:]]*"com\.ddnsto\.client"[[:space:]]*=>[[:space:]]*(disabled|true)[[:space:]]*[;,]?[[:space:]]*$' "$work/disabled-status"; then
    was_disabled=1
fi
if [ "$had_config" = 0 ]; then
    printf '%s\n' "$token_line" > "$work/config"
    printf "logPath: '%s'\n" "$(printf '%s' "$CONFIG_DIR/logs" | sed "s/'/''/g")" >> "$work/config"
fi
if [ "$ACTION" = configure ]; then
    # Only rewrite the installer's one-line scalar. Ambiguous/custom YAML
    # needs manual migration rather than an unsafe partial credential edit.
    [ "$(grep -c '^userToken:' "$config")" = 1 ] &&
        grep -E -q "^userToken: '([^']|'')*'$" "$config" || fail 'configure requires one installer-format userToken scalar'
    sed '/^userToken:/d' "$config" > "$work/config"
    printf '%s\n' "$token_line" >> "$work/config"
fi
managed_plist > "$work/plist"
if [ "$ACTION" != repair ] && [ "$ACTION" != configure ]; then
    candidate=$(mktemp "$INSTALL_DIR/.ddnsto.XXXXXX")
    cp "$work/$member" "$candidate"
    chmod 755 "$candidate"
fi
if [ "$was_disabled" = 1 ]; then
    printf '%s\n' 'DDNSTO：正在重新启用用户登录服务。' >&2
    restore_disabled=1
    launchctl enable "$domain/$LABEL"
fi
if [ "$was_running" = 1 ]; then launchctl bootout "$domain/$LABEL"; fi
changed=1
if [ -n "$candidate" ]; then mv -f "$candidate" "$binary"; fi
candidate=
if [ "$had_config" = 0 ] || [ "$ACTION" = configure ]; then cp "$work/config" "$config"; fi
chmod 600 "$config"
cp "$work/plist" "$plist"
diagnostic_event starting
printf '%s\n' 'DDNSTO：正在启动并检查服务…' >&2
launchctl bootstrap "$domain" "$plist"
launchctl kickstart -k "$domain/$LABEL"
stable_running
if [ "$ACTION" = repair ] || [ "$ACTION" = configure ]; then
    : # Preserve the version receipt for operations that keep the binary.
else
    digest=$(shasum -a 256 "$binary")
    printf '%s %s\n' "$VERSION" "${digest%% *}" > "$work/receipt"
    cp "$work/receipt" "$receipt"
    chmod 600 "$receipt"
fi
printf '%s\n' 'ddnsto-macos-v1' > "$marker"
changed=0
case "$ACTION" in
    repair|configure) result_label=启动成功; result_version=${installed_version:-unknown} ;;
    *) result_label=安装成功; result_version=$VERSION ;;
esac
if [ "${DDNSTO_HUMAN_OUTPUT:-0}" != 1 ] || [ "$default_install" != 1 ]; then
    printf '%s\n' "DDNSTO $result_version: operation=$ACTION local_service=running cloud_status=unverified"
fi
printf 'DDNSTO：%s，本地服务稳定运行，已启用登录启动。\n' "$result_label"
)
exit "$?"
fi

#!/bin/sh
set -eu

WORK_ROOT=${ZSETUP_ROOT:-/tmp/zsetup}
DEFAULT_PRIMARY_BASES="https://dl.istoreos.com/binary https://fw.d4ctech.com/binary https://fw20.koolcenter.com/binary"
DEFAULT_FALLBACK_BASE="https://fw.koolcenter.com/binary"
if [ -n "${ZSETUP_BOOTSTRAP_BASES:-}" ]; then
    BOOTSTRAP_BASES=$ZSETUP_BOOTSTRAP_BASES
    DIRECT_PRIMARY_BASES=$ZSETUP_BOOTSTRAP_BASES
    DIRECT_FALLBACK_BASE=
else
    BOOTSTRAP_BASES="$DEFAULT_PRIMARY_BASES $DEFAULT_FALLBACK_BASE"
    DIRECT_PRIMARY_BASES=$DEFAULT_PRIMARY_BASES
    DIRECT_FALLBACK_BASE=$DEFAULT_FALLBACK_BASE
fi
INSECURE_CONFIRMED=0

status() {
    printf '%s\n' "$*" >&2
}

bootstrap_notice() {
    if command -v zsetup_bootstrap_progress >/dev/null 2>&1; then
        zsetup_bootstrap_progress "$@"
    fi
    return 0
}

bootstrap_mips_byte_order() {
    type od >/dev/null 2>&1 || return 1
    set -- $(od -An -tu1 -N6 /bin/sh 2>/dev/null)
    [ "$#" -eq 6 ] && [ "$1" = 127 ] && [ "$2" = 69 ] && [ "$3" = 76 ] && [ "$4" = 70 ] && [ "$6" = 1 ]
}

bootstrap_arch() {
    case "$(uname -m 2>/dev/null || true)" in
        x86_64|amd64) ZSETUP_ARCH=x86_64 ;;
        aarch64|arm64) ZSETUP_ARCH=aarch64 ;;
        armv7l|armv7) ZSETUP_ARCH=armv7 ;;
        mipsel|mipsle) ZSETUP_ARCH=mipsel ;;
        mips)
            # uname alone does not identify byte order. ELF EI_DATA=1 is little endian.
            bootstrap_mips_byte_order || { echo "zsetup: MIPS byte order is unsupported or unknown" >&2; return 2; }
            ZSETUP_ARCH=mipsel ;;
        *) echo "zsetup: unsupported architecture" >&2; return 2 ;;
    esac
    case "$(uname -s 2>/dev/null || true)" in
        Darwin)
            ZSETUP_ARTIFACT="zsetup-macos-$ZSETUP_ARCH"
            ZSETUP_STABLE_PATH=zsetup/stable-macos ;;
        Linux)
            ZSETUP_ARTIFACT="zsetup-linux-$ZSETUP_ARCH"
            ZSETUP_STABLE_PATH=zsetup/stable ;;
        *) echo "zsetup: unsupported operating system" >&2; return 2 ;;
    esac
}

bootstrap_url() {
    scheme=$1
    base=$2
    path=$3
    authority_path=${base#*://}
    printf '%s://%s/%s\n' "$scheme" "${authority_path%/}" "$path"
}

bootstrap_fetch_from_base() {
    scheme=$1
    base=$2
    remote_path=$3
    destination=$4
    found=0
    url=$(bootstrap_url "$scheme" "$base" "$remote_path")
    bootstrap_notice source "$base"
    if type curl >/dev/null 2>&1; then
        found=1
        rm -f "$destination" 2>/dev/null || true
        if curl -fsSL --connect-timeout 10 --max-time 30 -o "$destination" "$url"; then
            return 0
        fi
        bootstrap_notice retry
    fi
    if type wget >/dev/null 2>&1; then
        found=1
        rm -f "$destination" 2>/dev/null || true
        if wget -q -T 10 -O "$destination" "$url"; then
            return 0
        fi
        bootstrap_notice retry
    fi
    [ "$found" -eq 1 ] || echo "zsetup: curl or wget is required for first bootstrap" >&2
    return 1
}

bootstrap_fetch() {
    scheme=$1
    remote_path=$2
    destination=$3
    for base in $BOOTSTRAP_BASES; do
        if bootstrap_fetch_from_base "$scheme" "$base" "$remote_path" "$destination"; then
            return 0
        fi
    done
    return 1
}

confirm_insecure_http() {
    [ "$INSECURE_CONFIRMED" -eq 0 ] || return 0
    echo "zsetup: all HTTPS bootstrap sources failed." >&2
    echo "WARNING: HTTP can be intercepted; both zsetup and checksum metadata may be replaced." >&2
    printf 'Continue with insecure HTTP bootstrap? [y/N] ' >&2
    confirm_file=${ZSETUP_CONFIRM_FILE:-/dev/tty}
    answer=
    if ! IFS= read -r answer < "$confirm_file"; then
        echo >&2
        echo "zsetup: HTTP bootstrap refused because no interactive confirmation is available" >&2
        return 1
    fi
    case "$answer" in
        y|Y|yes|YES) INSECURE_CONFIRMED=1; echo "zsetup: user accepted insecure HTTP bootstrap" >&2 ;;
        *) echo "zsetup: insecure HTTP bootstrap declined" >&2; return 1 ;;
    esac
}

read_stable_version() {
    file=$1
    IFS= read -r RESCUE_VERSION < "$file" || return 1
    case "$RESCUE_VERSION" in
        ''|*[!0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz._+-]*) return 1 ;;
    esac
    [ -n "$RESCUE_VERSION" ] && [ "${#RESCUE_VERSION}" -le 64 ] || return 1
    compatibility_version=${RESCUE_VERSION%%[-+]*}
    compatibility_major=${compatibility_version%%.*}
    compatibility_rest=${compatibility_version#*.}
    compatibility_minor=${compatibility_rest%%.*}
    compatibility_patch=${compatibility_rest#*.}
    case "$compatibility_major:$compatibility_minor:$compatibility_patch" in *[!0123456789:]*|::*|*::*) return 1 ;; esac
    if [ "$compatibility_major" -eq 0 ]; then
        [ "$compatibility_minor" -ge 5 ] || return 1
    fi
}

read_expected_sha256() {
    file=$1
    EXPECTED_SHA256=
    while IFS=' ' read -r digest name remainder; do
        name=${name#\*}
        if [ "$name" = "$ZSETUP_ARTIFACT" ] && [ -z "${remainder:-}" ]; then
            EXPECTED_SHA256=$digest
            break
        fi
    done < "$file"
    [ "${#EXPECTED_SHA256}" -eq 64 ] || return 1
    case "$EXPECTED_SHA256" in *[!0123456789abcdefABCDEF]*) return 1 ;; esac
}

have_hash_tool() {
    type sha256sum >/dev/null 2>&1 || type openssl >/dev/null 2>&1 ||
        type shasum >/dev/null 2>&1
}

hash_matches() {
    [ -f "$1" ] || return 1
    if [ -z "${EXPECTED_SHA256:-}" ]; then
        echo "zsetup: bootstrap SHA-256 verification skipped; HTTPS transport remains required" >&2
        return 0
    fi
    if type sha256sum >/dev/null 2>&1; then
        actual=$(sha256sum "$1")
        actual=${actual%% *}
    elif type openssl >/dev/null 2>&1; then
        actual=$(openssl dgst -sha256 "$1")
        actual=${actual##*= }
    elif type shasum >/dev/null 2>&1; then
        actual=$(shasum -a 256 "$1")
        actual=${actual%% *}
    else
        echo "zsetup: bootstrap SHA-256 tool disappeared before verification" >&2
        return 1
    fi
    [ "$actual" = "$EXPECTED_SHA256" ]
}

is_expected_zsetup() {
    [ -x "$1" ] && [ "$("$1" --version 2>/dev/null || true)" = "zsetup $RESCUE_VERSION" ]
}

find_existing_zsetup() {
    if [ -n "${ZSETUP_BIN:-}" ] && is_expected_zsetup "$ZSETUP_BIN"; then
        ACTIVE_ZSETUP=$ZSETUP_BIN
        return 0
    fi
    if is_expected_zsetup "$WORK_ROOT/rescue/$RESCUE_VERSION/zsetup"; then
        ACTIVE_ZSETUP="$WORK_ROOT/rescue/$RESCUE_VERSION/zsetup"
        return 0
    fi
    if command -v zsetup >/dev/null 2>&1; then
        system_zsetup=$(command -v zsetup)
        if is_expected_zsetup "$system_zsetup"; then
            ACTIVE_ZSETUP=$system_zsetup
            return 0
        fi
    fi
    return 1
}

fetch_bootstrap_metadata() {
    scheme=$1
    stable_file=$2
    sums_file=$3
    metadata_incomplete=0
    for base in $BOOTSTRAP_BASES; do
        bootstrap_fetch_from_base "$scheme" "$base" "$ZSETUP_STABLE_PATH" "$stable_file" || continue
        read_stable_version "$stable_file" || continue
        EXPECTED_SHA256=
        ZSETUP_RELEASE_PATH="zsetup/$RESCUE_VERSION"
        if [ "$ZSETUP_STABLE_PATH" = zsetup/stable-macos ]; then
            # macOS releases have their own namespace. Keep the historical
            # flat layout usable, but select binary and checksum as one pair.
            have_hash_tool || {
                echo "zsetup: macOS bootstrap requires a SHA-256 verification tool" >&2
                return 11
            }
            for release_path in "zsetup/macos/$RESCUE_VERSION" "zsetup/$RESCUE_VERSION"; do
                if bootstrap_fetch_from_base "$scheme" "$base" "$release_path/SHA256SUMS" "$sums_file" &&
                    read_expected_sha256 "$sums_file"; then
                    ZSETUP_RELEASE_PATH=$release_path
                    return 0
                fi
            done
            echo "zsetup: stable $RESCUE_VERSION has no valid checksum for $ZSETUP_ARTIFACT in macOS or flat release directories" >&2
            metadata_incomplete=1
            continue
        fi
        if have_hash_tool && bootstrap_fetch_from_base "$scheme" "$base" "$ZSETUP_RELEASE_PATH/SHA256SUMS" "$sums_file"; then
            # A fetched manifest which omits this platform is a broken release,
            # not permission to execute an unverified artifact from it.
            read_expected_sha256 "$sums_file" || {
                echo "zsetup: stable $RESCUE_VERSION does not publish $ZSETUP_ARTIFACT; release metadata must be repaired" >&2
                metadata_incomplete=1
                continue
            }
        fi
        return 0
    done
    [ "$metadata_incomplete" = 0 ] || return 11
    echo "zsetup: no source returned valid stable metadata over $scheme" >&2
    return 1
}

bootstrap_zsetup() {
    bootstrap_arch
    state_dir="$WORK_ROOT/bootstrap"
    mkdir -p "$state_dir"
    stable_file="$state_dir/.stable.$$"
    sums_file="$state_dir/.SHA256SUMS.$$"
    trap 'rm -f "$stable_file" "$sums_file" "${candidate:-}" 2>/dev/null || true' EXIT
    trap 'exit 129' HUP
    trap 'exit 130' INT
    trap 'exit 143' TERM

    metadata_scheme=https
    if fetch_bootstrap_metadata https "$stable_file" "$sums_file"; then
        :
    else
        metadata_rc=$?
        # An authenticated release missing this platform cannot be repaired by
        # HTTP, a different architecture, or silently downgrading the runtime.
        [ "$metadata_rc" != 11 ] || return 11
        confirm_insecure_http
        metadata_scheme=http
        fetch_bootstrap_metadata http "$stable_file" "$sums_file"
    fi

    if find_existing_zsetup; then
        bootstrap_notice cached
        trap - EXIT HUP INT TERM
        rm -f "$stable_file" "$sums_file" 2>/dev/null || true
        return 0
    fi

    rescue_dir="$WORK_ROOT/rescue/$RESCUE_VERSION"
    bootstrap_notice download
    rescue_bin="$rescue_dir/zsetup"
    candidate="$rescue_dir/.zsetup-download.$$"
    mkdir -p "$rescue_dir"
    if ! bootstrap_fetch https "$ZSETUP_RELEASE_PATH/$ZSETUP_ARTIFACT" "$candidate"; then
        confirm_insecure_http
        bootstrap_fetch http "$ZSETUP_RELEASE_PATH/$ZSETUP_ARTIFACT" "$candidate"
    fi
    hash_matches "$candidate" || {
        echo "zsetup: bootstrap checksum mismatch" >&2
        return 1
    }
    chmod 0755 "$candidate"
    is_expected_zsetup "$candidate" || {
        echo "zsetup: downloaded bootstrap has the wrong product or version" >&2
        return 1
    }
    mv -f "$candidate" "$rescue_bin"
    ACTIVE_ZSETUP=$rescue_bin
    trap - EXIT HUP INT TERM
    rm -f "$stable_file" "$sums_file" 2>/dev/null || true
    [ "$metadata_scheme" = https ] || echo "zsetup: insecure HTTP bootstrap completed with user consent" >&2
}

# Return the verified native path while confining bootstrap's temporary signal
# traps to a subprocess. Long-running installers can call this after installing
# their own transaction cleanup traps without losing those handlers.
bootstrap_zsetup_path() (
    bootstrap_zsetup
    printf '%s\n' "$ACTIVE_ZSETUP"
)

# Shared Linux installer policy. Native facts come only from canonical Rust
# zsetup; this file does not download, execute metadata or install packages.

installer_storage_error() { printf 'Installer storage: %s\n' "$*" >&2; }

installer_valid_directory() {
    case "$1" in
        /*) ;;
        *) installer_storage_error 'directory must be absolute'; return 2 ;;
    esac
    case "$1" in
        /|*/../*|*/..|*/./*|*/.|*//*|*'
'*|*'	'*) installer_storage_error 'directory must be a normalized non-root path'; return 2 ;;
    esac
}

# Pure layout; no directory is created and no permission is inferred from UID.
# The business adapter must separately validate that the requested scope works.
installer_layout() {
    is_app=$1
    case "$is_app" in ''|*[!a-z0-9_-]*) return 2 ;; esac
    INSTALLER_SCOPE=${installer_scope:-$2}
    case "$INSTALLER_SCOPE" in user|system) ;; *) installer_storage_error 'scope must be user or system'; return 2 ;; esac
    if [ "$INSTALLER_SCOPE" = user ]; then
        : "${HOME:?HOME is required for user installation}"
        installer_valid_directory "$HOME" || return $?
        INSTALLER_PREFIX=${installer_prefix:-$HOME/.local/lib/linkease/$is_app}
        INSTALLER_COMMAND="$HOME/.local/bin/$is_app"
    else
        INSTALLER_PREFIX=${installer_prefix:-/opt/linkease/$is_app}
        INSTALLER_COMMAND="$INSTALLER_PREFIX/current/bin/$is_app"
    fi
    INSTALLER_PREFIX=${INSTALLER_PREFIX%/}
    installer_valid_directory "$INSTALLER_PREFIX"
}

# Extra simultaneously needed bytes: download + expanded files + commit copies
# + backup copies. An existing version already occupies disk; count it again
# only if this transaction creates an additional copy. Unknown sizes are errors.
# Keep arithmetic within signed 32-bit POSIX shell range, including the margin.
installer_space_budget() {
    [ "$#" = 4 ] || return 2
    is_sum=0
    for is_size in "$@"; do
        case "$is_size" in ''|*[!0-9]*) installer_storage_error 'artifact size budget is unknown or invalid'; return 2 ;; esac
        [ "${#is_size}" -le 10 ] && [ "$is_size" -le 1900000000 ] || return 2
        # Reject leading zeroes so shell arithmetic cannot interpret octal.
        case "$is_size" in 0) ;; 0*) return 2 ;; esac
        is_sum=$((is_sum + is_size))
        [ "$is_sum" -le 1900000000 ] || return 2
    done
    INSTALLER_REQUIRED_BYTES=$((is_sum + (is_sum + 9) / 10 + 8388608))
}

# Check at planning and again under the installation lock before activation.
# Arguments: path, peak-extra byte budget, executes-files(0/1), needs-write(0/1).
# Explicit target paths do not silently authorize tmpfs or unknown backing.
installer_storage_check() {
    is_path=$1; is_needed=$2; is_exec=$3; is_write=$4
    case "$is_needed" in ''|*[!0-9]*) return 2 ;; esac
    [ "${#is_needed}" -le 10 ] && [ "$is_needed" -le 2147483647 ] || return 2
    case "$is_exec:$is_write" in 0:0|0:1|1:0|1:1) ;; *) return 2 ;; esac
    is_memory=$("$ZSETUP_BIN" storage "$is_path" get memory_backed) || {
        installer_storage_error 'storage probe unavailable; a Rust zsetup with storage support is required'; return 12;
    }
    case "$is_memory" in
        false) ;;
        true)
            # Only an adapter-owned temporary workspace may opt in. Installed
            # files always use the default persistent check.
            [ "${5:-persistent}" = temporary ] || {
                installer_storage_error "memory filesystem at $is_path; choose a persistent directory"; return 12;
            } ;;
        *) installer_storage_error "cannot establish persistent backing at $is_path; choose a verified directory"; return 12 ;;
    esac
    is_readonly=$("$ZSETUP_BIN" storage "$is_path" get read_only) || return 12
    [ "$is_readonly" = false ] || { installer_storage_error "read-only or unknown mount at $is_path"; return 12; }
    if [ "$is_exec" = 1 ]; then
        is_noexec=$("$ZSETUP_BIN" storage "$is_path" get noexec) || return 12
        [ "$is_noexec" = false ] || { installer_storage_error "execution is unavailable at $is_path"; return 12; }
    fi
    if [ "$is_write" = 1 ]; then
        is_writable=$("$ZSETUP_BIN" storage "$is_path" get writable) || return 12
        [ "$is_writable" = true ] || { installer_storage_error "write permission is required at $is_path"; return 12; }
    fi
    is_available=$("$ZSETUP_BIN" storage "$is_path" get available_bytes) || return 12
    case "$is_available" in ''|*[!0-9]*) return 12 ;; esac
    [ "$is_available" -ge "$is_needed" ] || {
        installer_storage_error "insufficient space at $is_path: need $is_needed bytes, available $is_available; choose another directory"; return 12;
    }
    is_inodes=$("$ZSETUP_BIN" storage "$is_path" get available_inodes) || return 12
    case "$is_inodes" in
        unknown) installer_storage_error "inode availability is unknown at $is_path" ;;
        ''|*[!0-9]*) return 12 ;;
        *) [ "$is_inodes" -gt 0 ] || { installer_storage_error "no free inodes at $is_path"; return 12; } ;;
    esac
}

# Directory selection never creates files. In unattended mode a failed check
# is terminal; only an actual foreground terminal may supply another location.
installer_storage_select() {
    INSTALLER_STORAGE_PATH=$1
    is_select_needed=$2; is_select_exec=$3; is_select_write=$4
    while :; do
        if installer_storage_check "$INSTALLER_STORAGE_PATH" "$is_select_needed" "$is_select_exec" "$is_select_write"; then
            return 0
        fi
        [ -t 0 ] || return 12
        printf 'Enter another persistent absolute directory (empty cancels): ' >&2
        IFS= read -r INSTALLER_STORAGE_PATH || return 12
        [ -n "$INSTALLER_STORAGE_PATH" ] || return 12
        installer_valid_directory "$INSTALLER_STORAGE_PATH" || return 2
    done
}

# A single peak budget covers both locations when they share a filesystem;
# checking the same budget on each path does not sum it twice. No files created.
installer_preflight() {
    installer_layout "$1" "$2" || return $?
    installer_storage_select "$INSTALLER_PREFIX" "$3" 1 "$4" || return $?
    INSTALLER_PREFIX=$INSTALLER_STORAGE_PATH
    INSTALLER_WORK_ROOT=${installer_work_dir:-${ZSETUP_WORK_DIR:-$INSTALLER_PREFIX/.staging}}
    installer_valid_directory "$INSTALLER_WORK_ROOT" || return $?
    installer_storage_select "$INSTALLER_WORK_ROOT" "$3" 1 "$4" || return $?
    INSTALLER_WORK_ROOT=$INSTALLER_STORAGE_PATH
    printf 'Install plan: application=%s scope=%s prefix=%s staging=%s peak-extra-bytes=%s\n' \
        "$1" "$INSTALLER_SCOPE" "$INSTALLER_PREFIX" "$INSTALLER_WORK_ROOT" "$3" >&2
}

# Compatibility B: measured ceilings, not authoritative artifact size metadata.
# Measurements: docs/2026-10-16-storage-measurements.json. Ceilings allow growth;
# a future product above them needs reviewed new script policy, never bypasses.
installer_policy() {
    INSTALLER_DOWNLOAD_BYTES=0; INSTALLER_EXPANDED_BYTES=0; INSTALLER_FILE_COUNT=0
    INSTALLER_RESERVE=8388608
    case "$1" in
        fastnet|fastpve|linkspace|ks-cli|kspeeder) INSTALLER_MAX_DOWNLOAD=33554432; INSTALLER_MAX_EXPANDED=0; INSTALLER_MAX_FILES=1 ;;
        ddnsto)
            if [ "${business_platform:-}" = linux ] && command -v ddnsto_linux_storage_policy >/dev/null 2>&1; then
                if [ -z "${DDNSTO_VERSION:-}" ] || [ "$DDNSTO_VERSION" = "$(ddnsto_pinned_version standard linux)" ]; then
                    ddnsto_linux_storage_policy
                    return $?
                fi
            fi
            INSTALLER_MAX_DOWNLOAD=33554432; INSTALLER_MAX_EXPANDED=67108864; INSTALLER_MAX_FILES=16 ;;
        linkease) INSTALLER_MAX_DOWNLOAD=134217728; INSTALLER_MAX_EXPANDED=268435456; INSTALLER_MAX_FILES=128 ;;
        *) return 2 ;;
    esac
    ib_commit_budget=$INSTALLER_MAX_EXPANDED
    [ "$ib_commit_budget" != 0 ] || ib_commit_budget=$INSTALLER_MAX_DOWNLOAD
    installer_space_budget "$INSTALLER_MAX_DOWNLOAD" "$INSTALLER_MAX_EXPANDED" "$ib_commit_budget" 0
    printf '%s\n' 'Artifact size metadata is incomplete; using measured safety ceilings, not a guaranteed space estimate.' >&2
}

installer_file_size() {
    [ -f "$1" ] && [ ! -L "$1" ] || return 11
    set -- $(wc -c < "$1")
    case "$1" in ''|*[!0-9]*) return 11 ;; esac
    INSTALLER_FILE_SIZE=$1
}

# Single canonical download adapter shared by all business policies. Metadata
# remains data; no source/eval, redirects/HTTPS/roots/SHA remain native-owned.
installer_download() {
    ib_relative=$1; ib_output=$2; ib_sha=${3:-}; ib_fresh=${4:-0}; ib_expected_size=${5:-}
    case "${ib_relative##*/}" in
        version.txt|ks-cli-version.txt|VERSION|VERSION_LITE|SHA256SUMS) ib_metadata=1; ib_limit=16384 ;;
        *) ib_metadata=0; ib_limit=$((INSTALLER_MAX_DOWNLOAD - INSTALLER_DOWNLOAD_BYTES)); [ "$ib_limit" -gt 0 ] || return 11 ;;
    esac
    # Cross-UID inputs are copied into the root-owned destination with native
    # bounds, then the ordinary native download path revalidates their digest.
    # Untrusted metadata is never imported as the root phase's authority.
    if [ "$ib_metadata" = 0 ] && [ -n "${ZSETUP_PRIVILEGED_STAGE:-}" ] && [ -n "$ib_sha" ]; then
        ib_prepared="$ZSETUP_PRIVILEGED_STAGE/${ib_relative##*/}"
        if [ -f "$ib_prepared" ] && [ ! -L "$ib_prepared" ]; then
            installer_exec_native "$ZSETUP_BIN" capture -o "$ib_output" --max-bytes "$ib_limit" --min-free-bytes "$INSTALLER_RESERVE" --timeout 30s -- cat "$ib_prepared" || return $?
        fi
    fi
    set -- "$ZSETUP_BIN" download -o "$ib_output" --max-bytes "$ib_limit" --min-free-bytes "$INSTALLER_RESERVE"
    [ -z "$ib_sha" ] || set -- "$@" --sha256 "$ib_sha"
    [ -z "${ib_expected_size:-}" ] || set -- "$@" --size "$ib_expected_size"
    [ "$ib_fresh" = 0 ] || set -- "$@" --no-cache
    [ -z "${ZSETUP_CA_FILE:-}" ] || set -- "$@" --ca-file "$ZSETUP_CA_FILE"
    for ib_base in $ZSETUP_SOURCE_BASES; do set -- "$@" "${ib_base%/}/$INSTALLER_REMOTE_APP/$ib_relative"; done
    [ -z "${ZSETUP_SOURCE_FALLBACK:-}" ] || set -- "$@" --fallback-url "${ZSETUP_SOURCE_FALLBACK%/}/$INSTALLER_REMOTE_APP/$ib_relative"
    installer_exec_native "$@" || return $?
    if [ "$ib_metadata" = 0 ]; then
        installer_file_size "$ib_output" || return $?
        INSTALLER_DOWNLOAD_BYTES=$((INSTALLER_DOWNLOAD_BYTES + INSTALLER_FILE_SIZE))
        [ "$INSTALLER_DOWNLOAD_BYTES" -le "$INSTALLER_MAX_DOWNLOAD" ] || return 11
    fi
}

installer_extract_member() {
    ib_output=$1; shift
    ib_remaining=$((INSTALLER_MAX_EXPANDED - INSTALLER_EXPANDED_BYTES))
    [ "$ib_remaining" -gt 0 ] && [ "$INSTALLER_FILE_COUNT" -lt "$INSTALLER_MAX_FILES" ] || return 11
    installer_exec_native "$ZSETUP_BIN" capture -o "$ib_output" --max-bytes "$ib_remaining" --min-free-bytes "$INSTALLER_RESERVE" -- "$@" || return $?
    installer_file_size "$ib_output" || return $?
    [ "$INSTALLER_FILE_SIZE" -gt 0 ] || return 11
    INSTALLER_EXPANDED_BYTES=$((INSTALLER_EXPANDED_BYTES + INSTALLER_FILE_SIZE))
    INSTALLER_FILE_COUNT=$((INSTALLER_FILE_COUNT + 1))
}

installer_exec_native() {
    if [ "${INSTALLER_TRANSACTION_ACTIVE:-0}" = 1 ]; then installer_owned_native "$@"; else "$@"; fi
}

# One shell coordinator owns the lease, transaction, native child and cleanup.
# Native download/capture own their task/connection/process trees. Do not wrap
# them in another run owner that could SIGKILL a coordinator before its join.
installer_transaction_begin() {
    umask 077
    INSTALLER_CHILD=
    INSTALLER_SPAWNING=0
    INSTALLER_SIGNAL=0
    INSTALLER_LOCK_HELD=0
    INSTALLER_TRANSACTION_ACTIVE=0
    transaction_dir=
    [ ! -L "$INSTALLER_WORK_ROOT" ] || return 12
    mkdir -p "$INSTALLER_WORK_ROOT" || return 12
    [ "$("$ZSETUP_BIN" storage "$INSTALLER_WORK_ROOT" get private_directory)" = true ] || {
        printf 'Installer: staging must be a private directory owned by the current user: %s\n' "$INSTALLER_WORK_ROOT" >&2
        return 12
    }
    INSTALLER_LOCK="$INSTALLER_WORK_ROOT/.install-lock"
    if ! mkdir "$INSTALLER_LOCK" 2>/dev/null; then
        printf 'Installer: active or interrupted transaction at %s; inspect/recover it before retrying.\n' "$INSTALLER_LOCK" >&2
        return 2
    fi
    INSTALLER_LOCK_HELD=1
    trap 'installer_transaction_exit $?' EXIT
    trap 'installer_transaction_signal 129' HUP
    trap 'installer_transaction_signal 130' INT
    trap 'installer_transaction_signal 143' TERM
    printf '%s\n' "$$" > "$INSTALLER_LOCK/owner"
    transaction_dir=$(mktemp -d "$INSTALLER_WORK_ROOT/.transaction.XXXXXX") || return 12
    printf '%s\n' "$$" > "$transaction_dir/.owner"
    INSTALLER_TRANSACTION_ACTIVE=1
}

installer_transaction_signal() {
    INSTALLER_SIGNAL=$1
    # During spawn, record the signal until the PID has been adopted. All other
    # phases exit through the single cleanup coordinator immediately.
    [ "$INSTALLER_SPAWNING" = 1 ] || exit "$INSTALLER_SIGNAL"
}

installer_owned_native() {
    [ "$1" = "$ZSETUP_BIN" ] || return 2
    [ "$INSTALLER_SIGNAL" = 0 ] || return "$INSTALLER_SIGNAL"
    INSTALLER_SPAWNING=1
    if [ "${INSTALLER_BRIDGE_OPEN:-0}" = 1 ]; then
        "$@" <&0 3>&- 4>&- &
    else
        "$@" <&0 &
    fi
    INSTALLER_CHILD=$!
    INSTALLER_SPAWNING=0
    [ "$INSTALLER_SIGNAL" = 0 ] || exit "$INSTALLER_SIGNAL"
    it_status=0
    wait "$INSTALLER_CHILD" || it_status=$?
    INSTALLER_CHILD=
    return "$it_status"
}

installer_transaction_cleanup() {
    if [ -n "$INSTALLER_CHILD" ]; then
        kill -TERM "$INSTALLER_CHILD" 2>/dev/null || true
        wait "$INSTALLER_CHILD" 2>/dev/null || true
        INSTALLER_CHILD=
    fi
    # Business rollback runs only after all native operations have joined.
    if [ -n "${INSTALLER_CLEANUP_HOOK:-}" ]; then
        # The original signal exit is retained by transaction_exit. Recovery
        # itself must be allowed to run joined native operations after cancel.
        INSTALLER_SIGNAL=0
        "$INSTALLER_CLEANUP_HOOK" || {
            printf 'Installer: recovery incomplete; staging and lease retained at %s\n' "$INSTALLER_WORK_ROOT" >&2
            return 12
        }
    fi
    installer_transaction_release_files
}

# Also used after a fully rolled-back fresh installation, while its app-wide
# lease remains held. Deletes only this coordinator's authenticated staging.
installer_transaction_release_files() {
    if [ -n "$transaction_dir" ]; then
        case "$transaction_dir" in "$INSTALLER_WORK_ROOT"/.transaction.*) ;; *) return 12 ;; esac
        [ ! -L "$transaction_dir" ] && [ ! -L "$transaction_dir/.owner" ] && [ -f "$transaction_dir/.owner" ] || return 12
        set -- $(wc -c < "$transaction_dir/.owner")
        [ "$1" -le 16 ] || return 12
        it_owner=
        IFS= read -r it_owner < "$transaction_dir/.owner" || return 12
        [ "$it_owner" = "$$" ] || return 12
        rm -rf "$transaction_dir" || return 12
        transaction_dir=
    fi
    if [ "$INSTALLER_LOCK_HELD" = 1 ]; then
        rm -f "$INSTALLER_LOCK/owner" || return 12
        rmdir "$INSTALLER_LOCK" || return 12
        INSTALLER_LOCK_HELD=0
    fi
    INSTALLER_TRANSACTION_ACTIVE=0
}

installer_transaction_exit() {
    it_exit=$1
    INSTALLER_EXIT_CODE=$it_exit
    trap - EXIT
    trap '' HUP INT TERM
    installer_transaction_cleanup || { [ "$it_exit" != 0 ] || it_exit=12; }
    exit "$it_exit"
}

installer_transaction_finish() {
    INSTALLER_EXIT_CODE=0
    installer_transaction_cleanup || return $?
    trap - EXIT HUP INT TERM
}

# Common options precede business arguments; -- ends installer parsing.
installer_dispatch() {
    il_app=$1; shift
    installer_scope=${ZSETUP_INSTALL_SCOPE:-}
    installer_prefix=${ZSETUP_INSTALL_PREFIX:-}
    installer_work_dir=
    il_seen_scope=0; il_seen_prefix=0; il_seen_work=0
    while [ "$#" -gt 0 ]; do
        case "$1" in
            --installer-scope|--installer-prefix|--installer-work-dir)
                [ "$#" -ge 2 ] && [ -n "$2" ] || return 2
                case "$1" in
                    --installer-scope) [ "$il_seen_scope" = 0 ] || return 2; installer_scope=$2; il_seen_scope=1 ;;
                    --installer-prefix) [ "$il_seen_prefix" = 0 ] || return 2; installer_prefix=$2; il_seen_prefix=1 ;;
                    *) [ "$il_seen_work" = 0 ] || return 2; installer_work_dir=$2; il_seen_work=1 ;;
                esac
                shift 2 ;;
            --) shift; break ;;
            --installer-*) printf 'Unknown installer option: %s\n' "$1" >&2; return 2 ;;
            *) break ;;
        esac
    done
    # Application ids are fixed safe tokens; split/join needs no external tool.
    il_function=$(IFS=-; set -- $il_app; IFS=_; printf '%s' "$*")
    "${il_function}_install" "$@"
}

# Linux system-service adapter. Business programs own registration/configuration;
# this coordinator owns protected payloads, activation, health and rollback.
# An optional unprivileged preparation hands off to a distinct root owner;
# the control pipe requests cancellation and the root owner joins rollback.
installer_require_root() {
    if [ "$("$ZSETUP_BIN" storage / get effective_uid)" != 0 ]; then
        printf '%s\n' 'Installer: this operation installs a system service and requires root.' \
            'Run the downloaded installer explicitly with sudo (or from a root shell); unattended installation never requests a password.' >&2
        return 2
    fi
}

installer_service_prepare() {
    SERVICE_APP=$1
    installer_layout "$1" system || return $?
    [ "$INSTALLER_SCOPE" = system ] || { printf 'Installer: %s requires system scope; user services are not supported.\n' "$1" >&2; return 2; }
    installer_require_root || return $?
    installer_policy "$1" || return $?
    installer_preflight "$1" system "$INSTALLER_REQUIRED_BYTES" 1 || return $?
    for service_protected_path in "$INSTALLER_PREFIX" "$INSTALLER_WORK_ROOT"; do
        [ "$("$ZSETUP_BIN" storage "$service_protected_path" get system_protected)" = true ] || {
            printf 'Installer: system payload/staging ancestors must be root-owned, without symlinks or group/other write access: %s\n' "$service_protected_path" >&2; return 12;
        }
    done
    case "$1" in
        ddnsto) SERVICE_NAME=com.linkease.ddnstoshell.service; SERVICE_CONFIG=/etc/ddnsto/ddnsto-config.json ;;
        linkease) SERVICE_NAME=com.linkease.linkeasedaemon.service; SERVICE_CONFIG= ;;
        *) return 2 ;;
    esac
    SERVICE_UNIT="/etc/systemd/system/$SERVICE_NAME"
    SERVICE_BACKEND=systemd
    if [ ! -d /run/systemd/system ] || ! command -v systemctl >/dev/null 2>&1; then
        printf '%s\n' 'Installer: migration of non-systemd service supervision is pending; retain the legacy installer for this system.' >&2
        return 2
    fi
    [ "$("$ZSETUP_BIN" storage "$SERVICE_UNIT" get system_protected)" = true ] || return 12
    if [ -n "$SERVICE_CONFIG" ]; then
        [ "$("$ZSETUP_BIN" storage "$SERVICE_CONFIG" get system_protected)" = true ] || return 12
    fi
    SERVICE_OLD=
    SERVICE_CHANGED=0; SERVICE_NEW_VERSION=0; SERVICE_CANDIDATE=; SERVICE_GOOD=0
    SERVICE_HAD_UNIT=0; SERVICE_WAS_ACTIVE=0; SERVICE_WAS_ENABLED=0; SERVICE_HAD_CONFIG=0; SERVICE_CONFIG_TOUCHED=0
    SERVICE_DEST_LOCK_HELD=0
    SERVICE_COMMAND="${HOME:?HOME is required}/.local/bin/$SERVICE_APP"
    SERVICE_ALIAS_USER=
    case "${SUDO_UID:-0}" in ''|*[!0-9]*) return 2 ;; esac
    if [ "${SUDO_UID:-0}" != 0 ]; then
        command -v getent >/dev/null 2>&1 && command -v runuser >/dev/null 2>&1 || {
            printf '%s\n' 'Installer: getent and runuser are required to create the sudo caller command without root writes into its HOME.' >&2; return 2;
        }
        SERVICE_ALIAS_USER=pending
    elif [ "$("$ZSETUP_BIN" storage "${SERVICE_COMMAND%/*}" get system_protected)" != true ]; then
        printf '%s\n' 'Installer: invoke sudo with its root HOME; do not preserve a user-writable HOME for root writes.' >&2; return 2;
    fi
    # Unknown old files or service definitions are migration conflicts, never
    # an invitation to stop another installer or replace package-owned files.
    if [ -e "$INSTALLER_PREFIX/.managed" ] || [ -L "$INSTALLER_PREFIX/.managed" ]; then
        [ "$("$ZSETUP_BIN" storage "$INSTALLER_PREFIX/.managed" get system_protected)" = true ] || return 12
        installer_file_size "$INSTALLER_PREFIX/.managed" || return 2
        [ "$INSTALLER_FILE_SIZE" -le 65 ] || return 2
        IFS= read -r service_owner < "$INSTALLER_PREFIX/.managed" || return 2
        [ "$service_owner" = "$SERVICE_APP" ] || return 2
        [ "$("$ZSETUP_BIN" storage "$INSTALLER_PREFIX" get system_protected)" = true ] || return 12
    else
        for service_entry in "$INSTALLER_PREFIX"/* "$INSTALLER_PREFIX"/.[!.]* "$INSTALLER_PREFIX"/..?*; do
            [ ! -e "$service_entry" ] && [ ! -L "$service_entry" ] || { printf 'Installer: unowned installation at %s\n' "$INSTALLER_PREFIX" >&2; return 2; }
        done
        for service_legacy in "/usr/bin/$1" "/usr/local/bin/$1" "/usr/sbin/$1" "$SERVICE_UNIT" "/etc/init.d/$SERVICE_NAME" "/etc/init.d/${SERVICE_NAME%.service}"; do
            [ ! -e "$service_legacy" ] && [ ! -L "$service_legacy" ] || { printf 'Installer: existing installation requires explicit migration: %s\n' "$service_legacy" >&2; return 2; }
        done
    fi
    for service_path in "$INSTALLER_PREFIX/versions" "$INSTALLER_PREFIX/.managed"; do [ ! -L "$service_path" ] || return 2; done
    installer_service_read_current || return $?
    umask 022
    mkdir -p "$INSTALLER_PREFIX" "$INSTALLER_PREFIX/versions" || return 12
    [ "$("$ZSETUP_BIN" storage "$INSTALLER_PREFIX/versions" get system_protected)" = true ] || return 12
    if [ ! -e "$INSTALLER_PREFIX/.managed" ]; then
        (set -C; printf '%s\n' "$SERVICE_APP" > "$INSTALLER_PREFIX/.managed") || return 2
    fi
    installer_transaction_begin || return $?
    INSTALLER_CLEANUP_HOOK=installer_service_cleanup
    # Optional app-wide lease: acquired before destination snapshots and held
    # through recovery. The hook may extend cleanup, never replace rollback.
    if command -v "${SERVICE_APP}_service_lock" >/dev/null 2>&1; then
        "${SERVICE_APP}_service_lock" || return $?
    fi
    if ! mkdir "$INSTALLER_PREFIX/.service-lock" 2>/dev/null; then
        printf 'Installer: active or interrupted destination transaction at %s/.service-lock\n' "$INSTALLER_PREFIX" >&2; return 2
    fi
    SERVICE_DEST_LOCK_HELD=1
    printf '%s\n' "$$" > "$INSTALLER_PREFIX/.service-lock/owner"
    # The preliminary check is read-only. Another coordinator may have
    # committed between it and our lock acquisition; snapshot only now.
    installer_service_read_current || return $?
    if [ "$SERVICE_ALIAS_USER" = pending ]; then
        installer_exec_native "$ZSETUP_BIN" capture -o "$transaction_dir/passwd" --max-bytes 4096 --timeout 5s -- getent passwd "$SUDO_UID" || return 2
        IFS=: read -r service_user service_pass service_uid service_gid service_gecos service_home service_shell < "$transaction_dir/passwd" || return 2
        [ "$service_uid" = "$SUDO_UID" ] && [ "$service_uid" != 0 ] && [ -n "$service_user" ] || return 2
        installer_valid_directory "$service_home" || return 2
        SERVICE_ALIAS_USER=$service_user
        SERVICE_COMMAND="$service_home/.local/bin/$SERVICE_APP"
    fi
    installer_exec_native "$ZSETUP_BIN" capture -o "$transaction_dir/fragment" --max-bytes 4096 --timeout 5s -- systemctl show --property=FragmentPath --value "$SERVICE_NAME" || return $?
    service_fragment=
    IFS= read -r service_fragment < "$transaction_dir/fragment" || service_fragment=
    [ -z "$service_fragment" ] || { [ "$service_fragment" = "$SERVICE_UNIT" ] && [ "$SERVICE_HAD_UNIT" = 1 ]; } || {
        printf 'Installer: existing service belongs to another installation: %s\n' "$service_fragment" >&2; return 2;
    }
    if [ "$SERVICE_HAD_UNIT" = 1 ]; then
        cp -p "$SERVICE_UNIT" "$transaction_dir/old-unit" || return 12
        if installer_service_manager is-active; then SERVICE_WAS_ACTIVE=1; fi
        if installer_service_manager is-enabled; then SERVICE_WAS_ENABLED=1; fi
    fi
    if [ -n "$SERVICE_CONFIG" ] && [ -e "$SERVICE_CONFIG" ]; then
        [ "$("$ZSETUP_BIN" storage "$SERVICE_CONFIG" get system_protected)" = true ] || return 12
        installer_file_size "$SERVICE_CONFIG" || return 2
        [ "$INSTALLER_FILE_SIZE" -le 16384 ] || return 11
        cp -p "$SERVICE_CONFIG" "$transaction_dir/old-config" || return 12
        SERVICE_HAD_CONFIG=1
    fi
    # This alias belongs to the invoking account. Privilege boundaries never
    # follow arbitrary HOME links to write a root-owned system file.
    if [ -z "$SERVICE_ALIAS_USER" ] && { [ -e "$SERVICE_COMMAND" ] || [ -L "$SERVICE_COMMAND" ]; }; then
        [ -L "$SERVICE_COMMAND" ] && [ "$(readlink "$SERVICE_COMMAND")" = "$INSTALLER_PREFIX/current/bin/$SERVICE_APP" ] || return 2
    fi
}

installer_service_read_current() {
    SERVICE_OLD=; SERVICE_HAD_UNIT=0
    if [ -L "$INSTALLER_PREFIX/current" ]; then
        SERVICE_OLD=$(readlink "$INSTALLER_PREFIX/current") || return 2
        case "$SERVICE_OLD" in versions/*) ;; *) return 2 ;; esac
        service_old_version=${SERVICE_OLD#versions/}
        installer_service_version "$service_old_version" || return 2
        [ -x "$INSTALLER_PREFIX/$SERVICE_OLD/bin/$SERVICE_APP" ] || return 2
        [ "$("$ZSETUP_BIN" storage "$INSTALLER_PREFIX/$SERVICE_OLD/bin/$SERVICE_APP" get system_protected)" = true ] || return 12
    elif [ -e "$INSTALLER_PREFIX/current" ]; then return 2
    fi
    if [ -e "$SERVICE_UNIT" ] || [ -L "$SERVICE_UNIT" ]; then
        [ -n "$SERVICE_OLD" ] || return 2
        installer_service_definition "$INSTALLER_PREFIX/$SERVICE_OLD/bin/$SERVICE_APP" || return 2
        SERVICE_HAD_UNIT=1
    fi
}

installer_service_alias() {
    # All user-controlled path traversal happens after dropping privilege.
    # Values are argv data, never interpolated into the fixed shell program.
    set -- /bin/sh -c 'set -eu
umask 077
directory=$1; application=$2; target=$3
command_path="$directory/$application"
if [ -e "$command_path" ] || [ -L "$command_path" ]; then
    [ -L "$command_path" ] && [ "$(readlink "$command_path")" = "$target" ] || exit 2
fi
mkdir -p "$directory"
candidate="$directory/.$application.$$"
trap '\''rm -f "$candidate"'\'' EXIT
ln -s "$target" "$candidate"
mv -f "$candidate" "$command_path"
' installer-alias "${SERVICE_COMMAND%/*}" "$SERVICE_APP" "$INSTALLER_PREFIX/current/bin/$SERVICE_APP"
    if [ -n "$SERVICE_ALIAS_USER" ]; then
        installer_exec_native "$ZSETUP_BIN" run -- runuser -u "$SERVICE_ALIAS_USER" -- "$@"
    else
        installer_exec_native "$ZSETUP_BIN" run -- "$@"
    fi
}

installer_service_version() {
    case "$1" in ''|*[!0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz._+-]*|.*|-*|+*|_*) return 2 ;; esac
    [ "${#1}" -le 64 ]
}

installer_service_manager() {
    service_action=$1
    if [ "$SERVICE_BACKEND" = systemd ]; then
        case "$service_action" in start|restart)
            if command -v "${SERVICE_APP}_service_before_start" >/dev/null 2>&1; then
                "${SERVICE_APP}_service_before_start" || return $?
            fi ;;
        esac
        case "$service_action" in
            is-active|is-enabled) installer_exec_native "$ZSETUP_BIN" run -- systemctl "$service_action" --quiet "$SERVICE_NAME" ;;
            reload) installer_exec_native "$ZSETUP_BIN" run -- systemctl daemon-reload ;;
            *) installer_exec_native "$ZSETUP_BIN" run -- systemctl "$service_action" "$SERVICE_NAME" ;;
        esac
    else
        case "$service_action" in
            reload|enable|disable) return 0 ;;
            is-active) service_action=status ;;
        esac
        installer_exec_native "$ZSETUP_BIN" run -- "$SERVICE_UNIT" "$service_action"
    fi
}

# Bounded files produced by the trusted native product only. Never source/eval
# a unit or execute configuration contents in the installer.
installer_service_definition() {
    installer_file_size "$SERVICE_UNIT" || return 2
    [ "$INSTALLER_FILE_SIZE" -le 16384 ] || return 11
    [ "$("$ZSETUP_BIN" storage "$SERVICE_UNIT" get system_protected)" = true ] || return 12
    service_expected=$1
    installer_service_escape_exec "$service_expected"
    service_expected_escaped=$service_escaped
    installer_service_escape_exec "${service_expected%/*}/.service-run"
    service_expected_wrapper=$service_escaped
    service_found=0
    while IFS= read -r service_line || [ -n "$service_line" ]; do
        case "$SERVICE_BACKEND:$service_line" in
            "systemd:ExecStart=$service_expected \"run\""|"systemd:ExecStart=\"$service_expected_escaped\" \"run\"") service_found=$((service_found + 1)) ;;
            "systemd:ExecStart=/bin/sh \"$service_expected_wrapper\"") service_found=$((service_found + 1)) ;;
            sysv:*"$service_expected"*) service_found=$((service_found + 1)) ;;
        esac
    done < "$SERVICE_UNIT"
    [ "$service_found" = 1 ]
}

# POSIX literal replacement, bounded by the normalized path limit. systemd
# command parsing is not shell parsing: escape quotes/backslashes/specifiers
# and literal dollar signs independently (systemd.service Command Lines).
installer_service_replace() {
    service_replaced=
    service_rest=$1; service_needle=$2; service_replacement=$3
    while :; do
        case "$service_rest" in
            *"$service_needle"*) service_replaced="$service_replaced${service_rest%%"$service_needle"*}$service_replacement"; service_rest=${service_rest#*"$service_needle"} ;;
            *) service_replaced="$service_replaced$service_rest"; break ;;
        esac
    done
}

installer_service_escape_exec() {
    service_escaped=$1
    installer_service_replace "$service_escaped" '\' '\\'; service_escaped=$service_replaced
    installer_service_replace "$service_escaped" '"' '\"'; service_escaped=$service_replaced
    installer_service_replace "$service_escaped" '%' '%%'; service_escaped=$service_replaced
    installer_service_replace "$service_escaped" '$' '$$'; service_escaped=$service_replaced
}

installer_service_quote_unit() {
    [ "$SERVICE_BACKEND" = systemd ] || return 0
    installer_service_escape_exec "${SERVICE_EXEC%/*}/.service-run"
    service_escaped_exec=$service_escaped
    # Conditions consume a raw path with unit specifier expansion, rather than
    # command-line unquoting; only '%' needs doubling here.
    installer_service_replace "$SERVICE_EXEC" '%' '%%'
    service_condition=$service_replaced
    service_exec_count=0
    while IFS= read -r service_line || [ -n "$service_line" ]; do
        case "$service_line" in
            ExecStart=*) printf 'ExecStart=/bin/sh "%s"\n' "$service_escaped_exec"; service_exec_count=$((service_exec_count + 1)) ;;
            ConditionFileIsExecutable=*) printf 'ConditionFileIsExecutable=%s\n' "$service_condition" ;;
            *) printf '%s\n' "$service_line" ;;
        esac
    done < "$SERVICE_UNIT" > "$transaction_dir/new-unit"
    [ "$service_exec_count" = 1 ] || return 11
    installer_exec_native "$ZSETUP_BIN" capture -o "$SERVICE_UNIT" --max-bytes 16384 --min-free-bytes "$INSTALLER_RESERVE" -- cat "$transaction_dir/new-unit"
}

installer_service_cached() {
    SERVICE_VERSION=$1; SERVICE_DIGEST=$2
    installer_service_version "$SERVICE_VERSION" || return 2
    SERVICE_VERSION_DIR="$INSTALLER_PREFIX/versions/$SERVICE_VERSION"
    SERVICE_EXEC="$SERVICE_VERSION_DIR/bin/$SERVICE_APP"
    SERVICE_CACHED=0
    [ ! -L "$SERVICE_VERSION_DIR" ] || return 2
    if [ -e "$SERVICE_VERSION_DIR" ]; then
        [ "$("$ZSETUP_BIN" storage "$SERVICE_VERSION_DIR/.arch" get system_protected)" = true ] || return 12
        installer_file_size "$SERVICE_VERSION_DIR/.arch" || return 2
        [ "$INSTALLER_FILE_SIZE" -le 32 ] || return 2
        IFS= read -r service_cached_arch < "$SERVICE_VERSION_DIR/.arch" || return 2
        [ "$service_cached_arch" = "$arch" ] || {
            printf '%s\n' 'Installer: cached payload architecture differs; use a new protected prefix or explicit migration.' >&2
            return 2
        }
        installer_file_size "$SERVICE_VERSION_DIR/.artifact-sha256" || return 2
        [ "$INSTALLER_FILE_SIZE" -le 160 ] || return 2
        IFS= read -r service_digest < "$SERVICE_VERSION_DIR/.artifact-sha256" || return 2
        [ "$service_digest" = "$SERVICE_DIGEST" ] || { printf 'Installer: immutable version has a different digest.\n' >&2; return 11; }
        [ -x "$SERVICE_EXEC" ] && [ ! -L "$SERVICE_EXEC" ] || return 11
        [ -x "$SERVICE_VERSION_DIR/bin/.service-run" ] && [ ! -L "$SERVICE_VERSION_DIR/bin/.service-run" ] || return 11
        for service_cached_file in "$SERVICE_EXEC" "$SERVICE_VERSION_DIR/.artifact-sha256"; do
            [ "$("$ZSETUP_BIN" storage "$service_cached_file" get system_protected)" = true ] || return 12
        done
        installer_file_size "$SERVICE_VERSION_DIR/.files" || return 11
        [ "$INSTALLER_FILE_SIZE" -le 16384 ] || return 11
        [ "$("$ZSETUP_BIN" storage "$SERVICE_VERSION_DIR/.files" get system_protected)" = true ] || return 12
        service_cached_count=0; service_cached_bytes=0
        while IFS= read -r service_cached_relative; do
            case "$service_cached_relative" in ''|/*|*[!0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz._+/-]*|../*|*/../*|*/..|./*|*/./*|*/.|*//* ) return 11 ;; esac
            service_cached_file="$SERVICE_VERSION_DIR/bin/$service_cached_relative"
            installer_file_size "$service_cached_file" || return 11
            service_cached_bytes=$((service_cached_bytes + INSTALLER_FILE_SIZE))
            service_cached_count=$((service_cached_count + 1))
            [ "$service_cached_count" -le "$INSTALLER_MAX_FILES" ] && [ "$service_cached_bytes" -le "$INSTALLER_MAX_EXPANDED" ] || return 11
            [ "$("$ZSETUP_BIN" storage "$service_cached_file" get system_protected)" = true ] || return 12
        done < "$SERVICE_VERSION_DIR/.files"
        [ "$service_cached_count" -gt 0 ] || return 11
        SERVICE_CACHED=1
        status '      Using verified cached installed version'
    fi
}

installer_service_copy() {
    service_relative=$1
    service_destination="$SERVICE_CANDIDATE/bin/$service_relative"
    mkdir -p "${service_destination%/*}" || return 12
    chmod 0755 "${service_destination%/*}"
    installer_exec_native "$ZSETUP_BIN" capture -o "$service_destination" --max-bytes "$INSTALLER_MAX_EXPANDED" --min-free-bytes "$INSTALLER_RESERVE" -- cat "$transaction_dir/products/$service_relative" || return $?
    chmod 0755 "$service_destination" || return 12
    printf '%s\n' "$service_relative" >> "$SERVICE_CANDIDATE/.files"
}

installer_service_stage() {
    SERVICE_CANDIDATE="$INSTALLER_PREFIX/versions/.candidate.$$"
    mkdir "$SERVICE_CANDIDATE" || return 12
    mkdir "$SERVICE_CANDIDATE/bin" || return 12
    chmod 0755 "$SERVICE_CANDIDATE" "$SERVICE_CANDIDATE/bin"
    : > "$SERVICE_CANDIDATE/.files"
    # systemd rejects quotes/backslashes in its executable word even when the
    # unit is correctly escaped. Its fixed executable is /bin/sh; this private,
    # root-owned wrapper performs a literal exec without evaluation of paths.
    installer_service_replace "$SERVICE_EXEC" "'" "'\\''"
    printf '#!/bin/sh\nexec '\''%s'\'' run\n' "$service_replaced" > "$SERVICE_CANDIDATE/bin/.service-run"
    chmod 0755 "$SERVICE_CANDIDATE/bin/.service-run"
    printf '%s\n' .service-run >> "$SERVICE_CANDIDATE/.files"
}

installer_service_commit_version() {
    printf '%s\n' "$SERVICE_DIGEST" > "$SERVICE_CANDIDATE/.artifact-sha256"
    printf '%s\n' "$arch" > "$SERVICE_CANDIDATE/.arch"
    chmod 0644 "$SERVICE_CANDIDATE/.artifact-sha256" "$SERVICE_CANDIDATE/.files" "$SERVICE_CANDIDATE/.arch" || return 12
    [ ! -e "$SERVICE_VERSION_DIR" ] && [ ! -L "$SERVICE_VERSION_DIR" ] || return 2
    mv "$SERVICE_CANDIDATE" "$SERVICE_VERSION_DIR" || return 12
    SERVICE_CANDIDATE=; SERVICE_NEW_VERSION=1
}

installer_service_activate() {
    installer_storage_check "$INSTALLER_PREFIX" "$INSTALLER_RESERVE" 1 1 || return $?
    [ "$("$ZSETUP_BIN" storage "$SERVICE_VERSION_DIR/bin" get system_protected)" = true ] || return 12
    if [ "$SERVICE_HAD_UNIT" = 1 ]; then installer_service_manager stop || return $?; fi
    SERVICE_CHANGED=1
    ln -s "versions/$SERVICE_VERSION" "$INSTALLER_PREFIX/.current.$$" || return 12
    mv -fT "$INSTALLER_PREFIX/.current.$$" "$INSTALLER_PREFIX/current" || return 12
    SERVICE_CONFIG_TOUCHED=1
    "${SERVICE_APP}_register" || return $?
    installer_service_definition "$SERVICE_EXEC" || { printf 'Installer: product returned success without the expected service definition.\n' >&2; return 11; }
    installer_service_quote_unit || return $?
    installer_service_manager reload || return $?
    installer_service_manager enable || return $?
    installer_service_manager start || return $?
    installer_service_manager is-active || return $?
    # Check once more after the immediate start return; an exiting daemon is
    # not accepted merely because its registration command returned zero.
    sleep 1
    installer_service_manager is-active || return $?
    # Optional business health runs inside the transaction, before aliases,
    # previous-pointer changes, the commit point, or old-version pruning.
    if command -v "${SERVICE_APP}_service_health" >/dev/null 2>&1; then
        "${SERVICE_APP}_service_health" || return $?
    fi
    installer_service_alias || return $?
    if [ -n "$SERVICE_OLD" ] && [ "$SERVICE_OLD" != "versions/$SERVICE_VERSION" ]; then
        ln -s "$SERVICE_OLD" "$INSTALLER_PREFIX/.previous.$$" || return 12
        mv -fT "$INSTALLER_PREFIX/.previous.$$" "$INSTALLER_PREFIX/previous" || return 12
    fi
    # Reach the commit point before pruning; current and previous are retained.
    SERVICE_GOOD=1; SERVICE_CHANGED=0; SERVICE_NEW_VERSION=0
    service_previous=$(readlink "$INSTALLER_PREFIX/previous" 2>/dev/null || true)
    for service_version_dir in "$INSTALLER_PREFIX"/versions/*; do
        [ -d "$service_version_dir" ] && [ ! -L "$service_version_dir" ] || continue
        service_target="versions/${service_version_dir##*/}"
        [ "$service_target" != "versions/$SERVICE_VERSION" ] && [ "$service_target" != "$service_previous" ] || continue
        [ -f "$service_version_dir/.artifact-sha256" ] && [ ! -L "$service_version_dir/.artifact-sha256" ] || continue
        rm -rf "$service_version_dir" || return 12
    done
    status "Installed $SERVICE_APP: $SERVICE_COMMAND (system service; $SERVICE_EXEC)"
}

installer_service_cleanup() {
    if [ "$SERVICE_CHANGED" = 1 ]; then
        printf 'Installer: restoring the previous installation and service.\n' >&2
        installer_service_manager stop || true
        if [ "$SERVICE_HAD_UNIT" = 1 ]; then
            cp -p "$transaction_dir/old-unit" "$SERVICE_UNIT" || return 1
        else
            installer_service_manager disable || return 1
            rm -f "$SERVICE_UNIT" || return 1
        fi
        if [ "$SERVICE_CONFIG_TOUCHED" = 1 ] && [ -n "$SERVICE_CONFIG" ]; then
            if [ "$SERVICE_HAD_CONFIG" = 1 ]; then cp -p "$transaction_dir/old-config" "$SERVICE_CONFIG" || return 1
            else rm -f "$SERVICE_CONFIG" || return 1; fi
        fi
        if [ -n "$SERVICE_OLD" ]; then
            ln -s "$SERVICE_OLD" "$INSTALLER_PREFIX/.restore.$$" || return 1
            mv -fT "$INSTALLER_PREFIX/.restore.$$" "$INSTALLER_PREFIX/current" || return 1
        else rm -f "$INSTALLER_PREFIX/current" || return 1; fi
        installer_service_manager reload || return 1
        if [ "$SERVICE_HAD_UNIT" = 1 ]; then
            if [ "$SERVICE_WAS_ENABLED" = 1 ]; then installer_service_manager enable || return 1
            else installer_service_manager disable || return 1; fi
        fi
        if [ "$SERVICE_WAS_ACTIVE" = 1 ]; then
            installer_service_manager start || return 1
            installer_service_manager is-active || return 1
        fi
        SERVICE_CHANGED=0
    fi
    [ -z "$SERVICE_CANDIDATE" ] || rm -rf "$SERVICE_CANDIDATE" || return 1
    if [ "$SERVICE_NEW_VERSION" = 1 ]; then rm -rf "$SERVICE_VERSION_DIR" || return 1; fi
    rm -f "$INSTALLER_PREFIX/.current.$$" "$INSTALLER_PREFIX/.previous.$$" "$INSTALLER_PREFIX/.restore.$$"
    if [ "$SERVICE_DEST_LOCK_HELD" = 1 ]; then
        rm -f "$INSTALLER_PREFIX/.service-lock/owner" || return 1
        rmdir "$INSTALLER_PREFIX/.service-lock" || return 1
        SERVICE_DEST_LOCK_HELD=0
    fi
}

# Native packages own their installed paths and services. Only their verified
# inputs, PM scratch/cache/list data and bounded receipts are managed here.
installer_package_persistent_preflight() {
    installer_preflight "$1" system "$INSTALLER_REQUIRED_BYTES" 1 || return $?
    for ip_path in "$INSTALLER_PREFIX" "$INSTALLER_WORK_ROOT"; do
        [ "$("$ZSETUP_BIN" storage "$ip_path" get system_protected)" = true ] || return 12
    done
}

# Adapter hooks retain persistent storage by default. Temporary adapters must
# validate their own private root and keep the installed target persistent.
installer_package_preflight() { installer_package_persistent_preflight "$@"; }
installer_package_work_check() { installer_storage_check "$INSTALLER_WORK_ROOT" "$INSTALLER_RESERVE" 0 1; }
installer_package_cache_location() { ip_cache_root="$INSTALLER_PREFIX/.packages"; }
installer_package_cache_protected() {
    [ "$("$ZSETUP_BIN" storage "$1" get system_protected)" = true ]
}

installer_package_prepare() {
    PACKAGE_APP=$1; PACKAGE_PHASE=preflight
    PACKAGE_CACHE=; INSTALLER_PACKAGE_CLEANUP=
    PACKAGE_DEST_LOCK_HELD=0
    PACKAGE_GLOBAL_LOCK_HELD=0
    installer_require_root || return $?
    installer_layout "$1" system || return $?
    [ "$INSTALLER_SCOPE" = system ] || return 2
    installer_policy "$1" || return $?
    # A package target cannot be relocated by changing the download directory.
    installer_storage_check / "$INSTALLER_REQUIRED_BYTES" 1 1 || {
        printf '%s\n' 'Installer: native package target / is unsuitable; moving its download cache does not relocate package-owned files. Keep the legacy entry until the system target is verified.' >&2
        return 12
    }
    installer_package_preflight "$1" || return $?
    [ ! -L "$INSTALLER_PREFIX/.managed" ] && [ ! -L "$INSTALLER_PREFIX/.package-manager" ] || return 2
    if [ -f "$INSTALLER_PREFIX/.managed" ]; then
        for ip_marker in "$INSTALLER_PREFIX/.managed" "$INSTALLER_PREFIX/.package-manager"; do
            [ "$("$ZSETUP_BIN" storage "$ip_marker" get system_protected)" = true ] || return 12
        done
        installer_file_size "$INSTALLER_PREFIX/.managed" || return 2
        [ "$INSTALLER_FILE_SIZE" -le 65 ] || return 2
        IFS= read -r ip_owner < "$INSTALLER_PREFIX/.managed" || return 2
        [ "$ip_owner" = "$PACKAGE_APP" ] || return 2
        installer_file_size "$INSTALLER_PREFIX/.package-manager" || return 2
        [ "$INSTALLER_FILE_SIZE" -le 8 ] || return 2
        IFS= read -r ip_manager < "$INSTALLER_PREFIX/.package-manager" || return 2
        [ "$ip_manager" = "$package_manager" ] || return 2
    else
        for ip_entry in "$INSTALLER_PREFIX"/* "$INSTALLER_PREFIX"/.[!.]* "$INSTALLER_PREFIX"/..?*; do
            [ ! -e "$ip_entry" ] && [ ! -L "$ip_entry" ] || return 2
        done
        umask 022
        mkdir -p "$INSTALLER_PREFIX" || return 12
        (set -C; printf '%s\n' "$PACKAGE_APP" > "$INSTALLER_PREFIX/.managed") || return 2
        (set -C; printf '%s\n' "$package_manager" > "$INSTALLER_PREFIX/.package-manager") || return 2
    fi
    [ ! -L "$INSTALLER_PREFIX/package-result" ] && [ ! -L "$INSTALLER_PREFIX/.packages" ] || return 2
    installer_transaction_begin || return $?
    INSTALLER_CLEANUP_HOOK=installer_package_cleanup
    # Native package/config state is global even when input caches use distinct
    # prefixes. This small root-owned lease serializes the whole app transaction.
    PACKAGE_GLOBAL_LOCK="/etc/zsetup/install-locks/$PACKAGE_APP"
    [ "$("$ZSETUP_BIN" storage "$PACKAGE_GLOBAL_LOCK" get system_protected)" = true ] || return 12
    umask 022
    mkdir -p /etc/zsetup/install-locks || return 12
    umask 077
    [ "$("$ZSETUP_BIN" storage /etc/zsetup/install-locks get system_protected)" = true ] || return 12
    mkdir "$PACKAGE_GLOBAL_LOCK" 2>/dev/null || return 2
    PACKAGE_GLOBAL_LOCK_HELD=1
    printf '%s\n' "$$" > "$PACKAGE_GLOBAL_LOCK/owner"
    if ! mkdir "$INSTALLER_PREFIX/.package-lock" 2>/dev/null; then
        printf 'Installer: active or interrupted destination transaction at %s/.package-lock\n' "$INSTALLER_PREFIX" >&2
        return 2
    fi
    PACKAGE_DEST_LOCK_HELD=1
    printf '%s\n' "$$" > "$INSTALLER_PREFIX/.package-lock/owner"
    mkdir -p "$transaction_dir/pm-tmp" "$transaction_dir/pm-cache" "$transaction_dir/pm-lists"
    # PM scratch is confined to the adapter's validated transaction workspace.
    TMPDIR="$transaction_dir/pm-tmp"; export TMPDIR
    for ip_existing in "/usr/bin/$PACKAGE_APP" "/usr/sbin/$PACKAGE_APP" "/usr/local/bin/$PACKAGE_APP"; do
        [ -e "$ip_existing" ] || [ -L "$ip_existing" ] || continue
        if [ "$package_manager" = opkg ]; then
            installer_exec_native "$ZSETUP_BIN" capture -o "$transaction_dir/owner" --max-bytes 4096 --timeout 5s -- opkg search "$ip_existing" || return 2
            ip_count=0
            while IFS= read -r ip_line; do
                case "$ip_line" in "$PACKAGE_APP - "*) ip_count=$((ip_count + 1)) ;; *) return 2 ;; esac
            done < "$transaction_dir/owner"
            [ "$ip_count" = 1 ] || return 2
        else
            installer_exec_native "$ZSETUP_BIN" capture -o "$transaction_dir/owner" --max-bytes 4096 --timeout 5s -- apk info --who-owns "$ip_existing" || return 2
            IFS= read -r ip_line < "$transaction_dir/owner" || return 2
            case "$ip_line" in "$ip_existing is owned by $PACKAGE_APP-"*) ;; *) return 2 ;; esac
        fi
    done
    PACKAGE_PHASE=download
}

installer_package_cache() {
    installer_service_version "$1" || return 2
    case "$2" in x86_64|aarch64|armv7|arm|mipsel) ;; *) return 2 ;; esac
    installer_package_cache_location || return $?
    ip_key="$package_manager-$1-$2"
    ip_previous=
    [ ! -L "$ip_cache_root/recent" ] || return 2
    if [ -f "$ip_cache_root/recent" ]; then
        installer_file_size "$ip_cache_root/recent" || return 2
        [ "$INSTALLER_FILE_SIZE" -le 128 ] || return 2
        IFS= read -r ip_previous < "$ip_cache_root/recent" || return 2
        case "$ip_previous" in ''|*[!0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz._+-]*|.*) return 2 ;; esac
    fi
    PACKAGE_CACHE="$ip_cache_root/$ip_key"
    [ ! -L "$PACKAGE_CACHE" ] || return 2
    mkdir -p "$PACKAGE_CACHE" || return 12
    installer_package_cache_protected "$PACKAGE_CACHE" || return 12
    [ ! -L "$PACKAGE_CACHE/.owned" ] || return 2
    if [ -e "$PACKAGE_CACHE/.owned" ]; then
        installer_package_cache_protected "$PACKAGE_CACHE/.owned" || return 12
        installer_file_size "$PACKAGE_CACHE/.owned" || return 2
        [ "$INSTALLER_FILE_SIZE" -le 65 ] || return 2
        IFS= read -r ip_owner < "$PACKAGE_CACHE/.owned" || return 2
        [ "$ip_owner" = "$PACKAGE_APP" ] || return 2
    else
        (set -C; printf '%s\n' "$PACKAGE_APP" > "$PACKAGE_CACHE/.owned") || return 12
    fi
    # Keep the current and preceding attempt, including verified recovery inputs
    # after a partial PM failure. Never pretend this rolls back package scripts.
    for ip_old in "$ip_cache_root"/*; do
        [ -d "$ip_old" ] && [ ! -L "$ip_old" ] || continue
        [ "${ip_old##*/}" != "$ip_key" ] && [ "${ip_old##*/}" != "$ip_previous" ] || continue
        installer_file_size "$ip_old/.owned" || continue
        [ "$INSTALLER_FILE_SIZE" -le 65 ] || continue
        IFS= read -r ip_owner < "$ip_old/.owned" || continue
        [ "$ip_owner" != "$PACKAGE_APP" ] || rm -rf "$ip_old" || return 12
    done
    printf '%s\n' "$ip_key" > "$transaction_dir/recent"
    mv -f "$transaction_dir/recent" "$ip_cache_root/recent" || return 12
}

installer_package_command() {
    installer_storage_check / "$INSTALLER_RESERVE" 1 1 || return $?
    installer_package_work_check || return $?
    PACKAGE_PHASE=$1; shift
    ip_query_output=
    if [ "$PACKAGE_PHASE" = query ]; then ip_query_output=$1; shift; fi
    case "$package_manager" in
        opkg) set -- opkg --cache "$transaction_dir/pm-cache" --tmp-dir "$transaction_dir/pm-tmp" --lists-dir "$transaction_dir/pm-lists" "$@" ;;
        apk) set -- apk --cache-dir "$transaction_dir/pm-cache" "$@" ;;
        *) return 2 ;;
    esac
    if [ -n "$ip_query_output" ]; then
        installer_exec_native "$ZSETUP_BIN" capture -o "$ip_query_output" --max-bytes 4096 --min-free-bytes "$INSTALLER_RESERVE" --timeout 5s -- "$@"
    else
        installer_exec_native "$ZSETUP_BIN" run -- "$@"
    fi
}

installer_package_immutable() {
    ip_marker=$1; ip_expected=$2
    [ ! -L "$ip_marker" ] || return 2
    if [ -f "$ip_marker" ]; then
        installer_file_size "$ip_marker" || return 2
        [ "$INSTALLER_FILE_SIZE" -le 128 ] || return 2
        IFS= read -r ip_record < "$ip_marker" || return 2
        ip_digest=${ip_record%%:*}
        case "$ip_digest" in ''|*[!0123456789abcdef]*) return 11 ;; esac
        [ "${#ip_digest}" = 64 ] && [ "$ip_digest" = "$ip_expected" ] || return 11
    fi
}

installer_package_cleanup() {
    if [ "$PACKAGE_DEST_LOCK_HELD" = 1 ]; then
    [ -z "$INSTALLER_PACKAGE_CLEANUP" ] || "$INSTALLER_PACKAGE_CLEANUP" || return 1
    printf 'application=%s\nmanager=%s\nphase=%s\nexit=%s\npackage_rollback=not_guaranteed\n' \
        "$PACKAGE_APP" "$package_manager" "$PACKAGE_PHASE" "${INSTALLER_EXIT_CODE:-0}" > "$INSTALLER_PREFIX/.package-result.$$" || return 1
    mv -f "$INSTALLER_PREFIX/.package-result.$$" "$INSTALLER_PREFIX/package-result" || return 1
    rm -f "$INSTALLER_PREFIX/.package-lock/owner" || return 1
    rmdir "$INSTALLER_PREFIX/.package-lock" || return 1
    PACKAGE_DEST_LOCK_HELD=0
    fi
    if [ "$PACKAGE_GLOBAL_LOCK_HELD" = 1 ]; then
        rm -f "$PACKAGE_GLOBAL_LOCK/owner" || return 1
        rmdir "$PACKAGE_GLOBAL_LOCK" || return 1
        PACKAGE_GLOBAL_LOCK_HELD=0
    fi
}

# Only the optional sudo bootstrap uses OS copy/hash tools. Ordinary root
# installs and all business downloads/hashes continue to use canonical zsetup.
# The root coordinator owns its monitor and installer; EOF requests cancellation
# and it joins the installer (including rollback) before releasing bootstrap files.
installer_privilege_root_code() {
    cat <<'ZSETUP_ROOT_COORDINATOR'
set -eu
PATH=/usr/sbin:/usr/bin:/sbin:/bin; export PATH
umask 077
exec 5>&1
exec 1>&2
root_directory=; root_child=; root_monitor=; root_ready=0; root_cancel=0; root_spawning=0
root_signal() { root_cancel=$1; trap '' HUP INT TERM; [ "$root_spawning" = 1 ] || exit "$root_cancel"; }
root_finish() {
    root_result=$1
    trap - EXIT
    trap '' HUP INT TERM
    if [ -n "$root_child" ]; then kill -TERM "$root_child" 2>/dev/null || true; wait "$root_child" 2>/dev/null || true; root_child=; fi
    if [ -n "$root_monitor" ]; then kill -TERM "$root_monitor" 2>/dev/null || true; wait "$root_monitor" 2>/dev/null || true; root_monitor=; fi
    if [ -n "$root_directory" ]; then
        case "$root_directory" in /tmp/zsetup-privileged.*) rm -rf "$root_directory" || root_result=12 ;; *) root_result=12 ;; esac
    fi
    [ "$root_ready" = 1 ] || printf E >&5
    printf '%03d\n' "$root_result" >&5 || true
    exec 5>&-
    exit "$root_result"
}
trap 'root_finish $?' EXIT
trap 'root_signal 129' HUP
trap 'root_signal 130' INT
trap 'root_signal 143' TERM
[ "$(id -u)" = 0 ] && [ "$1" = "${SUDO_UID:-0}" ] || exit 2
root_caller=$1; root_native=$2; root_native_sha=$3; root_program=$4; root_program_sha=$5
root_ca=$6; root_ca_sha=$7; root_prepared=$8; root_os=$9
shift 9
root_pm=$1; root_arch=$2; root_bases=$3; root_fallback=$4; root_prefix=$5; root_version=$6
shift 6
root_directory=$(mktemp -d /tmp/zsetup-privileged.XXXXXX) || exit 12
root_parent=$$
IFS= read -r root_stat < "/proc/$root_parent/stat" || exit 12
set -f; set -- "$@" # do not expand proc text as filenames in the monitor
# Save business argv before inspecting /proc positional fields in a function.
root_cookie() { IFS= read -r rc_line < "/proc/$root_parent/stat" || return 1; set -- $rc_line; [ "$#" -ge 22 ] || return 1; shift 21; printf '%s\n' "$1"; }
root_birth=$(root_cookie) || exit 12
exec 6<&0
root_spawning=1
(
    trap 'exit 0' HUP INT TERM
    while IFS= read -r root_control; do
        [ "$root_control" = G ] && (set -C; : > "$root_directory/go") || break
    done
    # The root PID is held until normal monitor join. The birth guard also
    # avoids signalling an unrelated process after an exceptional root SIGKILL.
    if [ "$(root_cookie 2>/dev/null || true)" = "$root_birth" ]; then kill -TERM "$root_parent" 2>/dev/null || true; fi
) <&6 6<&- 5>&- &
root_monitor=$!
exec 6<&-
root_spawning=0
[ "$root_cancel" = 0 ] || exit "$root_cancel"
root_run() {
    root_spawning=1
    "$@" </dev/null 5>&- &
    root_child=$!
    root_spawning=0
    [ "$root_cancel" = 0 ] || exit "$root_cancel"
    root_status=0
    wait "$root_child" || root_status=$?
    root_child=
    return "$root_status"
}
root_copy_verified() {
    rcv_source=$1; rcv_target=$2; rcv_sha=$3; rcv_blocks=$4
    case "$rcv_sha" in ''|*[!0123456789abcdef]*) return 11 ;; esac
    [ "${#rcv_sha}" = 64 ] || return 11
    # Nonblocking open and a hard count also bound FIFO/device/race inputs.
    root_run dd "if=$rcv_source" "of=$rcv_target" bs=32768 "count=$rcv_blocks" iflag=nonblock 2>/dev/null || return 12
    if command -v sha256sum >/dev/null 2>&1; then
        root_run /bin/sh -c 'exec sha256sum "$1" > "$2"' hash "$rcv_target" "$root_directory/hash" || return 12
        IFS= read -r rcv_actual < "$root_directory/hash" || return 12
        rcv_actual=${rcv_actual%% *}
    elif command -v openssl >/dev/null 2>&1; then
        root_run /bin/sh -c 'exec openssl dgst -sha256 "$1" > "$2"' hash "$rcv_target" "$root_directory/hash" || return 12
        IFS= read -r rcv_actual < "$root_directory/hash" || return 12
        rcv_actual=${rcv_actual##*= }
    else printf '%s\n' 'Privilege bootstrap needs sha256sum or openssl; use the explicit root installer when unavailable.' >&2; return 2; fi
    [ "$rcv_actual" = "$rcv_sha" ] || return 11
}
root_copy_verified "$root_native" "$root_directory/zsetup" "$root_native_sha" 2049 || exit $?
root_copy_verified "$root_program" "$root_directory/install.sh" "$root_program_sha" 33 || exit $?
chmod 0755 "$root_directory/zsetup"
if [ -n "$root_ca" ]; then root_copy_verified "$root_ca" "$root_directory/ca.pem" "$root_ca_sha" 33 || exit $?; root_ca="$root_directory/ca.pem"; fi
printf R >&5
root_ready=1
while [ ! -f "$root_directory/go" ]; do sleep .05; done
# User data is argv/environment data. Neither a configuration expression nor
# the original user-writable installer/native is executed with root privileges.
root_run env -i PATH="$PATH" HOME=/root SUDO_UID="$root_caller" \
    ZSETUP_BIN="$root_directory/zsetup" ZSETUP_INSTALLER_MODE=1 \
    ZSETUP_OS="$root_os" ZSETUP_PACKAGE_MANAGER="$root_pm" ZSETUP_ARCH="$root_arch" \
    ZSETUP_SOURCE_BASES="$root_bases" ZSETUP_SOURCE_FALLBACK="$root_fallback" ZSETUP_CA_FILE="$root_ca" \
    ZSETUP_PRIVILEGED_STAGE="$root_prepared" DDNSTO_VERSION="$root_version" \
    /bin/sh "$root_directory/install.sh" --installer-prefix "$root_prefix" -- "$@" || exit $?
exit 0
ZSETUP_ROOT_COORDINATOR
}

installer_privilege_hash() {
    if command -v sha256sum >/dev/null 2>&1; then
        ip_hash=$(sha256sum "$1") || return 12
        INSTALLER_HASH=${ip_hash%% *}
    elif command -v openssl >/dev/null 2>&1; then
        ip_hash=$(openssl dgst -sha256 "$1") || return 12
        INSTALLER_HASH=${ip_hash##*= }
    else
        printf '%s\n' 'Automatic privilege bootstrap needs sha256sum or openssl; run the installer explicitly as root instead.' >&2
        return 2
    fi
}

# The ordinary-user coordinator owns preparation and its sudo transport. Root
# owns privileged children; closing control requests root cancellation/join.
installer_privilege_read() {
    ip_read_count=$1
    installer_exec_native "$ZSETUP_BIN" capture -o "$transaction_dir/bridge-read" --max-bytes "$ip_read_count" --timeout 60s -- \
        dd "if=$transaction_dir/status" bs=1 "count=$ip_read_count" iflag=fullblock || return $?
    installer_file_size "$transaction_dir/bridge-read" || return 12
    [ "$INSTALLER_FILE_SIZE" = "$ip_read_count" ] || return 12
}

installer_privilege_result() {
    installer_privilege_read 4 || return $?
    ip_transport_only=0
    case "$(cat "$transaction_dir/bridge-read")" in
        T*)
            # A sudo transport exit after ready without a root result is a
            # protocol failure, but it must still be reaped before cleanup.
            ip_transport_code=$(cat "$transaction_dir/bridge-read")
            ip_transport_code=${ip_transport_code#T}
            installer_privilege_read 1 || return $?
            printf '%s\n' "$ip_transport_code" > "$transaction_dir/bridge-read"
            ip_transport_only=1
            ;;
    esac
    IFS= read -r ip_result < "$transaction_dir/bridge-read" || return 12
    case "$ip_result" in [012][0123456789][0123456789]) ;; *) return 12 ;; esac
    # decimal conversion without shell-dependent octal interpretation
    ip_h=${ip_result%??}; ip_t=${ip_result#?}; ip_t=${ip_t%?}; ip_o=${ip_result#??}
    INSTALLER_ROOT_RESULT=$((ip_h * 100 + ip_t * 10 + ip_o))
    [ "$INSTALLER_ROOT_RESULT" -le 255 ] || return 12
    INSTALLER_ROOT_ACK=1
    [ "$ip_transport_only" = 0 ] || return 12
}

installer_privilege_transport() {
    # A distinct ordinary-user owner reaps sudo even when its command policy
    # refuses startup before the root protocol exists. Caught signals interrupt
    # wait; repeat wait until the owned child actually exits.
    ip_transport_signal=0
    trap 'ip_transport_signal=1' HUP INT TERM
    exec 6<&0
    /usr/bin/sudo -n "$@" <&6 6<&- &
    ip_transport_pid=$!
    exec 6<&-
    while :; do
        ip_transport_exit=0
        wait "$ip_transport_pid" || ip_transport_exit=$?
        if [ "$ip_transport_signal" = 1 ]; then ip_transport_signal=0; continue; fi
        break
    done
    printf 'T%03d\n' "$ip_transport_exit" || true
    return "$ip_transport_exit"
}

installer_privilege_cleanup() {
    if [ "${INSTALLER_BRIDGE_OPEN:-0}" = 1 ]; then
        exec 3>&-
        # EOF is the only request across UIDs. Never kill the root coordinator
        # before its rollback/native operations have joined.
        if [ "$INSTALLER_ROOT_ACK" = 0 ]; then installer_privilege_result || return 1; fi
        ip_sudo_status=0
        wait "$INSTALLER_SUDO_PID" || ip_sudo_status=$?
        INSTALLER_SUDO_PID=
        exec 4>&-
        INSTALLER_BRIDGE_OPEN=0
        [ "$ip_sudo_status" = "$INSTALLER_ROOT_RESULT" ] || return 1
    fi
}

installer_privilege_install() {
    ip_app=$1; shift
    [ -x /usr/bin/sudo ] && /usr/bin/sudo -n true || {
        printf '%s\n' 'Installer: system service needs sudo credentials. Run sudo -v in a terminal and retry, or invoke the installer explicitly as root. No password prompt was started.' >&2
        return 2
    }
    installer_layout "$ip_app" system || return $?
    [ "$INSTALLER_SCOPE" = system ] || return 2
    if command -v "${ip_app}_privilege_policy" >/dev/null 2>&1; then
        "${ip_app}_privilege_policy" || return $?
    else
        installer_policy "$ip_app" || return $?
        installer_space_budget "$INSTALLER_MAX_DOWNLOAD" "$INSTALLER_MAX_EXPANDED" "$INSTALLER_MAX_EXPANDED" "$INSTALLER_MAX_DOWNLOAD" || return $?
    fi
    installer_storage_select "$INSTALLER_PREFIX" "$INSTALLER_REQUIRED_BYTES" 1 0 || return $?
    INSTALLER_PREFIX=$INSTALLER_STORAGE_PATH
    [ "$("$ZSETUP_BIN" storage "$INSTALLER_PREFIX" get system_protected)" = true ] || return 12
    INSTALLER_WORK_ROOT=${installer_work_dir:-${ZSETUP_WORK_DIR:-$HOME/.local/state/linkease/$ip_app/.staging}}
    installer_valid_directory "$INSTALLER_WORK_ROOT" || return $?
    installer_storage_select "$INSTALLER_WORK_ROOT" "$INSTALLER_REQUIRED_BYTES" 1 1 || return $?
    INSTALLER_WORK_ROOT=$INSTALLER_STORAGE_PATH
    printf 'Prepare as uid=%s: prefix=%s staging=%s; privileged commit uses protected prefix/.staging\n' "$ip_uid" "$INSTALLER_PREFIX" "$INSTALLER_WORK_ROOT" >&2
    installer_transaction_begin || return $?
    # Shared metadata/version selection, no extracted business program executes
    # under the ordinary account during preparation.
    SERVICE_APP=$ip_app
    "${ip_app}_linux_metadata" || return $?
    case "$ip_app" in
        ddnsto)
            installer_service_cached "$version_num" "$digest" || return $?
            if [ "$SERVICE_CACHED" != 1 ]; then
                if command -v ddnsto_privilege_download >/dev/null 2>&1; then ddnsto_privilege_download || return $?
                else installer_download "linux-binary/$archive_name" "$transaction_dir/$archive_name" "$digest" || return $?; fi
            fi
            # Older adapters retain their original token-only protocol.
            if command -v ddnsto_privilege_args >/dev/null 2>&1; then
                ddnsto_privilege_args || return $?
                set -- --action "$DDNSTO_ROOT_ACTION" --env "$DDNSTO_ROOT_ENV"
                [ "$DDNSTO_ROOT_SWITCH_ENVIRONMENT" != 1 ] || set -- "$@" --switch-environment
                [ -z "$DDNSTO_ROOT_TOKEN" ] || set -- "$@" --token "$DDNSTO_ROOT_TOKEN"
                if [ -n "${LINUX_VARIANT:-}" ]; then
                    if [ "$LINUX_VARIANT" = zig ]; then set -- "$@" --force-version lite
                    else set -- "$@" --force-version standard; fi
                fi
            else
                set -- --token "$TOKEN"
            fi
            ;;
        linkease)
            installer_service_cached "$version_num" "$le_archive_sha:$le_mount_sha" || return $?
            if [ "$SERVICE_CACHED" = 0 ]; then
                installer_download "$relative_folder/$archive_name" "$transaction_dir/$archive_name" "$le_archive_sha" || return $?
                installer_download "$relative_folder/$mount_name" "$transaction_dir/$mount_name" "$le_mount_sha" || return $?
            fi
            set -- --version "$version_num"
            ;;
        *) return 2 ;;
    esac
    installer_privileged_program > "$transaction_dir/root-program" || return 12
    installer_privilege_hash "$ZSETUP_BIN" || return $?
    ip_native_sha=$INSTALLER_HASH
    installer_privilege_hash "$transaction_dir/root-program" || return $?
    ip_program_sha=$INSTALLER_HASH
    ip_ca_sha=
    if [ -n "${ZSETUP_CA_FILE:-}" ]; then installer_privilege_hash "$ZSETUP_CA_FILE" || return $?; ip_ca_sha=$INSTALLER_HASH; fi
    mkfifo "$transaction_dir/control" "$transaction_dir/status" || return 12
    exec 3<> "$transaction_dir/control"
    exec 4<> "$transaction_dir/status"
    INSTALLER_BRIDGE_OPEN=1; INSTALLER_ROOT_ACK=0; INSTALLER_SUDO_PID=
    INSTALLER_CLEANUP_HOOK=installer_privilege_cleanup
    INSTALLER_SPAWNING=1
    (
    # Close permanently in this subshell. Redirecting a shell function's FD3
    # alone saves a hidden restoration descriptor and keeps the control writer
    # alive, preventing root from observing cancellation EOF.
    exec 3>&- 4>&-
    installer_privilege_transport /bin/sh -eu -c "$(installer_privilege_root_code)" zsetup-root \
        "$ip_uid" "$ZSETUP_BIN" "$ip_native_sha" "$transaction_dir/root-program" "$ip_program_sha" \
        "${ZSETUP_CA_FILE:-}" "$ip_ca_sha" "$transaction_dir" "$os" "$package_manager" "$arch" \
        "$ZSETUP_SOURCE_BASES" "${ZSETUP_SOURCE_FALLBACK:-}" "$INSTALLER_PREFIX" "${DDNSTO_VERSION:-}" "$@" \
    ) < "$transaction_dir/control" > "$transaction_dir/status" &
    INSTALLER_SUDO_PID=$!
    INSTALLER_SPAWNING=0
    [ "$INSTALLER_SIGNAL" = 0 ] || exit "$INSTALLER_SIGNAL"
    installer_privilege_read 1 || return $?
    ip_ready=$(cat "$transaction_dir/bridge-read")
    case "$ip_ready" in
        R) printf 'G\n' >&3 ;;
        E) installer_privilege_result || return $?; return "$INSTALLER_ROOT_RESULT" ;;
        T) installer_privilege_result || return $?; return 2 ;;
        *) return 12 ;;
    esac
    installer_privilege_result || return $?
    ip_return=$INSTALLER_ROOT_RESULT
    installer_transaction_finish || return $?
    return "$ip_return"
}


# Business logic: maintained in sources/ddnsto/business.sh
# Metadata for DDNSTO only. Prefer native stat, but minimal OpenWrt firmware
# may omit both stat and its BusyBox applet. Never replace checks with success.
ddnsto_file_fields() (
    [ "$#" = 1 ] && [ ! -L "$1" ] || return 1
    if command -v stat >/dev/null 2>&1; then
        # BSD stat L contains only rwx; M is required for sticky/set-ID bits.
        if [ "$(uname -s)" = Darwin ]; then stat -f '%u %Mp%Lp %l' "$1"
        else stat -c '%u %a %h' "$1"; fi
        return $?
    fi
    # Only unambiguous paths and regular files/directories. Reject ACL markers,
    # unexpected listing formats and symlinks rather than guessing permissions.
    case "$1" in /*) ;; *) return 1 ;; esac
    case "$1" in *[!a-zA-Z0-9_./-]*) return 1 ;; esac
    expected_path=$1
    listing=$(LC_ALL=C TIME_STYLE=locale ls -dn "$1") || return 1
    set -f
    IFS=$(printf ' \t\n_')
    IFS=${IFS%_}
    set -- $listing
    [ "$#" = 9 ] && [ "$9" = "$expected_path" ] || return 1
    permissions=$1 links=$2 owner=$3
    case "$owner:$links" in *[!0-9:]*) return 1 ;; esac
    [ -n "$owner" ] && [ -n "$links" ] && [ "$links" -gt 0 ] || return 1
    case "$permissions" in
        [-d][r-][w-][xsS-][r-][w-][xsS-][r-][w-][xtT-]) ;;
        *) return 1 ;;
    esac
    bits=${permissions#?} mode=0 special=0 position=0
    while [ -n "$bits" ]; do
        character=${bits%"${bits#?}"}; bits=${bits#?}
        position=$((position + 1))
        case "$character" in -|S|T) bit=0 ;; *) bit=1 ;; esac
        mode=$((mode * 2 + bit))
        case "$position:$character" in
            3:s|3:S) special=$((special + 2048)) ;;
            6:s|6:S) special=$((special + 1024)) ;;
            9:t|9:T) special=$((special + 512)) ;;
        esac
    done
    printf '%s %o %s\n' "$owner" "$((mode + special))" "$links"
)

# Restricted interface used by Linux/OpenWrt protection checks. This is not a
# replacement stat executable and is never installed into the system PATH.
ddnsto_stat() (
    [ "$#" = 3 ] && [ "$1" = -c ] || return 1
    format=$2
    fields=$(ddnsto_file_fields "$3") || return 1
    set -- $fields
    [ "$#" = 3 ] || return 1
    case "$format" in
        %u) printf '%s\n' "$1" ;;
        %a) printf '%s\n' "$2" ;;
        %h) printf '%s\n' "$3" ;;
        *) return 1 ;;
    esac
)

# Validate storage ancestors before privileged DDNSTO adapters create or
# replace files.  These are filesystem-safety primitives, not zsetup version
# policy, so they live with the portable metadata implementation.
ddnsto_bootstrap_safe_ancestors() (
    case "$1" in /*) ;; *) return 1 ;; esac
    case "$1/" in *//*|*/./*|*/../*) [ "$1" = / ] || return 1 ;; esac
    directory=$1
    while :; do
        [ -d "$directory" ] && [ ! -L "$directory" ] || return 1
        owner=$(ddnsto_stat -c %u "$directory") || return 1
        mode=$(ddnsto_stat -c %a "$directory") || return 1
        [ "$owner" = 0 ] || [ "$owner" = "$(id -u)" ] || return 1
        if [ "$((0$mode & 0022))" -ne 0 ]; then
            [ "$owner" = 0 ] && [ "$((0$mode & 01000))" -ne 0 ] || return 1
        fi
        [ "$directory" != / ] || break
        directory=${directory%/*}
        [ -n "$directory" ] || directory=/
    done
)

ddnsto_bootstrap_private_dir() (
    [ ! -L "$1" ] || return 1
    if [ ! -e "$1" ]; then
        (umask 077; mkdir "$1") || return 1
    fi
    [ -d "$1" ] && [ "$(ddnsto_stat -c %u "$1")" = "$(id -u)" ] &&
        [ "$(ddnsto_stat -c %a "$1")" = 700 ]
)

# Generated from templates/managed-cli.sh.in and platform-releases.json; edit those sources, then run scripts/build-entrypoints.py.
ddnsto_usage() {
    printf '%s\n' 'Usage: ddnsto-install.sh [--plan] [--action doctor|ensure|install|update|status|start|stop|restart|repair|configure|uninstall|download] [--platform auto|linux|openwrt|macos|windows|synology|asus|qnap|unraid] [--method auto|native|docker] [--token TOKEN | --token-file FILE] [--force-version lite|standard] [--verify-status]' \
        '默认 ensure：必须提供 Token，自动安装/升级/启用启动，不降级，不切换账号；仅验证本地稳定运行，不判断设备在线。' \
        '群晖 DSM 7 支持自动安装/升级/启动，需管理员 sudo；其他 NAS/Docker 暂不支持默认自动安装。以下选项用于高级操作。' \
        '华硕软件中心自动识别 rogsoft/armsoft/mtksoft/ipq32soft/ipq64soft/qcasoft；安装后在软件中心管理。' \
        '--action doctor: aggregate read-only checks; may download tools; no service/config changes or Token required.' \
        '--plan: read-only local preflight; no downloads, token, or service changes.' \
        '--env production|test: client business environment (default production); --switch-environment explicitly authorizes a known-environment change.' \
        'Platform is a constraint, not an override. QNAP/Unraid are unavailable; Windows requires install.ps1.' \
        'Synology: DSM 7 default ensure installs/starts a verified SPK; DS220j / DSM 7.1 tested, ARM64 limited to DS220j. DSM 6 and explicit download/install use manual handoff.' \
        'Docker: explicit selection only; no automatic native/container migration.' \
        'Linux: systemd service when available; otherwise a background process as the current user (x86_64/aarch64).' \
        'Process fallback: ~/.local/share/ddnsto; no autostart, supervision or persistence guarantee. Re-run after reboot/recreation. configure/uninstall are not supported.' \
        'OpenWrt: package install/update and offline procd lifecycle; update preserves UCI identity and enabled state.' \
        'Shared options precede business options: --installer-prefix PATH --installer-work-dir PATH --installer-scope system.' \
        'Explicit install on OpenWrt: token optional; automatic Lite selection below 900 MB.' \
        'Linux x86_64/aarch64: --token required without an interactive terminal.'
}

ddnsto_parse_args() {
    TOKEN=
    TOKEN_FILE=
    FORCE_VERSION=
    VERIFY_STATUS=0
    REQUESTED_PLATFORM=auto
    REQUESTED_METHOD=auto
    PLAN_ONLY=0
    ACTION=ensure
    BUSINESS_ENV=production
    SWITCH_ENVIRONMENT=0
    BUSINESS_ENV_FAILURE=
    OUTPUT_DIR=
    DEVICE_NAME=
    NETWORK=
    while [ "$#" -gt 0 ]; do
        case "$1" in
            --token|--token-file|--force-version|--platform|--method|--action|--output-dir|--device-name|--network|--env)
                [ "$#" -ge 2 ] && [ -n "$2" ] || { ddnsto_error "$1 requires a value"; return 2; }
                case "$1" in
                    --token) TOKEN=$2 ;; --token-file) TOKEN_FILE=$2 ;;
                    --platform) REQUESTED_PLATFORM=$2 ;; --method) REQUESTED_METHOD=$2 ;;
                    --action) ACTION=$2 ;;
                    --env) BUSINESS_ENV=$2 ;;
                    --output-dir) OUTPUT_DIR=$2 ;;
                    --device-name) DEVICE_NAME=$2 ;; --network) NETWORK=$2 ;;
                    *) FORCE_VERSION=$2 ;;
                esac
                shift 2 ;;
            --token=*) TOKEN=${1#--token=}; [ -n "$TOKEN" ] || return 2; shift ;;
            --env=*) BUSINESS_ENV=${1#--env=}; shift ;;
            --switch-environment) SWITCH_ENVIRONMENT=1; shift ;;
            --force-version=*) FORCE_VERSION=${1#--force-version=}; shift ;;
            --verify-status) VERIFY_STATUS=1; shift ;;
            --plan) PLAN_ONLY=1; shift ;;
            *) ddnsto_error 'unknown argument (use --help)'; return 2 ;;
        esac
    done
    case "$BUSINESS_ENV" in production|test) ;; *) ddnsto_error '--env must be production or test'; return 2 ;; esac
    if [ "$SWITCH_ENVIRONMENT" = 1 ]; then
        case "$ACTION" in ensure|install|update) ;; *) ddnsto_error '环境切换仅支持 ensure/install/update；服务维护动作不会隐式切换'; return 2 ;; esac
    fi
    case "$REQUESTED_PLATFORM" in auto|linux|openwrt|macos|windows|synology|asus|qnap|unraid) ;; *) ddnsto_error 'unknown platform'; return 2 ;; esac
    case "$REQUESTED_METHOD" in auto|native|docker) ;; *) ddnsto_error 'unknown installation method'; return 2 ;; esac
    [ "$REQUESTED_METHOD" = docker ] || [ -z "$DEVICE_NAME$NETWORK" ] || { ddnsto_error 'device-name/network require explicit Docker'; return 2; }
    case "$NETWORK" in ''|bridge|host) ;; *) ddnsto_error 'network must be bridge or host'; return 2 ;; esac
    if [ -n "$OUTPUT_DIR" ]; then
        case "$ACTION" in install|download) ;; *) ddnsto_error 'output-dir only applies to Synology downloads'; return 2 ;; esac
    fi
    case "$FORCE_VERSION" in ''|lite|standard) ;; *) ddnsto_error 'version must be lite or standard'; return 2 ;; esac
    case "$ACTION" in
        ensure|install|update) ;;
        download)
            [ -z "$TOKEN$TOKEN_FILE$FORCE_VERSION" ] && [ "$VERIFY_STATUS" = 0 ] || {
                ddnsto_error 'download does not accept credentials or installation options'; return 2;
            } ;;
        doctor|status|start|stop|restart|repair|uninstall)
            [ -z "$TOKEN$TOKEN_FILE$FORCE_VERSION" ] && [ "$PLAN_ONLY$VERIFY_STATUS" = 00 ] || {
                ddnsto_error 'service actions do not accept credentials, plan, or installation options'; return 2;
            } ;;
        configure)
            [ -z "$FORCE_VERSION" ] && [ "$PLAN_ONLY$VERIFY_STATUS" = 00 ] || {
                ddnsto_error 'configure does not accept plan or installation options'; return 2;
            } ;;
        *) ddnsto_error 'unknown action'; return 2 ;;
    esac
    if [ "$ACTION" = update ]; then
        [ -z "$TOKEN$TOKEN_FILE" ] || { ddnsto_error 'update preserves existing Token; do not supply credentials'; return 2; }
        [ "$PLAN_ONLY" = 0 ] || { ddnsto_error '--plan cannot be combined with update'; return 2; }
    fi
    if [ "$PLAN_ONLY" = 1 ]; then
        [ -z "$TOKEN$TOKEN_FILE" ] || { ddnsto_error '--plan does not accept credentials'; return 2; }
        return 0
    fi
    if [ -n "$TOKEN_FILE" ]; then
        [ -z "$TOKEN" ] || { ddnsto_error 'choose token or token-file'; return 2; }
        [ -f "$TOKEN_FILE" ] && [ ! -L "$TOKEN_FILE" ] && [ -r "$TOKEN_FILE" ] || { ddnsto_error 'token file must be readable and regular'; return 2; }
        token_bytes=$(wc -c < "$TOKEN_FILE") || return 2
        [ "$token_bytes" -le 16384 ] || { ddnsto_error 'token file exceeds 16 KiB'; return 2; }
        TOKEN=$(cat "$TOKEN_FILE"; printf '.')
        TOKEN=${TOKEN%.}
        TOKEN=${TOKEN%"
"}
        [ -n "$TOKEN" ] || { ddnsto_error 'empty token file'; return 2; }
    fi
    case "$TOKEN" in *"
"*|*"$(printf '\r')"*) ddnsto_error 'token must be one line'; return 2 ;; esac
}

# The client applies this existing assignment override after encrypted boot
# state. Do not replace identity files or guess a server from the console URL.
ddnsto_business_assignment() {
    case "$1" in
        production) printf '%s\n' '{"serverDomain":"kooldns.cn","legacyControlAddr":"tunnel.kooldns.cn:4445"}' ;;
        test) printf '%s\n' '{"serverDomain":"toany.net","legacyControlAddr":"tunnel.toany.net:4445","controlWssURLs":["wss://web.toany.net:9445/ws/control"],"publicWssURLs":["wss://web.toany.net:9445/__ws/public"]}' ;;
        *) return 2 ;;
    esac
}

ddnsto_business_error() {
    BUSINESS_ENV_FAILURE=$1
    if command -v ddnsto_flow_error >/dev/null 2>&1; then
        ddnsto_flow_error "$1" "$2" '未更改业务配置；请核对已有服务环境后重试'
    else
        ddnsto_error "$1：$2"; return 2
    fi
}

ddnsto_business_match() {
    case "$1" in production|test) ;; *) ddnsto_business_error E_ENV_UNKNOWN '历史配置或服务参数的业务环境无法确认；未更改设备'; return 2 ;; esac
    [ "$1" = "${BUSINESS_ENV:-production}" ] && return 0
    [ "${SWITCH_ENVIRONMENT:-0}" = 1 ] || {
        ddnsto_business_error E_ENV_SWITCH '业务环境不同；确认后使用 --switch-environment；未更改设备'; return 2;
    }
}

ddnsto_business_environment_preflight() {
    case "$detected_platform" in
        openwrt) ddnsto_business_service_file "${DDNSTO_SERVICE_PATH:-/etc/init.d/ddnsto}" || return $? ;;
        synology) ddnsto_business_service_file /var/packages/ddnsto/scripts/start-stop-status || return $? ;;
        asus)
            ddnsto_business_asus_service_file /koolshare/scripts/ddnsto_config.sh || return $?
            ddnsto_business_asus_service_file /koolshare/init.d/S70ddnsto.sh || return $? ;;
    esac
    [ "${BUSINESS_ENV:-production}" = test ] || return 0
    if [ "${REQUESTED_METHOD:-native}" = docker ]; then
        ddnsto_error 'E_ENV_UNSUPPORTED：现有 Docker 入口未验证 assignment 持久化；未修改容器'; return 2
    fi
    case "$detected_platform" in
        linux)
            case "${DDNSTO_VERSION:-}" in ''|4.2.8|4.2.9) ;; *)
                ddnsto_error 'E_ENV_VERSION：测试业务环境仅验证 4.2.8/4.2.9 assignment 协议；未修改设备'; return 2 ;;
            esac
            command -v jq >/dev/null 2>&1 || { ddnsto_error 'E_ENV_DEPENDENCY：测试业务环境需要 jq，请先安装系统 jq；未修改设备'; return 2; }
            return 0 ;;
        openwrt) env_reason='已发布 procd 模板仅传入 Token/index，未提供服务器 assignment 配置入口' ;;
        synology) env_reason='已发布 SPK 启动器未提供服务器 assignment 环境配置入口' ;;
        asus) env_reason='各软件中心渠道启动脚本未提供已验证的统一服务器 assignment 配置入口' ;;
        *) env_reason='平台尚未提供可验证的测试业务环境服务配置' ;;
    esac
    ddnsto_error "E_ENV_UNSUPPORTED：$env_reason；未修改设备，不会回退到正式环境"
    return 2
}

ddnsto_business_asus_service_file() (
    [ -e "$1" ] || [ -L "$1" ] || exit 0
    service_file=$1
    if [ -L "$service_file" ]; then
        service_link=$(readlink "$service_file") || exit 2
        case "$service_file:$service_link" in
            /koolshare/init.d/S70ddnsto.sh:/koolshare/scripts/ddnsto_config.sh)
                [ -f /koolshare/scripts/ddnsto_config.sh ] || { ddnsto_business_match unknown; exit 2; }
                ddnsto_business_asus_service_file /koolshare/scripts/ddnsto_config.sh
                exit $? ;;
            /koolshare/scripts/ddnsto_config.sh:/jffs/.ddnsto-installer/current/ddnsto_config.sh|/koolshare/init.d/S70ddnsto.sh:/jffs/.ddnsto-installer/current/S70ddnsto.sh)
                service_file=$(readlink -f "$service_file") || exit 2
                ddnsto_asus_safe_file "$service_file" || { ddnsto_business_match unknown; exit 2; } ;;
            *) ddnsto_business_match unknown; exit 2 ;;
        esac
    fi
    # Only read vendor scripts; never source or execute them. Firmware's
    # writable software-center directories remain an inherited trust boundary.
    service_fields=$(_ddnsto_asus_metadata "$service_file") || { ddnsto_business_match unknown; exit 2; }
    set -- $service_fields
    [ "$1" = 0 ] && [ "$4" = - ] || { ddnsto_business_match unknown; exit 2; }
    case "$2" in [4567][0145][0145]) ;; *) ddnsto_business_match unknown; exit 2 ;; esac
    ddnsto_business_service_file "$service_file"
)

ddnsto_business_service_file() {
    [ -e "$1" ] || return 0
    [ -f "$1" ] && [ ! -L "$1" ] && [ -r "$1" ] || { ddnsto_business_match unknown; return 2; }
    # Conservative negative check, additional to the platform's ownership and
    # package checks. Never rewrite vendor launchers to force a business server.
    env_scan=0
    grep -E -i -q 'DDNSTO_.*(SERVER|WSS)|[[:space:]]-r([[:space:]]|=)|remote_?addr|server_?addr|serverAssignment' "$1" || env_scan=$?
    [ "$env_scan" = 1 ] || { ddnsto_business_match unknown; return 2; }
}

# Inspect marker existence only. Never source vendor configuration as shell code.
ddnsto_appliance_platform() {
    appliance_root=${1:-}
    if [ -f "$appliance_root/etc/synoinfo.conf" ] || [ -d "$appliance_root/usr/syno" ]; then
        printf '%s\n' synology
    elif [ -f "$appliance_root/etc/config/uLinux.conf" ]; then
        printf '%s\n' qnap
    elif [ -f "$appliance_root/etc/unraid-version" ]; then
        printf '%s\n' unraid
    elif [ -x "$appliance_root/bin/nvram" ] && { [ -d "$appliance_root/koolshare" ] || [ -f "$appliance_root/www/Advanced_System_Content.asp" ]; }; then
        printf '%s\n' asus
    fi
}

ddnsto_detect_platform() {
    detected_platform=$(ddnsto_appliance_platform)
    if [ -z "$detected_platform" ]; then
        # Some released zsetup versions report appliances in os, others may
        # report device. Missing device is tolerated; it is not a new dependency.
        for platform_fact in "$os" "${device:-}"; do
            case "$platform_fact" in
                synology|dsm) detected_platform=synology; break ;;
                qnap|qts) detected_platform=qnap; break ;;
                unraid) detected_platform=unraid; break ;;
            esac
        done
    fi
    if [ -z "$detected_platform" ]; then
        case "$os:$package_manager" in
            openwrt:opkg|openwrt:apk) detected_platform=openwrt ;;
            ubuntu:*|debian:*|centos:*|rhel:*|linux:*) detected_platform=linux ;;
            *) ddnsto_error "unsupported platform: $os/$package_manager"; return 2 ;;
        esac
    fi
    if [ "$REQUESTED_PLATFORM" != auto ] && [ "$REQUESTED_PLATFORM" != "$detected_platform" ]; then
        ddnsto_error "platform mismatch: requested $REQUESTED_PLATFORM, detected $detected_platform; use the matching device command"
        return 2
    fi
}

ddnsto_validate_action_options() {
    case "$ACTION" in
        ensure|install|update|download) return 0 ;;
        *) [ -z "$FORCE_VERSION${OUTPUT_DIR:-}" ] && [ "$VERIFY_STATUS" = 0 ] || {
            ddnsto_error 'selected service action does not accept installation options'; return 2;
        } ;;
    esac
}

ddnsto_validate_platform_options() {
    ddnsto_validate_action_options || return $?
    if [ "$detected_platform" != synology ]; then
        [ -z "${OUTPUT_DIR:-}" ] && [ "$ACTION" != download ] || { ddnsto_error 'download and output-dir require Synology'; return 2; }
    fi
    if [ "$detected_platform" = linux ]; then
        [ "$VERIFY_STATUS" = 0 ] || { ddnsto_error '--verify-status is only supported on OpenWrt'; return 2; }
    fi
}

ddnsto_local_platform() {
    [ "$(uname -s)" = Linux ] || { ddnsto_error 'unsupported platform'; return 2; }
    os=linux package_manager=unknown device=
    if [ -f /etc/openwrt_release ]; then
        os=openwrt
        if command -v opkg >/dev/null 2>&1; then package_manager=opkg
        elif command -v apk >/dev/null 2>&1; then package_manager=apk; fi
    fi
    ddnsto_detect_platform || return $?
}

ddnsto_plan() {
    # No bootstrap in preview mode. Actual installation uses zsetup context;
    # local preflight is deliberately labelled, not an installation guarantee.
    ddnsto_local_platform || return $?
    if [ "$detected_platform" = synology ]; then ddnsto_synology_download; return $?; fi
    if [ "$detected_platform" = asus ]; then
        ddnsto_asus_facts || return $?
        printf '%s\n' 'facts_source=local-preflight' 'platform=asus' "channel=$ASUS_CHANNEL" "arch=$ASUS_ARCH" "client_version=$(ddnsto_asus_version "$ASUS_CHANNEL")" 'native_status=requires-plugin-preflight' 'installation_performed=false'
        return 0
    fi
    [ -z "${OUTPUT_DIR:-}" ] && [ "$ACTION" != download ] || { ddnsto_error 'download and output-dir require Synology'; return 2; }
    case "$(uname -m)" in
        x86_64|amd64) arch=x86_64 ;;
        aarch64|arm64) arch=aarch64 ;;
        armv7l|armv7) arch=armv7 ;;
        mipsel|mipsle) arch=mipsel ;;
        *) ddnsto_error 'unsupported architecture'; return 2 ;;
    esac
    native_status=executor-unavailable client_version=unavailable
    case "$detected_platform:$arch" in
        linux:x86_64|linux:aarch64)
            [ "${DDNSTO_VERSION:-4.2.9}" = 4.2.9 ] || { ddnsto_error 'no pinned artifact for requested version'; return 2; }
            [ "$VERIFY_STATUS" = 0 ] || { ddnsto_error '--verify-status is only supported on OpenWrt'; return 2; }
            native_status=requires-service-preflight
            client_version=${DDNSTO_VERSION:-4.2.9}
            if [ "$FORCE_VERSION" = lite ]; then
                ddnsto_process_product_metadata zig || return $?
                client_version=$PROCESS_VERSION
            fi ;;
        openwrt:*)
            native_status=requires-package-preflight
            client_version=standard-4.2.8-or-lite-4.2.8 ;;
    esac
    printf '%s\n' 'facts_source=local-preflight' "platform=$detected_platform" "arch=$arch" \
        "requested_method=$REQUESTED_METHOD" "native_status=$native_status" "client_version=$client_version" \
        "docker_probe=$(ddnsto_probe_docker)" 'docker_installable=false' 'installation_performed=false'
    [ "$REQUESTED_METHOD" != docker ] && [ "$native_status" != executor-unavailable ] || return 2
}

ddnsto_prompt_token() (
    exec 3<>/dev/tty
    terminal_state=$(stty -g <&3)
    trap 'stty "$terminal_state" <&3; printf "\n" >&3' EXIT
    trap 'exit 129' HUP
    trap 'exit 130' INT
    trap 'exit 143' TERM
    stty echo <&3
    printf 'DDNSTO token: ' >&3
    IFS= read -r entered_token <&3
    printf '%s' "$entered_token"
)

# DDNSTO actions use the shared protected service coordinator, never flat paths.
ddnsto_zsetup_version_compatible() (
    managed_version=${1#zsetup }
    old_ifs=$IFS
    IFS=.
    set -- $managed_version
    IFS=$old_ifs
    [ "$#" = 3 ] || return 1
    for managed_part in "$@"; do
        [ -n "$managed_part" ] || return 1
        case "$managed_part" in *[!0-9]*) return 1 ;; esac
    done
    [ "$1" -gt 0 ] || { [ "$1" = 0 ] && [ "$2" -ge 5 ]; }
)

ddnsto_managed_native() {
    # Standalone actions bootstrap the platform stable before entering this
    # function. Installer mode receives the already verified current zsetup.
    [ -n "${ZSETUP_BIN:-}" ] && [ -x "$ZSETUP_BIN" ] || {
        ddnsto_error 'managed action requires the verified zsetup selected by the shared bootstrap'
        return 2
    }
    managed_version=$("$ZSETUP_BIN" --version 2>/dev/null) || managed_version=
    ddnsto_zsetup_version_compatible "$managed_version" && return 0
    ddnsto_error 'managed action requires zsetup >= 0.5.0'
    return 2
}

ddnsto_linux_environment() {
    # Legacy installations without an environment record use production.
    # A boot identity file alone is not an explicit environment selection.
    BUSINESS_CURRENT_ENV=production
    business_environment_line=
    if [ -f "$SERVICE_CONFIG" ] && grep -E -i -q '"(remoteAddr|serverAddr|serverAssignment|serverDomain|bootConfigPath)"[[:space:]]*:' "$SERVICE_CONFIG"; then
        ddnsto_business_match unknown; return 2
    fi
    if [ ! -f "$SERVICE_UNIT" ]; then
        ddnsto_business_match "$BUSINESS_CURRENT_ENV"; return $?
    fi
    [ ! -L "$SERVICE_UNIT" ] || return 2
    while IFS= read -r business_line || [ -n "$business_line" ]; do
        case "$business_line" in
            Environment=*)
                [ -z "$business_environment_line" ] || { ddnsto_business_match unknown; return 2; }
                business_environment_line=$business_line ;;
        esac
    done < "$SERVICE_UNIT"
    if [ -n "$business_environment_line" ]; then
        BUSINESS_CURRENT_ENV=unknown
        for business_candidate in production test; do
            if [ "$business_environment_line" = "Environment='DDNSTO_TEST_SERVER_ASSIGNMENT_JSON=$(ddnsto_business_assignment "$business_candidate")'" ]; then
                BUSINESS_CURRENT_ENV=$business_candidate
            fi
        done
    fi
    ddnsto_business_match "$BUSINESS_CURRENT_ENV"
}

ddnsto_linux_environment_capability() {
    [ "${BUSINESS_ENV:-production}" = test ] || [ "${SWITCH_ENVIRONMENT:-0}" = 1 ] || return 0
    # Packed reviewed clients do not retain a searchable plaintext marker.
    # Use zsetup's checksum and the compiled product identity without executing
    # the client. Keep the historical marker check for previously supported bytes.
    if command -v ddnsto_linux_assignment_sha >/dev/null 2>&1; then
        business_expected_sha=$(ddnsto_linux_assignment_sha) || business_expected_sha=
        if [ -n "$business_expected_sha" ] && [ -n "${ZSETUP_BIN:-}" ]; then
            business_actual_sha=$("$ZSETUP_BIN" checksum "$1" 2>/dev/null) || business_actual_sha=
            [ "$business_actual_sha" != "$business_expected_sha" ] || return 0
        fi
    fi
    # This is only a fail-closed negative capability check on already verified
    # product bytes, not a substitute for the pinned digest/source review.
    # Do not run a client to test network selection: even a probe could bind it.
    LC_ALL=C grep -a -F -q 'DDNSTO_TEST_SERVER_ASSIGNMENT_JSON' "$1" || {
        ddnsto_business_error E_ENV_CAPABILITY '已校验客户端未包含审核的 assignment 能力；未启动或切换服务'; return 2;
    }
}

ddnsto_linux_register_environment() {
    business_assignment=$(ddnsto_business_assignment "${BUSINESS_ENV:-production}") || return 2
    # The complete previous unit is already in the service transaction backup.
    # Rewrite only our closed-vocabulary assignment, never execute config data.
    while IFS= read -r business_line || [ -n "$business_line" ]; do
        case "$business_line" in
            Environment=*) ;;
            '[Service]') printf '%s\n' "$business_line" "Environment='DDNSTO_TEST_SERVER_ASSIGNMENT_JSON=$business_assignment'" ;;
            *) printf '%s\n' "$business_line" ;;
        esac
    done < "$SERVICE_UNIT" > "$transaction_dir/business-unit" || return 12
    installer_exec_native "$ZSETUP_BIN" capture -o "$SERVICE_UNIT" --max-bytes 16384 --min-free-bytes "$INSTALLER_RESERVE" -- cat "$transaction_dir/business-unit"
}

ddnsto_privilege_args() {
    case "${ACTION:-install}" in ensure|install|update) ;; *) return 2 ;; esac
    DDNSTO_ROOT_ACTION=${ACTION:-install}
    DDNSTO_ROOT_TOKEN=$TOKEN
    DDNSTO_ROOT_ENV=${BUSINESS_ENV:-production}
    DDNSTO_ROOT_SWITCH_ENVIRONMENT=${SWITCH_ENVIRONMENT:-0}
    case "$DDNSTO_ROOT_ENV:$DDNSTO_ROOT_SWITCH_ENVIRONMENT" in production:0|production:1|test:0|test:1) ;; *) return 2 ;; esac
    [ "$DDNSTO_ROOT_ACTION" != update ] || [ -z "$TOKEN" ]
}

# Update only the verified managed ExecStart/condition, preserving unit options
# and every configuration byte. No product -u invocation during an update.
ddnsto_managed_rewrite_unit() {
    [ "$SERVICE_HAD_UNIT" = 1 ] || { ddnsto_error 'update requires an owned service'; return 2; }
    installer_service_quote_unit
}

# The reviewed 4.2.8 and 4.2.9 clients define this local health protocol. Historical
# explicit version overrides retain the upstream systemd health checks.
ddnsto_service_health() {
    if command -v ddnsto_linux_current_variant >/dev/null 2>&1 &&
        [ "$(ddnsto_linux_current_variant)" = zig ]; then
        ddnsto_ensure_linux_running
        return $?
    fi
    if [ "${DDNSTO_ENSURE_ACTIVE:-0}" = 1 ]; then
        ddnsto_ensure_linux_running || return 13
    fi
    case "${version_num:-}" in 4.2.8|4.2.9) ;; *) return 0 ;; esac
    managed_health_attempt=0
    while [ "$managed_health_attempt" -lt 5 ]; do
        if ddnsto_managed_health_probe; then return 0; fi
        managed_health_attempt=$((managed_health_attempt + 1))
        sleep 1
    done
    ddnsto_error 'local client health failed; rolling back (cloud status unverified)'
    return 13
}

ddnsto_managed_health_probe() (
    managed_info=${SERVICE_CONFIG%/*}/.ddnsto_http_addr.json
    [ -f "$managed_info" ] && [ ! -L "$managed_info" ] || exit 13
    [ "$("$ZSETUP_BIN" storage "$managed_info" get system_protected)" = true ] || exit 13
    installer_file_size "$managed_info" || exit 13
    [ "$INSTALLER_FILE_SIZE" -le 1024 ] || exit 13
    info=$(cat "$managed_info") || exit 13
    case "$info" in '{"addr":"127.0.0.1:'*'","pid":'*',"startedAt":"'*'"}') ;; *) exit 13 ;; esac
    port=${info#*127.0.0.1:}; port=${port%%\"*}
    pid=${info#*\"pid\":}; pid=${pid%%,*}
    case "$port:$pid" in *[!0-9:]*|:*|*:) exit 13 ;; esac
    [ "${#port}" -le 5 ] && [ "$port" -gt 0 ] && [ "$port" -le 65535 ] || exit 13
    [ "${#pid}" -le 10 ] && [ "$pid" -gt 0 ] || exit 13
    [ "$(readlink "/proc/$pid/exe")" = "$SERVICE_EXEC" ] || exit 13
    unset http_proxy https_proxy HTTP_PROXY HTTPS_PROXY ALL_PROXY all_proxy
    no_proxy='*'; NO_PROXY='*'; export no_proxy NO_PROXY
    if command -v curl >/dev/null 2>&1; then
        set -- curl -q --noproxy '*' -fsS --connect-timeout 1 --max-time 2 "http://127.0.0.1:$port/healthz"
    elif command -v wget >/dev/null 2>&1; then
        WGETRC=/dev/null; export WGETRC
        set -- wget -q -T 2 -O - "http://127.0.0.1:$port/healthz"
    else exit 13; fi
    installer_exec_native "$ZSETUP_BIN" capture -o "$transaction_dir/client-health" --max-bytes 16 --timeout 3s -- "$@" >/dev/null 2>&1 || exit 13
    [ "$(cat "$transaction_dir/client-health")" = ok ] || exit 13
)

# Read-only ownership proof; no mkdir, lock, package query or configuration read.
# The service adapter rechecks under its destination lock before any mutation.
ddnsto_managed_owned() {
    installer_layout ddnsto system || return $?
    [ "$INSTALLER_SCOPE" = system ] || return 2
    SERVICE_APP=ddnsto
    SERVICE_NAME=com.linkease.ddnstoshell.service
    SERVICE_UNIT=/etc/systemd/system/$SERVICE_NAME
    SERVICE_BACKEND=systemd
    SERVICE_CONFIG=/etc/ddnsto/ddnsto-config.json
    for managed_path in "$INSTALLER_PREFIX" "$INSTALLER_PREFIX/.managed" "$SERVICE_UNIT"; do
        [ "$("$ZSETUP_BIN" storage "$managed_path" get system_protected)" = true ] || return 12
    done
    [ -f "$INSTALLER_PREFIX/.managed" ] && [ ! -L "$INSTALLER_PREFIX/.managed" ] || {
        ddnsto_error 'managed installation required; legacy migration is not automatic'; return 2;
    }
    installer_file_size "$INSTALLER_PREFIX/.managed" || return 2
    [ "$INSTALLER_FILE_SIZE" = 7 ] || return 2
    IFS= read -r managed_owner < "$INSTALLER_PREFIX/.managed" || return 2
    [ "$managed_owner" = ddnsto ] || return 2
    if [ "${1:-}" = locked ]; then
        [ "${SERVICE_DEST_LOCK_HELD:-0}" = 1 ] || return 2
        ddnsto_managed_lock_owner "$INSTALLER_PREFIX/.service-lock" || return 2
    else
        [ ! -e "$INSTALLER_PREFIX/.service-lock" ] && [ ! -L "$INSTALLER_PREFIX/.service-lock" ] || {
            ddnsto_error 'active or interrupted service transaction requires recovery'; return 2;
        }
    fi
    installer_service_read_current || return $?
    [ -n "$SERVICE_OLD" ] || return 2
    [ "$SERVICE_HAD_UNIT" = 1 ] || [ "${ACTION:-}" = repair ] || return 2
    ddnsto_managed_receipt "$SERVICE_OLD" || return $?
    SERVICE_EXEC="$INSTALLER_PREFIX/$SERVICE_OLD/bin/ddnsto"
    version_num=${SERVICE_OLD#versions/}
    ddnsto_linux_environment || return $?
    ddnsto_linux_environment_capability "$SERVICE_EXEC" || return $?
}

# Called by the shared service coordinator for install/update as well as local
# writes. Same non-stealable machine lease as native packages and Docker.
ddnsto_service_lock() {
    DDNSTO_ZIG_NEW_RUNTIME=0
    DDNSTO_GLOBAL_HELD=0; DDNSTO_UNINSTALL_BACKUP=; DDNSTO_UNINSTALL_MOVED=0
    INSTALLER_CLEANUP_HOOK=ddnsto_managed_cleanup
    DDNSTO_GLOBAL_LOCK=/etc/zsetup/install-locks/ddnsto
    [ "$("$ZSETUP_BIN" storage "$DDNSTO_GLOBAL_LOCK" get system_protected)" = true ] || return 12
    umask 022
    mkdir -p /etc/zsetup/install-locks || return 12
    [ "$("$ZSETUP_BIN" storage /etc/zsetup/install-locks get system_protected)" = true ] || return 12
    umask 077
    mkdir "$DDNSTO_GLOBAL_LOCK" 2>/dev/null || {
        ddnsto_error 'active or interrupted machine-wide DDNSTO transaction requires recovery'; return 2;
    }
    DDNSTO_GLOBAL_HELD=1
    printf '%s\n' "$$" > "$DDNSTO_GLOBAL_LOCK/owner" || return 12
    # Recheck method conflict under the same lock used by Docker writers.
    [ ! -e /etc/ddnsto-docker ] && [ ! -L /etc/ddnsto-docker ] || {
        ddnsto_error 'Docker state conflicts with native installation'; return 2;
    }
    # Install/update already performed a preliminary read. Authenticate an
    # existing installation again under the global lease, before snapshots.
    if [ -n "${SERVICE_OLD:-}" ]; then
        ddnsto_managed_owned || return $?
        ddnsto_managed_effective || {
            ddnsto_error 'effective systemd service is not exclusively owned'; return 2;
        }
    fi
    if command -v ddnsto_ensure_linux_locked >/dev/null 2>&1; then
        ddnsto_ensure_linux_locked || return $?
    fi
}

ddnsto_managed_lock_owner() {
    [ -d "$1" ] && [ ! -L "$1" ] || return 2
    [ "$("$ZSETUP_BIN" storage "$1/owner" get system_protected)" = true ] || return 12
    installer_file_size "$1/owner" || return 2
    [ "$INSTALLER_FILE_SIZE" -le 16 ] || return 2
    [ "$(cat "$1/owner")" = "$$" ]
}

# Receipt trust is the same protected-file trust as install-service cached
# versions, with a closed inventory for DDNSTO's single binary and wrapper.
ddnsto_managed_receipt() (
    case "$1" in versions/*) ;; *) exit 2 ;; esac
    v=${1#versions/}; installer_service_version "$v" || exit 2
    dir="$INSTALLER_PREFIX/$1"
    for f in "$dir" "$dir/bin" "$dir/.files" "$dir/.arch" "$dir/.artifact-sha256" "$dir/bin/ddnsto" "$dir/bin/.service-run"; do
        [ "$("$ZSETUP_BIN" storage "$f" get system_protected)" = true ] || exit 12
        [ ! -L "$f" ] || exit 2
    done
    [ -d "$dir" ] && [ -d "$dir/bin" ] || exit 2
    for f in "$dir"/* "$dir"/.[!.]* "$dir"/..?*; do
        [ -e "$f" ] || [ -L "$f" ] || continue
        case "${f##*/}" in bin|.files|.arch|.artifact-sha256) ;; *) exit 2 ;; esac
    done
    for f in "$dir/bin"/* "$dir/bin"/.[!.]* "$dir/bin"/..?*; do
        [ -e "$f" ] || [ -L "$f" ] || continue
        case "${f##*/}" in ddnsto|.service-run) ;; *) exit 2 ;; esac
    done
    for f in .files .arch .artifact-sha256; do
        installer_file_size "$dir/$f" || exit 2
        [ "$INSTALLER_FILE_SIZE" -le 160 ] || exit 2
    done
    [ "$(cat "$dir/.files")" = "$(printf '.service-run\nddnsto')" ] || exit 2
    case "$(cat "$dir/.arch")" in x86_64|aarch64|armv7) ;; *) exit 2 ;; esac
    sha=$(cat "$dir/.artifact-sha256")
    [ "${#sha}" = 64 ] || exit 2
    case "$sha" in *[!a-f0-9]*) exit 2 ;; esac
    for f in ddnsto .service-run; do
        installer_file_size "$dir/bin/$f" || exit 2
        [ "$INSTALLER_FILE_SIZE" -gt 0 ] && [ "$INSTALLER_FILE_SIZE" -le 67108864 ] && [ -x "$dir/bin/$f" ] || exit 2
    done
    installer_file_size "$dir/bin/.service-run" || exit 2
    [ "$INSTALLER_FILE_SIZE" -le 4096 ] || exit 2
    installer_service_replace "$dir/bin/ddnsto" "'" "'\\''"
    if [ "$(cat "$dir/bin/.service-run")" = "$(printf '#!/bin/sh\nexec '\''%s'\'' run\n' "$service_replaced")" ]; then exit 0; fi
    if command -v ddnsto_layout_wrapper >/dev/null 2>&1 &&
        [ "$(cat "$dir/bin/.service-run")" = "$(ddnsto_layout_wrapper)" ]; then exit 0; fi
    # The alternate wrapper is accepted only with the reviewed Zig product
    # receipt. A wrapper-shaped arbitrary installation is not a migration.
    arch=$(cat "$dir/.arch")
    ddnsto_process_product_metadata zig || exit 2
    [ "$v" = "$PROCESS_VERSION" ] && [ "$sha" = "$PROCESS_DIGEST" ] || exit 2
    [ "$(cat "$dir/bin/.service-run")" = "$(ddnsto_zig_service_wrapper "$dir/bin/ddnsto" "${SERVICE_CONFIG%/*}/.ddnsto-zig.yaml")" ] || exit 2
)

ddnsto_managed_property() {
    installer_exec_native "$ZSETUP_BIN" run -- systemctl show "--property=$1" --value "$SERVICE_NAME"
}

# Prove loaded state as well as the file: matching one ExecStart line alone
# cannot authorize hooks, drop-ins, a stale loaded unit, or a foreign fragment.
ddnsto_managed_effective() {
    managed_fragment=$(ddnsto_managed_property FragmentPath) || return 2
    managed_load=$(ddnsto_managed_property LoadState) || return 2
    managed_reload=$(ddnsto_managed_property NeedDaemonReload) || return 2
    [ "$managed_reload" = no ] || return 2
    for managed_property in DropInPaths ExecCondition ExecStartPre ExecStartPost ExecStop ExecStopPost ExecReload RootDirectory RootImage User Group WorkingDirectory BindPaths BindReadOnlyPaths; do
        managed_value=$(ddnsto_managed_property "$managed_property") || return 2
        [ -z "$managed_value" ] || return 2
    done
    managed_value=$(ddnsto_managed_property Environment) || return 2
    if [ -n "$managed_value" ]; then
        managed_assignment="DDNSTO_TEST_SERVER_ASSIGNMENT_JSON=$(ddnsto_business_assignment "$BUSINESS_CURRENT_ENV")" || return 2
        # systemd renders embedded double quotes escaped on some releases.
        installer_service_replace "$managed_assignment" '"' '\"'
        case "$managed_value" in "$managed_assignment"|"$service_replaced"|"\"$service_replaced\"") ;; *) return 2 ;; esac
    else
        [ -z "${business_environment_line:-}" ] || return 2
    fi
    managed_env=$(ddnsto_managed_property EnvironmentFiles) || return 2
    if [ -n "$managed_env" ]; then
        managed_optional=/etc/sysconfig/com.linkease.ddnstoshell
        [ "$managed_env" = "$managed_optional (ignore_errors=yes)" ] || return 2
        [ "$("$ZSETUP_BIN" storage "$managed_optional" get system_protected)" = true ] || return 12
        [ ! -e "$managed_optional" ] && [ ! -L "$managed_optional" ] || return 2
    fi
    managed_exec=$(ddnsto_managed_property ExecStart) || return 2
    if [ "$SERVICE_HAD_UNIT" = 0 ]; then
        [ "$ACTION" = repair ] && [ "$managed_load" = not-found ] && [ -z "$managed_fragment" ] && [ -z "$managed_exec" ] || return 2
        [ ! -e "$SERVICE_UNIT" ] && [ ! -L "$SERVICE_UNIT" ] || return 2
    else
        [ "$managed_load" = loaded ] && [ "$managed_fragment" = "$SERVICE_UNIT" ] || return 2
        case "$managed_exec" in
            "{ path=/bin/sh ; argv[]=/bin/sh ${SERVICE_EXEC%/*}/.service-run ; ignore_errors=no ; "*' }') ;;
            *) return 2 ;;
        esac
        [ -z "${managed_exec#*\}}" ] || return 2
    fi
    managed_state=$(ddnsto_managed_property ActiveState) || return 2
    case "$managed_state" in active) [ "$SERVICE_HAD_UNIT" = 1 ] || return 2 ;; inactive|failed) ;; *) return 2 ;; esac
    managed_enabled=$(ddnsto_managed_property UnitFileState) || return 2
    case "$managed_enabled" in enabled|disabled) ;; '') [ "$SERVICE_HAD_UNIT" = 0 ] || return 2 ;; *) return 2 ;; esac
}

ddnsto_managed_cleanup() {
    # A failed stop is not permission to rewrite a running service's files.
    if [ "$SERVICE_CHANGED" = 1 ]; then
        installer_service_manager stop || return 1
        managed_stopped=$(ddnsto_managed_property ActiveState) || return 1
        case "$managed_stopped" in inactive|failed) ;; *) return 1 ;; esac
    fi
    if [ "${DDNSTO_UNINSTALL_MOVED:-0}" = 1 ]; then
        for managed_entry in versions current previous .managed; do
            if [ -e "$DDNSTO_UNINSTALL_BACKUP/$managed_entry" ] || [ -L "$DDNSTO_UNINSTALL_BACKUP/$managed_entry" ]; then
                [ ! -e "$INSTALLER_PREFIX/$managed_entry" ] && [ ! -L "$INSTALLER_PREFIX/$managed_entry" ] || return 1
                mv "$DDNSTO_UNINSTALL_BACKUP/$managed_entry" "$INSTALLER_PREFIX/$managed_entry" || return 1
            fi
        done
        DDNSTO_UNINSTALL_MOVED=0
    fi
    if command -v ddnsto_layout_restore >/dev/null 2>&1; then ddnsto_layout_restore || return 1; fi
    installer_service_cleanup || return 1
    if [ "${DDNSTO_ZIG_NEW_RUNTIME:-0}" = 1 ] && [ "${SERVICE_GOOD:-0}" != 1 ]; then
        managed_runtime="${SERVICE_CONFIG%/*}/.ddnsto-zig.yaml"
        [ ! -L "$managed_runtime" ] || return 1
        [ "$("$ZSETUP_BIN" storage "$managed_runtime" get system_protected)" = true ] || return 1
        rm -f "$managed_runtime" || return 1
        # Registration was fresh, and rollback above has removed its unit,
        # configuration and version. Do not leave an empty ownership marker
        # that makes the same command look like a damaged existing install.
        [ -z "$SERVICE_OLD" ] && [ "$SERVICE_HAD_CONFIG" = 0 ] && [ "$SERVICE_HAD_UNIT" = 0 ] || return 1
        [ ! -e "$SERVICE_CONFIG" ] && [ ! -e "$SERVICE_UNIT" ] || return 1
        [ ! -e "$INSTALLER_PREFIX/current" ] && [ ! -L "$INSTALLER_PREFIX/current" ] || return 1
        [ "$("$ZSETUP_BIN" storage "$INSTALLER_PREFIX/.managed" get system_protected)" = true ] || return 1
        [ ! -L "$INSTALLER_PREFIX/.managed" ] && [ "$(cat "$INSTALLER_PREFIX/.managed")" = ddnsto ] || return 1
        installer_transaction_release_files || return 1
        rmdir "$INSTALLER_PREFIX/versions" || return 1
        rm -f "$INSTALLER_PREFIX/.managed" || return 1
        if [ "$INSTALLER_WORK_ROOT" = "$INSTALLER_PREFIX/.staging" ]; then
            rmdir "$INSTALLER_WORK_ROOT" || return 1
        fi
        rmdir "$INSTALLER_PREFIX" || return 1
        DDNSTO_ZIG_NEW_RUNTIME=0
    fi
    if [ "${DDNSTO_GLOBAL_HELD:-0}" = 1 ]; then
        ddnsto_managed_lock_owner "$DDNSTO_GLOBAL_LOCK" || return 1
        rm -f "$DDNSTO_GLOBAL_LOCK/owner" || return 1
        rmdir "$DDNSTO_GLOBAL_LOCK" || return 1
        DDNSTO_GLOBAL_HELD=0
    fi
}

ddnsto_managed_uninstall_inventory() {
    for managed_entry in "$INSTALLER_PREFIX"/* "$INSTALLER_PREFIX"/.[!.]* "$INSTALLER_PREFIX"/..?*; do
        [ -e "$managed_entry" ] || [ -L "$managed_entry" ] || continue
        case "${managed_entry##*/}" in versions|current|previous|.managed|.staging|.service-lock) ;; *) return 2 ;; esac
    done
    [ -d "$INSTALLER_PREFIX/versions" ] && [ ! -L "$INSTALLER_PREFIX/versions" ] || return 2
    for managed_entry in "$INSTALLER_PREFIX/versions"/* "$INSTALLER_PREFIX/versions"/.[!.]* "$INSTALLER_PREFIX/versions"/..?*; do
        [ -e "$managed_entry" ] || [ -L "$managed_entry" ] || continue
        ddnsto_managed_receipt "versions/${managed_entry##*/}" || return 2
    done
    if [ -e "$INSTALLER_PREFIX/previous" ] || [ -L "$INSTALLER_PREFIX/previous" ]; then
        [ -L "$INSTALLER_PREFIX/previous" ] || return 2
        ddnsto_managed_receipt "$(readlink "$INSTALLER_PREFIX/previous")" || return 2
    fi
}

ddnsto_managed_write() (
    # This subshell owns traps and flags. Caller/environment flags never grant
    # permission to bypass another coordinator's locks.
    SERVICE_CHANGED=0; SERVICE_NEW_VERSION=0; SERVICE_CANDIDATE=; SERVICE_GOOD=0
    SERVICE_DEST_LOCK_HELD=0; SERVICE_CONFIG_TOUCHED=0; SERVICE_HAD_CONFIG=0
    SERVICE_WAS_ACTIVE=0; SERVICE_WAS_ENABLED=0; DDNSTO_GLOBAL_HELD=0
    LAYOUT_READY=0; LAYOUT_CHANGED=0
    INSTALLER_CLEANUP_HOOK=
    [ "$("$ZSETUP_BIN" storage / get effective_uid)" = 0 ] || {
        ddnsto_error 'local writes require a root shell: run sudo -i, then rerun the installer in that shell'; exit 2;
    }
    ddnsto_managed_owned || exit $?
    INSTALLER_WORK_ROOT="$INSTALLER_PREFIX/.staging"
    INSTALLER_RESERVE=8388608
    if command -v ddnsto_linux_current_variant >/dev/null 2>&1 &&
        [ "$(ddnsto_linux_current_variant)" = zig ]; then INSTALLER_RESERVE=1048576; fi
    [ "$("$ZSETUP_BIN" storage "$INSTALLER_WORK_ROOT" get system_protected)" = true ] || exit 12
    installer_transaction_begin || exit $?
    INSTALLER_CLEANUP_HOOK=ddnsto_managed_cleanup
    ddnsto_service_lock || exit $?
    mkdir "$INSTALLER_PREFIX/.service-lock" 2>/dev/null || exit 2
    SERVICE_DEST_LOCK_HELD=1
    printf '%s\n' "$$" > "$INSTALLER_PREFIX/.service-lock/owner" || exit 12
    ddnsto_managed_owned locked || exit $?
    ddnsto_managed_effective || { ddnsto_error 'effective systemd service is not exclusively owned'; exit 2; }
    [ "$managed_state" != active ] || SERVICE_WAS_ACTIVE=1
    [ "$managed_enabled" != enabled ] || SERVICE_WAS_ENABLED=1
    [ "$SERVICE_HAD_UNIT" != 1 ] || cp -p "$SERVICE_UNIT" "$transaction_dir/old-unit" || exit 12
    [ "$("$ZSETUP_BIN" storage "$SERVICE_CONFIG" get system_protected)" = true ] || exit 12
    installer_file_size "$SERVICE_CONFIG" || exit 2
    [ "$INSTALLER_FILE_SIZE" -le 16384 ] || exit 11
    cp -p "$SERVICE_CONFIG" "$transaction_dir/old-config" || exit 12
    SERVICE_HAD_CONFIG=1
    LAYOUT_READY=0; LAYOUT_CHANGED=0
    if command -v ddnsto_layout_enabled >/dev/null 2>&1 && ddnsto_layout_enabled; then
        ddnsto_layout_prepare || exit $?
    fi
    if [ "$ACTION" = configure ]; then
        [ -n "${TOKEN:-}" ] && command -v jq >/dev/null 2>&1 || { ddnsto_error 'configure requires a nonempty Token and jq'; exit 2; }
        installer_exec_native "$ZSETUP_BIN" capture -o "$transaction_dir/new-config" --max-bytes 16384 --min-free-bytes "$INSTALLER_RESERVE" -- jq -e -s --arg token "$TOKEN" 'if length == 1 and (.[0] | type == "object" and (.token | type == "string")) then .[0] | .token = $token else error("unsupported configuration") end' "$SERVICE_CONFIG" >/dev/null 2>&1 || { ddnsto_error 'configuration must contain one JSON object with a token string'; exit 2; }
        chmod 0600 "$transaction_dir/new-config" || exit 12
    fi
    if [ "$ACTION" = uninstall ]; then
        ddnsto_managed_uninstall_inventory || { ddnsto_error 'unknown uninstall inventory; no changes made'; exit 2; }
        DDNSTO_UNINSTALL_BACKUP=$(mktemp -d "$INSTALLER_PREFIX/.uninstalled.XXXXXX") || exit 12
        cp -p "$transaction_dir/old-unit" "$DDNSTO_UNINSTALL_BACKUP/unit" || exit 12
        cp -p "$transaction_dir/old-config" "$DDNSTO_UNINSTALL_BACKUP/config" || exit 12
        printf 'active=%s\nenabled=%s\n' "$SERVICE_WAS_ACTIVE" "$SERVICE_WAS_ENABLED" > "$DDNSTO_UNINSTALL_BACKUP/state" || exit 12
    fi
    ddnsto_managed_effective || exit 2
    SERVICE_CHANGED=1
    # All actions may cause the client to persist config while stopping. Restore
    # its original bytes on failure, even when this operation is not configure.
    SERVICE_CONFIG_TOUCHED=1
    if [ "$SERVICE_HAD_UNIT" = 1 ] && [ "$ACTION" != start ]; then
        installer_service_manager stop || exit $?
        managed_stopped=$(ddnsto_managed_property ActiveState) || exit 2
        case "$managed_stopped" in inactive|failed) ;; *) exit 13 ;; esac
    fi
    case "$ACTION" in
        stop) installer_service_manager disable || exit $? ;;
        uninstall)
            if [ "${LAYOUT_READY:-0}" = 1 ]; then ddnsto_layout_uninstall || exit $?; fi
            installer_service_manager disable || exit $?
            rm -f "$SERVICE_UNIT" || exit 12
            installer_service_manager reload || exit $?
            [ "$(ddnsto_managed_property LoadState)" = not-found ] || exit 13
            [ -z "$(ddnsto_managed_property FragmentPath)" ] || exit 13
            DDNSTO_UNINSTALL_MOVED=1
            for managed_entry in versions current previous .managed; do
                [ -e "$INSTALLER_PREFIX/$managed_entry" ] || [ -L "$INSTALLER_PREFIX/$managed_entry" ] || continue
                mv "$INSTALLER_PREFIX/$managed_entry" "$DDNSTO_UNINSTALL_BACKUP/$managed_entry" || exit 12
            done
            cp -p "$transaction_dir/old-config" "$SERVICE_CONFIG" || exit 12
            ;;
        *)
            if [ "$ACTION" = configure ]; then
                installer_exec_native "$ZSETUP_BIN" capture -o "$SERVICE_CONFIG" --max-bytes 16384 --min-free-bytes "$INSTALLER_RESERVE" -- cat "$transaction_dir/new-config" || exit $?
                chmod 0600 "$SERVICE_CONFIG" || exit 12
            fi
            if [ "${LAYOUT_READY:-0}" = 1 ]; then ddnsto_layout_activate || exit $?; fi
            if [ "$SERVICE_HAD_UNIT" = 0 ]; then
                installer_service_escape_exec "${SERVICE_EXEC%/*}/.service-run"
                printf '[Unit]\nDescription=DdnstoShell Service\nAfter=network.target\n[Service]\nType=simple\nExecStart=/bin/sh "%s"\nRestart=always\nRestartSec=5\nLimitNOFILE=1048576\n[Install]\nWantedBy=multi-user.target\n' "$service_escaped" > "$transaction_dir/new-unit" || exit 12
                installer_exec_native "$ZSETUP_BIN" capture -o "$SERVICE_UNIT" --max-bytes 16384 --min-free-bytes "$INSTALLER_RESERVE" -- cat "$transaction_dir/new-unit" || exit $?
                chmod 0644 "$SERVICE_UNIT" || exit 12
                installer_service_manager reload || exit $?
            fi
            installer_service_manager enable || exit $?
            installer_service_manager start || exit $?
            installer_service_manager is-active || exit $?
            ddnsto_service_health || exit $?
            ;;
    esac
    SERVICE_CHANGED=0; SERVICE_GOOD=1; DDNSTO_UNINSTALL_MOVED=0
    if [ "$ACTION" = uninstall ] && [ "${LAYOUT_READY:-0}" = 1 ]; then
        # After commit only: the private transaction owns disposal, so neither
        # obsolete executables nor an extra uninstall tree survive reinstall.
        mv "$DDNSTO_UNINSTALL_BACKUP" "$transaction_dir/retired-installation" || exit 12
        DDNSTO_UNINSTALL_BACKUP=none
    fi
    installer_transaction_finish || exit $?
    printf 'operation=%s cloud_status=unverified\n' "$ACTION"
    [ "$ACTION" != uninstall ] || printf 'config=retained backup=%s user_aliases=retained\n' "$DDNSTO_UNINSTALL_BACKUP"
)

ddnsto_managed_action() {
    [ "$detected_platform" = linux ] || { ddnsto_error 'protected OpenWrt local lifecycle is not yet ported'; return 2; }
    case "$ACTION" in
        status) ;;
        start|stop|restart|repair|configure|uninstall) ddnsto_managed_write; return $? ;;
        *) return 2 ;;
    esac
    installer_layout ddnsto system || return $?
    [ "$INSTALLER_SCOPE" = system ] || return 2
    if [ ! -e "$INSTALLER_PREFIX" ] && [ ! -L "$INSTALLER_PREFIX" ]; then
        printf '%s\n' 'local_service=not-installed cloud_status=unverified'
        return 0
    fi
    ddnsto_managed_owned || return $?
    ddnsto_managed_effective || return $?
    case "$managed_state" in active) managed_state=running ;; inactive) managed_state=stopped ;; failed|activating|deactivating|reloading) ;; *) return 2 ;; esac
    printf 'local_service=%s cloud_status=unverified\n' "$managed_state"
}

# Generated from templates/business.sh.in and platform-releases.json; edit those sources, then run scripts/build-entrypoints.py.
# Included at build time; only ddnsto-install.sh is a public installer.
ddnsto_error() { printf 'DDNSTO: %s\n' "$*" >&2; }

# CLI/platform helpers are composed from managed-cli.sh in both entry programs.

ddnsto_download() { installer_download "$@"; }

# Markers are written only after zsetup has verified and committed an artifact.
ddnsto_verified_download() {
    verified_relative=$1
    verified_output=$2
    verified_sha=$3
    verified_marker="$verified_output.verified"
    installer_package_immutable "$verified_marker" "$verified_sha" || return $?
    ddnsto_download "$verified_relative" "$verified_output" "$verified_sha" || return $?
    verified_size=$(wc -c < "$verified_output" | tr -d '[:space:]')
    printf '%s:%s\n' "$verified_sha" "$verified_size" > "$transaction_dir/verified"
    mv -f "$transaction_dir/verified" "$verified_marker"
}

ddnsto_checksum() {
    "$ZSETUP_BIN" metadata sha256 "$1" "$2" || {
        ddnsto_error "invalid, missing or duplicate SHA256 for $2"; return 11;
    }
}

ddnsto_package_restore() {
    if [ "${deprecated_config:-0}" = 1 ] && [ -f "$transaction_dir/deprecated-config" ]; then
        [ "$("$ZSETUP_BIN" storage "$config_path" get system_protected)" = true ] || return 1
        installer_exec_native "$ZSETUP_BIN" run -- cp -p "$transaction_dir/deprecated-config" "$config_path" || return 1
    fi
}

ddnsto_register() {
    if [ "${DDNSTO_LEGACY_MIGRATION:-0}" = 1 ]; then ddnsto_legacy_register; return $?; fi
    if [ "${LINUX_VARIANT:-standard}" = zig ]; then ddnsto_zig_register; return $?; fi
    if [ "${ACTION:-install}" = update ]; then
        SERVICE_CONFIG_TOUCHED=0
        ddnsto_managed_rewrite_unit || return $?
        ddnsto_linux_register_environment || return $?
        if [ "${LAYOUT_READY:-0}" = 1 ]; then ddnsto_layout_activate || return $?; fi
        return 0
    fi
    # Rebinding requires explicit configure, never a repeated install.
    if [ "$SERVICE_HAD_UNIT" = 1 ]; then
        ddnsto_error 'already installed; use update to preserve identity or configure to change Token'
        return 2
    fi
    business_assignment=$(ddnsto_business_assignment "${BUSINESS_ENV:-production}") || return 2
    if [ "${BUSINESS_ENV:-production}" = production ]; then
        # Preserve legacy registration without adding jq to production installs.
        # Pin the launch assignment rather than inheriting the caller's test value.
        installer_exec_native "$ZSETUP_BIN" run -- env "DDNSTO_TEST_SERVER_ASSIGNMENT_JSON=$business_assignment" "$SERVICE_EXEC" -u "$TOKEN" -daemon || return $?
        ddnsto_linux_register_environment
        return $?
    fi
    # Test registration must not start before its systemd environment is written.
    command -v jq >/dev/null 2>&1 || { ddnsto_error '测试环境首次安装需要 jq；未启动服务'; return 2; }
    installer_exec_native "$ZSETUP_BIN" run -- env "DDNSTO_TEST_SERVER_ASSIGNMENT_JSON=$business_assignment" "$SERVICE_EXEC" install -u "$TOKEN" || return $?
    mkdir -p "${SERVICE_CONFIG%/*}" || return 12
    installer_exec_native "$ZSETUP_BIN" capture -o "$SERVICE_CONFIG" --max-bytes 16384 --min-free-bytes "$INSTALLER_RESERVE" -- jq -n --arg token "$TOKEN" '{token:$token, routeridx:0, supplierCode:""}' || return $?
    chmod 0600 "$SERVICE_CONFIG" || return 12
    ddnsto_linux_register_environment
}

ddnsto_openwrt() {
    # Selection and the matching budget were fixed before acquiring the package
    # transaction. Do not reselect by memory and undo the low-space fallback.
    [ -n "${OW_REQUIRED_BYTES:-}" ] || return 11
    status "[2/4] Checking DDNSTO $SELECTED_VERSION version ($package_manager/$arch)..."
    version_num=$(ddnsto_pinned_version "$SELECTED_VERSION") || return $?
    version_folder=$SELECTED_VERSION
    [ "$SELECTED_VERSION" != zig ] || version_folder=lite
    [ "$pkg_ext" != apk ] || version_folder="$version_folder-apk"
    relative_folder="openwrt/$version_folder/$version_num"
    status "      DDNSTO $version_num ($SELECTED_VERSION; memory and storage checked)"
    status '[3/4] Downloading and verifying DDNSTO packages...'
    ow_cache_variant=$version_folder
    [ "${LUCI_LEGACY:-0}" != 1 ] || ow_cache_variant="$version_folder-legacy-luci"
    installer_package_cache "$version_num-$ow_cache_variant" "$arch" || return $?
    package_cache=$PACKAGE_CACHE
    main_package="ddnsto_$package_arch.$pkg_ext"
    ui_package="luci-app-ddnsto.$pkg_ext"
    language_package="luci-i18n-ddnsto-zh-cn.$pkg_ext"
    for package in "$main_package" "$ui_package" "$language_package"; do
        if [ "${OW_LOWSPACE:-0}" = 1 ] && [ "$package" != "$main_package" ]; then continue; fi
        [ "${LUCI_LEGACY:-0}:$package" != "1:$language_package" ] || continue
        case "$package" in ddnsto_*) product_path="$relative_folder/$package" ;; *) product_path="openwrt/$package" ;; esac
        if [ "${LUCI_LEGACY:-0}:$package" = "1:$ui_package" ]; then product_path=openwrt/backup/luci-app-ddnsto.ipk; fi
        digest=$(ddnsto_pinned_sha "$product_path") || return $?
        ddnsto_verified_download "$product_path" "$package_cache/$package" "$digest" || return $?
    done
    status '[4/4] Installing DDNSTO packages...'
    if [ "${OW_REINSTALL:-0}" = 1 ]; then
        ddnsto_reinstall_prepare || return $?
        ddnsto_reinstall_apply
    else
        ddnsto_openwrt_apply
    fi
}

# Package hooks run while the retained-config wrapper has disabled the service.
# Do not remove existing packages first: opkg upgrade preserves dependency state.
ddnsto_openwrt_apply_packages() {
    if [ "$package_manager" = opkg ]; then
        for package in "$main_package" "$ui_package" "$language_package"; do
        if [ "${OW_LOWSPACE:-0}" = 1 ] && [ "$package" != "$main_package" ]; then continue; fi
            [ "${LUCI_LEGACY:-0}:$package" != "1:$language_package" ] || continue
            if [ "$package" != "$main_package" ] && ! ddnsto_luci_dependencies_ready; then
                status 'DDNSTO：LuCI 系统依赖待人工处理，先完成客户端安装和启动。'; continue
            fi
            installer_package_command install install --force-reinstall "$package_cache/$package" || return $?
        done
    else
        for package in "$main_package" "$ui_package" "$language_package"; do
        if [ "${OW_LOWSPACE:-0}" = 1 ] && [ "$package" != "$main_package" ]; then continue; fi
            if [ "$package" != "$main_package" ] && ! ddnsto_luci_dependencies_ready; then
                status 'DDNSTO：LuCI 系统依赖待人工处理，先完成客户端安装和启动。'; continue
            fi
            installer_package_command add add --allow-untrusted "$package_cache/$package" || return $?
        done
    fi

    installer_exec_native "$ZSETUP_BIN" run -- "${DDNSTO_OPENWRT_BIN_PATH:-/usr/sbin/ddnstod}" -v || return $?
}

ddnsto_linux_metadata() {
    if [ "${BUSINESS_ENV:-production}" = test ] && [ "${ACTION:-install}" != update ]; then
        command -v jq >/dev/null 2>&1 || { ddnsto_error '测试环境首次安装需要 jq，请先通过系统包管理器安装；未修改服务'; return 2; }
    fi
    case "$arch" in x86_64|aarch64) ;; *) ddnsto_error "unsupported Linux architecture: $arch"; return 2 ;; esac
    [ "$VERIFY_STATUS" = 0 ] || { ddnsto_error '--verify-status is for OpenWrt'; return 2; }
    if [ -z "$TOKEN" ] && [ "${ACTION:-install}" != update ]; then
        if [ -t 0 ]; then
            printf 'DDNSTO token: ' >&2
            IFS= read -r TOKEN
        else
            ddnsto_error 'Linux needs --token TOKEN for noninteractive installation'; return 2
        fi
    fi
    [ -n "$TOKEN" ] || [ "${ACTION:-install}" = update ] || { ddnsto_error 'empty token'; return 2; }
    if [ "${LINUX_VARIANT:-standard}" = zig ]; then
        ddnsto_process_product_metadata zig || return $?
        version_num=$PROCESS_VERSION; digest=$PROCESS_DIGEST
        archive_name=${PROCESS_PRODUCT_PATH##*/}
        return 0
    fi
    version_num=${DDNSTO_VERSION:-4.2.9}
    case "$version_num" in ''|*[!0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz._+-]*) ddnsto_error 'invalid DDNSTO_VERSION'; return 2 ;; esac
    status "[2/4] Checking DDNSTO standard $version_num ($arch)..."
    archive_name="ddnsto-standard-$version_num.tar.gz"
    if [ "$version_num" = 4.2.9 ]; then
        digest=$(ddnsto_pinned_sha "linux-binary/$archive_name") || return $?
        return 0
    fi
    # Explicit historical DDNSTO_VERSION keeps the upstream metadata contract.
    ddnsto_download linux-binary/SHA256SUMS "$transaction_dir/sums" '' 1 || return $?
    digest=$(ddnsto_checksum "$transaction_dir/sums" "$archive_name") || return $?
}

ddnsto_linux() {
    ddnsto_linux_metadata || return $?
    installer_service_cached "$version_num" "$digest" || return $?
    if [ "${LINUX_VARIANT:-standard}" = zig ]; then ddnsto_zig_install; return $?; fi
    if [ "$SERVICE_CACHED" = 0 ]; then
        archive_path="$transaction_dir/product.tar.gz"
        status '[3/4] Downloading DDNSTO with bounded staging...'
        ddnsto_download "linux-binary/$archive_name" "$archive_path" "$digest" || return $?
        mkdir -p "$transaction_dir/products"
        installer_extract_member "$transaction_dir/products/ddnsto" tar -xOzf "$archive_path" "ddnsto-standard-$version_num/ddnsto.$arch" || return $?
        chmod 0755 "$transaction_dir/products/ddnsto"
        ddnsto_linux_environment_capability "$transaction_dir/products/ddnsto" || return $?
        installer_exec_native "$ZSETUP_BIN" run -- "$transaction_dir/products/ddnsto" -v || return $?
        installer_service_stage || return $?
        installer_service_copy ddnsto || return $?
        installer_service_commit_version || return $?
    else
        ddnsto_linux_environment_capability "$SERVICE_EXEC" || return $?
        installer_exec_native "$ZSETUP_BIN" run -- "$SERVICE_EXEC" -v || return $?
    fi
    status '[4/4] Installing and checking the DDNSTO system service...'
    if [ "${DDNSTO_LEGACY_MIGRATION:-0}" = 1 ]; then ddnsto_legacy_before_activate || return $?; fi
    installer_service_activate || return $?
    status 'DDNSTO installation completed'
}

ddnsto_install() {
    DDNSTO_LEGACY_MIGRATION=0
    LAYOUT_READY=0; LAYOUT_CHANGED=0
    ddnsto_parse_args "$@" || return $?
    if [ "$PLAN_ONLY" = 1 ]; then ddnsto_plan; return $?; fi
    : "${ZSETUP_BIN:?zsetup is required}"
    os=${ZSETUP_OS:-$("$ZSETUP_BIN" context get os)}
    package_manager=${ZSETUP_PACKAGE_MANAGER:-$("$ZSETUP_BIN" context get package_manager)}
    arch=${ZSETUP_ARCH:-$("$ZSETUP_BIN" context get arch)}
    ddnsto_detect_platform || return $?
    ddnsto_validate_platform_options || return $?
    ddnsto_business_environment_preflight || return $?
    [ "$REQUESTED_METHOD" != docker ] || { ddnsto_error 'Docker requires the public entry'; return 2; }
    case "$detected_platform" in linux|openwrt) business_platform=$detected_platform ;; *) ddnsto_error 'native installation unavailable for this device'; return 2 ;; esac
    if [ "$business_platform" = linux ] && command -v ddnsto_process_needed >/dev/null 2>&1 && ddnsto_process_needed; then
        ddnsto_process_entry "$@"
        return $?
    fi
    case "$ACTION" in
        status|start|stop|restart|repair|configure|uninstall) ddnsto_managed_action; return $? ;;
    esac
    : "${ZSETUP_SOURCE_BASES:?source group is required}"
    INSTALLER_REMOTE_APP=ddnsto
    if [ "$ACTION" = ensure ]; then
        ddnsto_ensure_preflight || return $?
        DDNSTO_ENSURE_ACTIVE=1
        ENSURE_TOKEN=$TOKEN
        ip_uid=$("$ZSETUP_BIN" storage / get effective_uid) || return 12
        if [ "$ip_uid" != 0 ]; then
            if [ "$business_platform" = linux ]; then
                ddnsto_ensure_authorize || return $?
                installer_privilege_install ddnsto "$@" || return $?
                # The protected root program returns zero only after its own
                # local stability check; it never writes our user-owned log.
                ddnsto_flow_note installed
                ddnsto_flow_note started
                return 0
            fi
            ddnsto_flow_error E_PERMISSION '管理路由器服务需要 root 权限' '请以 root 登录设备后粘贴同一条命令'; return 2
        fi
        if [ "$business_platform" = linux ]; then ddnsto_ensure_linux
        else ddnsto_ensure_openwrt; fi
        return $?
    fi
    if [ "$business_platform" = linux ]; then
        [ -z "${DDNSTO_BIN_PATH:-}" ] || { ddnsto_error 'DDNSTO_BIN_PATH is retired; use --installer-prefix for the protected installation root'; return 2; }
        [ ! -e "${DDNSTO_DOCKER_STATE_DIR:-/etc/ddnsto-docker}" ] && [ ! -L "${DDNSTO_DOCKER_STATE_DIR:-/etc/ddnsto-docker}" ] || { ddnsto_error 'Docker state conflicts with native installation'; return 2; }
        if [ "$ACTION" = update ]; then ddnsto_managed_owned || return $?; fi
        ip_uid=$("$ZSETUP_BIN" storage / get effective_uid) || return 12
        if [ "$ip_uid" != 0 ]; then installer_privilege_install ddnsto "$@"; return $?; fi
        installer_layout ddnsto system || return $?
        ddnsto_linux_product_select root || return $?
        installer_service_prepare ddnsto || return $?
        if ddnsto_layout_enabled; then ddnsto_layout_prepare || return $?; fi
        if [ "$ACTION" = install ] && { [ -n "$SERVICE_OLD" ] || [ "$SERVICE_HAD_UNIT" = 1 ]; }; then
            ddnsto_error 'already installed; use update to preserve identity or configure to change Token'
            return 2
        fi
        if [ "$ACTION" = update ]; then
            [ -n "$SERVICE_OLD" ] && [ "$SERVICE_HAD_UNIT" = 1 ] && [ "$SERVICE_HAD_CONFIG" = 1 ] || { ddnsto_error 'update requires a complete managed installation'; return 2; }
        fi
        ddnsto_linux || return $?
        installer_transaction_finish
        return $?
    fi
    case "$ACTION" in install|update) ;; *) return 2 ;; esac
    ddnsto_openwrt_preflight || return $?
    ddnsto_openwrt_prepare || return $?
    # Recheck installed/config state under the machine lease before downloads.
    ddnsto_openwrt_preflight || return $?
    INSTALLER_PACKAGE_CLEANUP=ddnsto_package_restore
    ddnsto_openwrt || return $?
    PACKAGE_PHASE=complete
    installer_transaction_finish
}

# Generated from templates/product-pins.sh.in and platform-releases.json; edit those sources, then run scripts/build-entrypoints.py.
# Maintained product metadata; embedded in install.sh, never fetched at runtime.
# HTTPS bytes verified 2026-11-03; see docs/ddnsto-artifacts-2026-11-03.json.
# lite is the lightweight channel; 4.2.8 temporarily contains Micro binaries.
# Size metadata is audited per artifact, never inferred from the channel name.

ddnsto_process_product_metadata() {
    PROCESS_VARIANT=$1
    case "$1:$arch" in
        standard:x86_64|standard:aarch64)
            PROCESS_VERSION=$(ddnsto_pinned_version standard linux) || return 11
            PROCESS_PRODUCT_PATH="linux-binary/ddnsto-standard-$PROCESS_VERSION.tar.gz"
            PROCESS_DIGEST=$(ddnsto_pinned_sha "$PROCESS_PRODUCT_PATH") || return 11
            PROCESS_DOWNLOAD_BYTES=16589123
            case "$arch" in
                x86_64) PROCESS_EXPANDED_BYTES=4373324 ;;
                aarch64) PROCESS_EXPANDED_BYTES=11141304 ;;
            esac ;;
        zig:x86_64|zig:aarch64)
            PROCESS_VERSION=4.2.1
            case "$arch" in
                x86_64)
                    PROCESS_PRODUCT_PATH=ddnsto-zig/ddnsto.x86_64
                    PROCESS_DIGEST=76e21cb89b623ae57ac928380d2fce3c51b502c04a4b58f36bb59ab5cdd3ca5d
                    PROCESS_DOWNLOAD_BYTES=752664 ;;
                aarch64)
                    PROCESS_PRODUCT_PATH=ddnsto-zig/ddnsto.arm64
                    PROCESS_DIGEST=032e14eae082515f355b2199518b68f506fe7579eb22e58238f48a0bc6fab520
                    PROCESS_DOWNLOAD_BYTES=1483696 ;;
            esac
            PROCESS_EXPANDED_BYTES=0 ;;
        *) return 11 ;;
    esac
}

ddnsto_pinned_package_sizes() {
    case "$1" in
        openwrt/lite/4.2.9/ddnsto_aarch64.ipk) printf '%s %s\n' 908047 1720320 ;;
        openwrt/lite-apk/4.2.9/ddnsto_aarch64.apk) printf '%s %s\n' 905932 1720320 ;;
        openwrt/lite/4.2.9/ddnsto_arm.ipk) printf '%s %s\n' 837127 901120 ;;
        openwrt/lite-apk/4.2.9/ddnsto_arm.apk) printf '%s %s\n' 837296 901120 ;;
        openwrt/lite/4.2.9/ddnsto_mipsel.ipk) printf '%s %s\n' 934663 1007616 ;;
        openwrt/lite-apk/4.2.9/ddnsto_mipsel.apk) printf '%s %s\n' 935546 1007616 ;;
        openwrt/lite/4.2.9/ddnsto_x86_64.ipk) printf '%s %s\n' 832013 892928 ;;
        openwrt/lite-apk/4.2.9/ddnsto_x86_64.apk) printf '%s %s\n' 832284 892928 ;;
        openwrt/backup/luci-app-ddnsto.ipk) printf '%s %s\n' 68577 327680 ;;
        openwrt/standard/4.2.8/ddnsto_aarch64.ipk) printf '%s %s\n' 4453031 11124736 ;;
        openwrt/standard/4.2.8/ddnsto_arm.ipk) printf '%s %s\n' 3912257 4038656 ;;
        openwrt/standard/4.2.8/ddnsto_mipsel.ipk) printf '%s %s\n' 3914674 4050944 ;;
        openwrt/standard/4.2.8/ddnsto_x86_64.ipk) printf '%s %s\n' 4475362 4595712 ;;
        openwrt/standard-apk/4.2.8/ddnsto_aarch64.apk) printf '%s %s\n' 4434096 11149312 ;;
        openwrt/standard-apk/4.2.8/ddnsto_arm.apk) printf '%s %s\n' 3915642 4063232 ;;
        openwrt/standard-apk/4.2.8/ddnsto_mipsel.apk) printf '%s %s\n' 3917513 4075520 ;;
        openwrt/standard-apk/4.2.8/ddnsto_x86_64.apk) printf '%s %s\n' 4477392 4620288 ;;
        openwrt/lite/4.2.8/ddnsto_aarch64.ipk) printf '%s %s\n' 4665736 10338304 ;;
        openwrt/lite/4.2.8/ddnsto_arm.ipk) printf '%s %s\n' 3419706 3543040 ;;
        openwrt/lite/4.2.8/ddnsto_mipsel.ipk) printf '%s %s\n' 4242847 4440064 ;;
        openwrt/lite/4.2.8/ddnsto_x86_64.ipk) printf '%s %s\n' 4264876 4370432 ;;
        openwrt/lite-apk/4.2.8/ddnsto_aarch64.apk) printf '%s %s\n' 4661994 10362880 ;;
        openwrt/lite-apk/4.2.8/ddnsto_arm.apk) printf '%s %s\n' 3422086 3567616 ;;
        openwrt/lite-apk/4.2.8/ddnsto_mipsel.apk) printf '%s %s\n' 4246808 4464640 ;;
        openwrt/lite-apk/4.2.8/ddnsto_x86_64.apk) printf '%s %s\n' 4266424 4395008 ;;
        openwrt/luci-app-ddnsto.ipk) printf '%s %s\n' 75675 327680 ;;
        openwrt/luci-i18n-ddnsto-zh-cn.ipk) printf '%s %s\n' 1484 40960 ;;
        openwrt/luci-app-ddnsto.apk) printf '%s %s\n' 75277 327680 ;;
        openwrt/luci-i18n-ddnsto-zh-cn.apk) printf '%s %s\n' 1294 40960 ;;
        *) return 11 ;;
    esac
}
ddnsto_recommended_version() {
    case "$1" in
        linux) printf '%s\n' 4.2.9 ;;
        openwrt) printf '%s\n' 4.2.8 ;;
        synology) printf '%s\n' 4.2.9 ;;
        asus)
            [ -n "${ASUS_CHANNEL:-}" ] || ddnsto_asus_facts || return $?
            ddnsto_asus_version "$ASUS_CHANNEL" ;;
        *) return 11 ;;
    esac
}

ddnsto_pinned_version() {
    case "${2:-openwrt}:$1" in
        linux:standard) printf '%s\n' 4.2.9 ;;
        openwrt:zig) printf '%s\n' 4.2.9 ;;
        openwrt:standard|openwrt:lite) printf '%s\n' 4.2.8 ;;
        *) printf '%s\n' 'DDNSTO: unknown pinned variant' >&2; return 11 ;;
    esac
}

ddnsto_pinned_sha() {
    case "$1" in
        openwrt/lite/4.2.9/ddnsto_aarch64.ipk) printf '%s\n' 417ce6cf2a87f6a13c3ac7dfd432f1b05bf0160c85fd60d880da89d4cecf53b4 ;;
        openwrt/lite-apk/4.2.9/ddnsto_aarch64.apk) printf '%s\n' 1c325ab3d1b77f7916df711db63b16bbf1850a4562cdaa60bcaad771a85213e2 ;;
        openwrt/lite/4.2.9/ddnsto_arm.ipk) printf '%s\n' 9a5c58c62a94abc9c3434a3da1b12d3a3aa5d99cdece3c599ae9797a9b644101 ;;
        openwrt/lite-apk/4.2.9/ddnsto_arm.apk) printf '%s\n' 9f879c75e6adfa37c662be39066ec21f141aedc95167a1d964f744a89a78d5c8 ;;
        openwrt/lite/4.2.9/ddnsto_mipsel.ipk) printf '%s\n' e2a48dadba932acb1ac5517dc24bc80bf88826ed14ba49e4b4570e509631bfcc ;;
        openwrt/lite-apk/4.2.9/ddnsto_mipsel.apk) printf '%s\n' 2e8f12de10e17edc1f6e6f8170acbf0b2ff353e85eafa04a2b1bd5891c3b9f89 ;;
        openwrt/lite/4.2.9/ddnsto_x86_64.ipk) printf '%s\n' b5743f9071200befea2b96f19a6ca68f2ad61866fdf65a3f7159cf18c1d2e6aa ;;
        openwrt/lite-apk/4.2.9/ddnsto_x86_64.apk) printf '%s\n' 3d566fa41bed8e96373b0c9dcddaaf2ae5e497713c4214a1d362820b837d21f8 ;;
        openwrt/backup/luci-app-ddnsto.ipk) printf '%s\n' 2fb3a2a437ca5df57afada872158d38e82efac55e75c10d8c83872b430469375 ;;
        linux-binary/ddnsto-standard-4.2.9.tar.gz) printf '%s\n' fccde60849f3eb78d51dce2716ae3d886088a057bee5abef9176fd59fc159a95 ;;
        openwrt/lite-apk/4.2.8/ddnsto_aarch64.apk) printf '%s\n' aaf16937cad6373849ad1d1f15d64b9a085a55d4f44778c2458997fb2af0b65d ;;
        openwrt/lite-apk/4.2.8/ddnsto_arm.apk) printf '%s\n' 2834dfe9fe683d6dfffed8b73a71a7d84867789fbd8537fe3e21f8ea7e4e8c6b ;;
        openwrt/lite-apk/4.2.8/ddnsto_mipsel.apk) printf '%s\n' 91cfe44983494d3efea407fe5bd4ee5c76e227e821cd5729684ef92f46d3043e ;;
        openwrt/lite-apk/4.2.8/ddnsto_x86_64.apk) printf '%s\n' b725dab7fd7387527c03015f37cfa1e5424e13d550cc0d2fba3a7067627cef96 ;;
        openwrt/lite/4.2.8/ddnsto_aarch64.ipk) printf '%s\n' f400d53e82b4ad83da42e05b8561e3a92afbaca21f228fb994d2a5ed659474a7 ;;
        openwrt/lite/4.2.8/ddnsto_arm.ipk) printf '%s\n' c9ab02d44f753eb1129570687ec1fd31246f654444fc77dc219a7dd91fb7417e ;;
        openwrt/lite/4.2.8/ddnsto_mipsel.ipk) printf '%s\n' 3e331d2f59f891f33b2f3c00a8cecd429a266c5a52810966f78051aef267c1fb ;;
        openwrt/lite/4.2.8/ddnsto_x86_64.ipk) printf '%s\n' ed4bd946f54840a61312e4121cc6887e874baea00506711c2ce3e69f4f8411ac ;;
        openwrt/luci-app-ddnsto.apk) printf '%s\n' 102c719da95edb67eaa7a49755c38fb9b27aad787c5b97082955643c5d6104db ;;
        openwrt/luci-app-ddnsto.ipk) printf '%s\n' 9cb763583fbd51f08fd170b503ce19f1154d2e3ba9771661532be193536c8a14 ;;
        openwrt/luci-i18n-ddnsto-zh-cn.apk) printf '%s\n' 39ef34c34e20e21a7ae1b92f87f706e6cc2c4c7ac0bd6bfa9435820be5319903 ;;
        openwrt/luci-i18n-ddnsto-zh-cn.ipk) printf '%s\n' 1d2ae00afce28d0299bd927302e6db01fc6bc722840be07b0097d1704c449572 ;;
        openwrt/standard-apk/4.2.8/ddnsto_aarch64.apk) printf '%s\n' 67e3e784a38a05aa8d3c8693caa8fd20d8316ca950268b956f688df6a1f11d8f ;;
        openwrt/standard-apk/4.2.8/ddnsto_arm.apk) printf '%s\n' 4d5c656af9560ba2a039f7305968ad086788204dcc678e8bc6bbbe345a481bf9 ;;
        openwrt/standard-apk/4.2.8/ddnsto_mipsel.apk) printf '%s\n' 8ef767b45b7546e2b4e979ac0fc426d663e34988c816e465a6c0b8b54a62d9b8 ;;
        openwrt/standard-apk/4.2.8/ddnsto_x86_64.apk) printf '%s\n' 6740fea1fbc6f58de41d5024af0d4c6d523599947c50b70889c15646f0a482c0 ;;
        openwrt/standard/4.2.8/ddnsto_aarch64.ipk) printf '%s\n' 5f291b4c28daefe4298f33d8dae9860945091bdb4af357d58b1c4553e41828cf ;;
        openwrt/standard/4.2.8/ddnsto_arm.ipk) printf '%s\n' acc8df1f81049cde0695357347aeeeecec1f99046e5e91fed1cfdde5cbedc3c6 ;;
        openwrt/standard/4.2.8/ddnsto_mipsel.ipk) printf '%s\n' 0afd87b8a17db1616b73e64625badd7eae714cf1bcdb963cc46038b8288a0553 ;;
        openwrt/standard/4.2.8/ddnsto_x86_64.ipk) printf '%s\n' d2965019064df274cea7a04433aabeb767a4b49502f724d61aa26adf641eda63 ;;
        *) printf '%s\n' "DDNSTO: no pinned artifact for $1; use a reviewed newer installer" >&2; return 11 ;;
    esac
}

# Exact reviewed product identities also cover packed binaries without readable
# assignment markers. This is capability evidence, not a version-string bypass.
ddnsto_linux_assignment_sha() {
    case "${arch:-}" in
        x86_64) printf '%s\n' f37bbf799eb5bb07278468ee95cb0afa7a45cf579d7c8dbbd236a804e36c3cf2 ;;
        aarch64) printf '%s\n' 5ef11827a5837c3141dee288cfcc32c2456210558ba76f5c8b5a849e91fe4df0 ;;
        *) return 11 ;;
    esac
}

# Exact reviewed Zig binaries, independent of package-manager version labels.
ddnsto_openwrt_zig_sha() {
    case "$1" in
        aarch64) printf '%s\n' d51d2a8be4281914e9f9dee14f9aa8e43c1bee499b239c996ffd9ac399af4f17 ;;
        arm|armv7) printf '%s\n' 825379acaa9dd80c297137f603a97098a0891324a4d816d6d7d7d73e3cdd711d ;;
        mipsel) printf '%s\n' e05b51e0e64a6ec4b93bcf50bf46ff8bf3f6231ba24dd5e67cb745bd19ecee22 ;;
        x86_64) printf '%s\n' fb27ff4068ef11f23011cfff8d0d4e24e7723cf717dcee03a9934f81d844751d ;;
        *) return 11 ;;
    esac
}

# Previously shipped 4.2.2 binaries: recognition only, never installation targets.
ddnsto_openwrt_legacy_zig_sha() {
    case "$1" in
        aarch64) printf '%s\n' f03976ccff955042beadbfe4e839474854bad714e9eb6dc5d54268d29855f055 ;;
        arm|armv7) printf '%s\n' 7adffae9dae7d6b88329fdd64943fadd2f8835f0ac5027249a8c9e7e51462343 ;;
        mipsel) printf '%s\n' 91910159171ce6dd52f65aa60911ee8ea85f22490040607b511ade11b502a2a4 ;;
        x86_64) printf '%s\n' cc85bdf8c8338d9340c3e1ff7ae47bd8425170fe6a9172c40baa9746c87f2c6e ;;
        *) return 11 ;;
    esac
}

# Recovery input only: ARM64 APK Zig 4.2.2 previously shipped by this installer.
ddnsto_openwrt_recovery_sha() { printf '%s\n' fa8715e298357b1f194fd303b7bc53fe97fc2d62847099c8942fb1d833c44bba; }

# Reviewed product sizes for the systemd service transaction.
# Keep product selection in a subshell: service policy must not change the
# process-mode selector's state. Historical explicit versions use old ceilings.
ddnsto_linux_storage_policy() {
    dl_sizes=$(ddnsto_process_product_metadata "${LINUX_VARIANT:-standard}" &&
        printf '%s %s\n' "$PROCESS_DOWNLOAD_BYTES" "$PROCESS_EXPANDED_BYTES") || return 11
    set -- $dl_sizes
    [ "$#" = 2 ] || return 11
    INSTALLER_MAX_DOWNLOAD=$1
    INSTALLER_RESERVE=8388608
    if [ "${LINUX_VARIANT:-standard}" = zig ]; then
        INSTALLER_RESERVE=1048576
        set -- "$1" "$1"
    fi
    # Block rounding and 256 KiB for wrapper/config/receipts. Count extraction
    # and candidate separately; old committed binaries are retained, not copied.
    INSTALLER_MAX_EXPANDED=$(( (($2 + 4095) / 4096) * 4096 + 262144 ))
    INSTALLER_MAX_FILES=16
    installer_space_budget "$INSTALLER_MAX_DOWNLOAD" "$INSTALLER_MAX_EXPANDED" "$INSTALLER_MAX_EXPANDED" 0
    [ "${LINUX_VARIANT:-standard}" != zig ] || INSTALLER_REQUIRED_BYTES=$((INSTALLER_REQUIRED_BYTES - 8388608 + INSTALLER_RESERVE))
}

# Product selection precedes both user preparation and root service staging.
# No cross-implementation identity migration is implied by available space.
ddnsto_linux_current_variant() (
    [ -L "$INSTALLER_PREFIX/current" ] || { printf 'standard\n'; return; }
    target=$(readlink "$INSTALLER_PREFIX/current") || return 2
    case "$target" in versions/*) ;; *) return 2 ;; esac
    installer_service_version "${target#versions/}" || return 2
    executable="$INSTALLER_PREFIX/$target/bin/ddnsto"
    wrapper="${executable%/*}/.service-run"
    [ -f "$wrapper" ] && [ ! -L "$wrapper" ] || return 2
    installer_file_size "$wrapper" || return 2
    [ "$INSTALLER_FILE_SIZE" -le 4096 ] || return 2
    # Compare against the derived YAML path, not the management JSON.
    config=${SERVICE_CONFIG:-/etc/ddnsto/ddnsto-config.json}
    expected=$(ddnsto_zig_service_wrapper "$executable" "${config%/*}/.ddnsto-zig.yaml") || return 2
    if [ "$(cat "$wrapper")" = "$expected" ]; then printf 'zig\n'; else printf 'standard\n'; fi
)

ddnsto_linux_product_budget() {
    installer_policy ddnsto || return $?
    if [ "$DL_MODE" = bridge ]; then
        installer_space_budget "$INSTALLER_MAX_DOWNLOAD" "$INSTALLER_MAX_EXPANDED" "$INSTALLER_MAX_EXPANDED" "$INSTALLER_MAX_DOWNLOAD"
        [ "$LINUX_VARIANT" != zig ] || INSTALLER_REQUIRED_BYTES=$((INSTALLER_REQUIRED_BYTES - 8388608 + INSTALLER_RESERVE))
    fi
}

ddnsto_privilege_policy() { ddnsto_linux_product_select bridge; }

ddnsto_privilege_download() {
    dl_relative="linux-binary/$archive_name"
    [ "$LINUX_VARIANT" != zig ] || dl_relative=$PROCESS_PRODUCT_PATH
    installer_download "$dl_relative" "$transaction_dir/${dl_relative##*/}" "$digest"
}

# User preparation cannot read the private unit/config. Authenticate the
# readable protected receipt only; root revalidates the entire installation.
ddnsto_linux_prepared_current() {
    SERVICE_CONFIG=/etc/ddnsto/ddnsto-config.json
    [ "$("$ZSETUP_BIN" storage "$INSTALLER_PREFIX/.managed" get system_protected)" = true ] || return 12
    installer_file_size "$INSTALLER_PREFIX/.managed" || return 2
    [ "$INSTALLER_FILE_SIZE" = 7 ] && [ "$(cat "$INSTALLER_PREFIX/.managed")" = ddnsto ] || return 2
    [ -L "$INSTALLER_PREFIX/current" ] || return 2
    SERVICE_OLD=$(readlink "$INSTALLER_PREFIX/current") || return 2
    ddnsto_managed_receipt "$SERVICE_OLD" || return $?
}

ddnsto_linux_product_select() {
    DL_MODE=$1; LINUX_VARIANT=standard; DL_OLD=
    if [ -e "$INSTALLER_PREFIX/.managed" ] || [ -L "$INSTALLER_PREFIX/.managed" ]; then
        if [ "$DL_MODE" = bridge ]; then ddnsto_linux_prepared_current || return $?
        else ddnsto_managed_owned || return $?; fi
        DL_OLD=$SERVICE_OLD
        LINUX_VARIANT=$(ddnsto_linux_current_variant) || return $?
    fi
    if [ -n "${DDNSTO_VERSION:-}" ] && [ "$DDNSTO_VERSION" != "$(ddnsto_pinned_version standard linux)" ]; then
        [ "$LINUX_VARIANT" = standard ] && [ "${FORCE_VERSION:-}" != lite ] || {
            ddnsto_error 'E_VERSION: explicit historical versions cannot select Zig'; return 2;
        }
        ddnsto_linux_product_budget
        return $?
    fi
    if [ "$LINUX_VARIANT" = zig ] && [ "${FORCE_VERSION:-}" = standard ]; then
        ddnsto_error 'E_PRODUCT: Zig to standard identity migration has not been verified; current installation retained'; return 2
    fi
    ddnsto_linux_product_budget || return $?
    dl_work=${installer_work_dir:-${ZSETUP_WORK_DIR:-$INSTALLER_PREFIX/.staging}}
    [ "$DL_MODE" != bridge ] || dl_work=${installer_work_dir:-${ZSETUP_WORK_DIR:-$HOME/.local/state/linkease/ddnsto/.staging}}
    dl_available=
    for dl_path in "$INSTALLER_PREFIX" "$dl_work"; do
        dl_free=$("$ZSETUP_BIN" storage "$dl_path" get available_bytes) || return 12
        case "$dl_free" in ''|*[!0-9]*) ddnsto_error 'E_STORAGE: cannot determine available bytes'; return 12 ;; esac
        if [ -z "$dl_available" ] || [ "$dl_free" -lt "$dl_available" ]; then dl_available=$dl_free; fi
    done
    if [ "${FORCE_VERSION:-}" = lite ] || [ "$dl_available" -lt "$INSTALLER_REQUIRED_BYTES" ]; then
        if [ "$LINUX_VARIANT" != zig ]; then
            [ -z "$DL_OLD" ] && [ "${FORCE_VERSION:-}" != standard ] || {
                ddnsto_error 'E_SPACE: standard does not fit; existing clients are not automatically migrated or downgraded'; return 12;
            }
            LINUX_VARIANT=zig
            ddnsto_linux_product_budget || return $?
        fi
    fi
    if [ "$LINUX_VARIANT" = zig ]; then
        [ "${BUSINESS_ENV:-production}" = production ] && [ "${SWITCH_ENVIRONMENT:-0}" = 0 ] || {
            ddnsto_error 'E_SPACE: Zig test-environment switching is not verified; client unchanged'; return 12;
        }
        command -v jq >/dev/null 2>&1 || {
            ddnsto_error 'E_DEPENDENCY: low-space Zig system service requires existing jq; no packages were installed'; return 2;
        }
    fi
    [ "$dl_available" -ge "$INSTALLER_REQUIRED_BYTES" ] || {
        ddnsto_error "E_SPACE: $LINUX_VARIANT requires $INSTALLER_REQUIRED_BYTES bytes; available $dl_available"; return 12;
    }
    printf 'DDNSTO: selected %s; service budget %s bytes.\n' "$LINUX_VARIANT" "$INSTALLER_REQUIRED_BYTES" >&2
}

# Systemd Zig protocol renderers. These only emit data; callers validate
# ownership and commit via bounded capture. Automatic product selection remains
# disabled until fresh installation and privilege preparation are integrated.
ddnsto_zig_config_render() (
    config=$1; state=$2
    case "$state" in
        /*) ;;
        *) return 2 ;;
    esac
    case "$state" in /|*/../*|*/..|*/./*|*/.|*'
'*|*"$(printf '\r')"*) return 2 ;; esac
    [ -f "$config" ] && [ ! -L "$config" ] || return 2
    size=$(wc -c < "$config") || return 2
    [ "$size" -le 16384 ] || return 2
    command -v jq >/dev/null 2>&1 || return 2
    # JSON quoted scalars are YAML scalars too. Do not interpolate input into
    # jq source or shell code. Reject unknown settings instead of losing them.
    jq -ers --arg state "$state" '
      def reject: error("unsupported service configuration");
      if length != 1 then reject else .[0] end |
      if type != "object" then reject else . end |
      if (keys - ["token", "routeridx", "supplierCode"] | length) != 0 then reject else . end |
      if (.token | type != "string" or length == 0) then reject else . end |
      (if has("routeridx") then .routeridx else 0 end) as $raw |
      (if ($raw | type) == "string" then
         if ($raw | test("^[0-9]+$")) then ($raw | tonumber) else reject end
       else $raw end) as $idx |
      if ($idx | type) != "number" then reject
      elif $idx < 0 or $idx > 2147483647 or ($idx | floor) != $idx then reject else . end |
      (if has("supplierCode") then .supplierCode else "" end) as $supplier |
      if ($supplier | type) != "string" then reject else . end |
      "userToken: " + (.token | tojson),
      "routerIdx: " + ($idx | tostring),
      "supplierCode: " + ($supplier | tojson),
      "bootConfigPath: " + ($state + "/.ddnsto_boot.cfg" | tojson),
      "logPath: " + ($state + "/logs" | tojson),
      "httpAddr: \"127.0.0.1:0\"",
      "webdav:", "  enabled: false"
    ' "$config" 2>/dev/null
)

ddnsto_zig_service_wrapper() (
    # Use the common POSIX quote encoder; no token is embedded in the wrapper
    # or process argv. Configuration must be a separately protected file.
    for path in "$1" "$2"; do
        case "$path" in /*) ;; *) return 2 ;; esac
        case "$path" in *'
'*|*"$(printf '\r')"*) return 2 ;; esac
    done
    printf '#!/bin/sh\nexec '
    for path in "$1" --config "$2" run; do
        installer_service_replace "$path" "'" "'\\''"
        printf "'%s' " "$service_replaced"
    done
    printf '\n'
)

# JSON remains authoritative. Regenerate derived YAML before coordinator starts,
# including rollback restarts, while the existing service lease is held.
ddnsto_service_before_start() (
    if command -v ddnsto_layout_enabled >/dev/null 2>&1 && ddnsto_layout_enabled; then
        ddnsto_layout_refresh
        return $?
    fi
    [ -L "$INSTALLER_PREFIX/current" ] || return 0
    current=$(readlink "$INSTALLER_PREFIX/current") || return 2
    case "$current" in versions/*) ;; *) return 2 ;; esac
    installer_service_version "${current#versions/}" || return 2
    executable="$INSTALLER_PREFIX/$current/bin/ddnsto"
    wrapper="${executable%/*}/.service-run"
    [ -f "$wrapper" ] && [ ! -L "$wrapper" ] || return 2
    wrapper_size=$(wc -c < "$wrapper") || return 2
    [ "$wrapper_size" -le 4096 ] || return 2
    state=${SERVICE_CONFIG%/*}
    runtime="$state/.ddnsto-zig.yaml"
    expected=$(ddnsto_zig_service_wrapper "$executable" "$runtime") || return 2
    # Only the exact generated wrapper opts in, never caller environment flags.
    [ "$(cat "$wrapper")" = "$expected" ] || return 0
    for protected in "$state" "$SERVICE_CONFIG" "$wrapper" "$runtime"; do
        [ ! -L "$protected" ] || return 12
        [ "$("$ZSETUP_BIN" storage "$protected" get system_protected)" = true ] || return 12
    done
    [ ! -e "$runtime" ] || [ -f "$runtime" ] || return 12
    umask 077
    candidate=$(mktemp "$state/.zig-config.XXXXXX") || return 12
    trap 'rm -f "$candidate"' EXIT
    if ! ddnsto_zig_config_render "$SERVICE_CONFIG" "$state" > "$candidate"; then
        printf '%s\n' 'DDNSTO: Zig service configuration is invalid; service was not started.' >&2
        return 2
    fi
    # Native capture commits atomically, preserving old output on failure.
    installer_exec_native "$ZSETUP_BIN" capture -o "$runtime" --max-bytes 32768 \
        --min-free-bytes "$INSTALLER_RESERVE" -- cat "$candidate" || return $?
    chmod 0600 "$runtime" || return 12
)

# Uses the ordinary protected service transaction, not an independent installer.
ddnsto_zig_install() {
    if [ -n "$SERVICE_OLD" ]; then
        [ "$(ddnsto_linux_current_variant)" = zig ] && [ "${SERVICE_OLD#versions/}" = "$version_num" ] || {
            ddnsto_error 'E_VERSION: cross-client migration or downgrade is not permitted'; return 2;
        }
    fi
    if [ "$SERVICE_CACHED" = 0 ]; then
        mkdir -p "$transaction_dir/products" || return 12
        installer_download "$PROCESS_PRODUCT_PATH" "$transaction_dir/products/ddnsto" "$digest" 0 "$PROCESS_DOWNLOAD_BYTES" || return $?
        chmod 0755 "$transaction_dir/products/ddnsto" || return 12
        installer_exec_native "$ZSETUP_BIN" capture -o "$transaction_dir/client-version" --max-bytes 128 \
            --min-free-bytes "$INSTALLER_RESERVE" -- "$transaction_dir/products/ddnsto" -v || return $?
        [ "$(cat "$transaction_dir/client-version")" = "$version_num" ] || {
            ddnsto_error 'E_VERSION: raw Zig version differs from reviewed product metadata'; return 11;
        }
        installer_service_stage || return $?
        ddnsto_zig_service_wrapper "$SERVICE_EXEC" "${SERVICE_CONFIG%/*}/.ddnsto-zig.yaml" > "$SERVICE_CANDIDATE/bin/.service-run" || return 12
        installer_service_copy ddnsto || return $?
        installer_service_commit_version || return $?
    fi
    installer_service_activate
}

ddnsto_zig_register() {
    [ "${BUSINESS_ENV:-production}" = production ] || return 2
    DDNSTO_ZIG_NEW_RUNTIME=0
    zig_state=${SERVICE_CONFIG%/*}
    if [ "${ACTION:-install}" = update ]; then
        SERVICE_CONFIG_TOUCHED=0
        ddnsto_managed_rewrite_unit || return $?
        ddnsto_linux_register_environment
        return $?
    fi
    [ "$SERVICE_HAD_CONFIG" = 0 ] && [ "$SERVICE_HAD_UNIT" = 0 ] || {
        ddnsto_error 'E_OWNERSHIP: existing configuration must not be overwritten'; return 2;
    }
    # Unknown runtime data is not an invitation to take over an old identity.
    for zig_existing in "$zig_state/.ddnsto-zig.yaml" "$zig_state/.ddnsto_boot.cfg"; do
        [ ! -e "$zig_existing" ] && [ ! -L "$zig_existing" ] || {
            ddnsto_error 'E_OWNERSHIP: existing Zig state requires explicit migration'; return 2;
        }
    done
    mkdir -p "$zig_state/logs" || return 12
    [ "$("$ZSETUP_BIN" storage "$zig_state/logs" get system_protected)" = true ] || return 12
    installer_exec_native "$ZSETUP_BIN" capture -o "$SERVICE_CONFIG" --max-bytes 16384 \
        --min-free-bytes "$INSTALLER_RESERVE" -- jq -n --arg token "$TOKEN" \
        '{token:$token,routeridx:0,supplierCode:""}' || return $?
    chmod 0600 "$SERVICE_CONFIG" || return 12
    installer_service_escape_exec "${SERVICE_EXEC%/*}/.service-run"
    printf '[Unit]\nDescription=DDNSTO Zig\nAfter=network.target\n[Service]\nType=simple\nExecStart=/bin/sh "%s"\nRestart=always\nRestartSec=5\n[Install]\nWantedBy=multi-user.target\n' \
        "$service_escaped" > "$transaction_dir/zig-unit" || return 12
    installer_exec_native "$ZSETUP_BIN" capture -o "$SERVICE_UNIT" --max-bytes 16384 \
        --min-free-bytes "$INSTALLER_RESERVE" -- cat "$transaction_dir/zig-unit" || return $?
    chmod 0644 "$SERVICE_UNIT" || return 12
    DDNSTO_ZIG_NEW_RUNTIME=1
    ddnsto_linux_register_environment
}

# Read-only, bounded Docker discovery; never changes context or starts an engine.
# A reachable engine is NOT proof of a supported DDNSTO container installation.
ddnsto_probe_docker() (
    command -v docker >/dev/null 2>&1 || { echo cli-unavailable; return; }
    command -v timeout >/dev/null 2>&1 || { echo probe-timeout-unavailable; return; }
    if [ -n "${DOCKER_CONTEXT:-}" ]; then
        endpoint=$(timeout 5 docker context inspect "$DOCKER_CONTEXT" --format '{{.Endpoints.docker.Host}}' 2>/dev/null) || { echo context-unavailable; return; }
    elif [ -n "${DOCKER_HOST:-}" ]; then
        endpoint=$DOCKER_HOST
    else
        endpoint=$(timeout 5 docker context inspect --format '{{.Endpoints.docker.Host}}' 2>/dev/null) || { echo context-unavailable; return; }
    fi
    case "$endpoint" in
        unix:///*) socket_path=${endpoint#unix://} ;;
        '') echo context-unavailable; return ;;
        *) echo remote-endpoint; return ;;
    esac
    [ -S "$socket_path" ] || { echo socket-unavailable; return; }
    # Explicit endpoint prevents a context change from redirecting this probe.
    # Clear DOCKER_CONTEXT, which otherwise conflicts with an explicit host.
    unset DOCKER_CONTEXT
    engine=$(timeout 5 docker --host "$endpoint" info --format '{{.OSType}}|{{.Architecture}}|{{.OperatingSystem}}' 2>/dev/null) || { echo engine-unreachable; return; }
    case "$engine" in
        *'Docker Desktop'*) echo desktop-engine-unverified ;;
        linux\|*\|*) echo local-linux-engine ;;
        *) echo unsupported-engine ;;
    esac
)

# Restricted engineering candidate, not a native-device acceptance claim.
# main must embed this source, parse inputs, and hold the shared machine lock
# around ddnsto_docker_lifecycle for every mutating action. No bootstrap needed.
# Inputs: REQUESTED_METHOD=docker, detected_platform=linux, ACTION (default
# install), TOKEN (supplied or prompted only for conflict-free fresh install), DEVICE_NAME, NETWORK (or
# DDNSTO_DOCKER_NETWORK). main resolves TOKEN_FILE into TOKEN; this executor
# never reads TOKEN_FILE. Existing-container operations reject both inputs.
# DDNSTO_DOCKER_STATE_DIR is an engineering override, not a multi-instance API.
# Fresh install only. Same-pin update is a no-op; recreation/upgrade is blocked
# until the published binary's identity persistence has been verified.
# Uninstall retains ALL private state for future validated reinstallation.
# No claim that /ddnsto-config contains every identity input used by this image.

ddnsto_docker_error() { printf 'DDNSTO Docker: %s\n' "$*" >&2; }

ddnsto_docker_cli() (
    unset DOCKER_CONTEXT DOCKER_HOST DOCKER_TLS_VERIFY DOCKER_CERT_PATH
    timeout 120 docker --host "$ddocker_endpoint" "$@"
)

ddnsto_docker_discover() {
    [ "${REQUESTED_METHOD:-}" = docker ] && [ "${detected_platform:-}" = linux ] || {
        ddnsto_docker_error 'explicit Docker on generic Linux is required'; return 2;
    }
    [ "$(uname -s)" = Linux ] && [ "$(uname -m)" = x86_64 ] || return 2
    for ddocker_nas in /etc/synoinfo.conf /usr/syno /etc/config/uLinux.conf /etc/unraid-version /etc/openwrt_release; do
        [ ! -e "$ddocker_nas" ] || { ddnsto_docker_error 'NAS/OpenWrt networking is not accepted'; return 2; }
    done
    command -v docker >/dev/null 2>&1 && command -v timeout >/dev/null 2>&1 || return 2
    if [ -n "${DOCKER_CONTEXT:-}" ]; then
        ddocker_endpoint=$(timeout 5 docker context inspect "$DOCKER_CONTEXT" --format '{{.Endpoints.docker.Host}}' 2>/dev/null) || return 2
    elif [ -n "${DOCKER_HOST:-}" ]; then
        ddocker_endpoint=$DOCKER_HOST
    else
        ddocker_endpoint=$(timeout 5 docker context inspect --format '{{.Endpoints.docker.Host}}' 2>/dev/null) || return 2
    fi
    case "$ddocker_endpoint" in unix:///*) ;; *) ddnsto_docker_error 'local Unix endpoint required'; return 2 ;; esac
    case "$ddocker_endpoint" in *[!a-zA-Z0-9_./:-]*) return 2 ;; esac
    [ -S "${ddocker_endpoint#unix://}" ] || return 2
    ddocker_engine=$(
        unset DOCKER_CONTEXT DOCKER_HOST DOCKER_TLS_VERIFY DOCKER_CERT_PATH
        timeout 5 docker --host "$ddocker_endpoint" info --format '{{.OSType}}|{{.Architecture}}|{{.OperatingSystem}}|{{json .SecurityOptions}}' 2>/dev/null
    ) || return 2
    case "$ddocker_engine" in *Desktop*|*rootless*) ddnsto_docker_error 'Desktop/rootless engine is not accepted'; return 2 ;; esac
    case "$ddocker_engine" in linux\|x86_64\|*\|*|linux\|amd64\|*\|*) ;; *) ddnsto_docker_error 'Linux amd64 engine required'; return 2 ;; esac
    case "${ddocker_engine##*|}" in \[*\]) ;; *) ddnsto_docker_error 'engine security information unavailable'; return 2 ;; esac
    ddocker_image=linkease/ddnsto@sha256:f70d2afbb0da6b21ff8865a4f3d9869775360bfbec1fff03474e5478a702ad30
    ddocker_dir=${DDNSTO_DOCKER_STATE_DIR:-/etc/ddnsto-docker}
    case "$ddocker_dir" in /*) ;; *) return 2 ;; esac
    case "$ddocker_dir" in /|*/|*//*|*/../*|*/./*|*/..|*/.|*[!a-zA-Z0-9_./-]*) return 2 ;; esac
    # Inspect every component without following symlinks, even for fresh state.
    ddocker_component=$ddocker_dir
    while [ "$ddocker_component" != / ]; do
        [ ! -L "$ddocker_component" ] || { ddnsto_docker_error 'symlink state path rejected'; return 2; }
        ddocker_component=${ddocker_component%/*}
        ddocker_component=${ddocker_component:-/}
    done
}

ddnsto_docker_plan() (
    ddnsto_docker_discover || exit $?
    printf '%s\n' 'method=docker candidate=engineering' 'docker_installable=false' \
        'candidate_executor=available production_acceptance=unverified' \
        'network_required=bridge-or-host device_name_required=true' \
        'identity_persistence=unverified installation_performed=false'
)

ddnsto_docker_safe_value() {
    case "$1" in ''|*[!a-zA-Z0-9_-]*|-*) return 2 ;; esac
    [ "${#1}" -le 128 ]
}

ddnsto_docker_prompt_field() (
    exec 3<>/dev/tty
    printf '%s' "$1" >&3
    IFS= read -r ddocker_answer <&3 || exit 2
    printf '%s' "$ddocker_answer"
)

ddnsto_docker_fresh_inputs() {
    if [ -n "${NETWORK:-}" ] && [ -n "${DDNSTO_DOCKER_NETWORK:-}" ] && [ "$NETWORK" != "$DDNSTO_DOCKER_NETWORK" ]; then return 2; fi
    ddocker_network=${NETWORK:-${DDNSTO_DOCKER_NETWORK:-}}
    ddocker_token=${TOKEN:-}; ddocker_name=${DEVICE_NAME:-}
    # Reject invalid supplied fields before collecting any missing input.
    case "$ddocker_network" in ''|bridge|host) ;; *) ddnsto_docker_error 'network must be bridge or host'; return 2 ;; esac
    for ddocker_value in "$ddocker_token" "$ddocker_name"; do
        [ -z "$ddocker_value" ] || ddnsto_docker_safe_value "$ddocker_value" || {
            ddnsto_docker_error 'unsafe Token or device name'; return 2;
        }
    done
    if [ -z "$ddocker_token" ] && [ -n "${TOKEN_FILE:-}" ]; then
        ddnsto_docker_error 'Token file must be resolved by the entrypoint'; return 2
    fi
    if [ -z "$ddocker_token" ] || [ -z "$ddocker_name" ] || [ -z "$ddocker_network" ]; then
        [ -t 0 ] || {
            ddnsto_docker_error 'noninteractive fresh install requires Token, device name and explicit bridge or host network'; return 2;
        }
    fi
    if [ -z "$ddocker_token" ]; then
        ddocker_token=$(ddnsto_prompt_token) || { ddnsto_docker_error 'could not read Token'; return 2; }
    fi
    ddnsto_docker_safe_value "$ddocker_token" || { ddnsto_docker_error 'empty or unsafe Token'; return 2; }
    if [ -z "$ddocker_name" ]; then
        ddocker_name=$(ddnsto_docker_prompt_field 'Docker device name: ') || return 2
    fi
    ddnsto_docker_safe_value "$ddocker_name" || { ddnsto_docker_error 'empty or unsafe device name'; return 2; }
    if [ -z "$ddocker_network" ]; then
        ddocker_network=$(ddnsto_docker_prompt_field 'Docker network [bridge/host]: ') || return 2
    fi
    case "$ddocker_network" in bridge|host) ;; *) ddnsto_docker_error 'network must be bridge or host'; return 2 ;; esac
}

ddnsto_docker_private_file() {
    [ -f "$1" ] && [ ! -L "$1" ] && [ "$(stat -c '%u:%a:%h' "$1")" = "$(id -u):600:1" ]
}

ddnsto_docker_load() {
    [ -d "$ddocker_dir" ] && [ "$(stat -c '%u:%a' "$ddocker_dir")" = "$(id -u):700" ] || return 2
    for ddocker_file in container.env endpoint network image-id container-id; do
        ddnsto_docker_private_file "$ddocker_dir/$ddocker_file" || return 2
    done
    [ -d "$ddocker_dir/identity" ] && [ ! -L "$ddocker_dir/identity" ] || return 2
    [ "$(stat -c '%u:%a' "$ddocker_dir/identity")" = "$(id -u):700" ] || return 2
    [ "$(cat "$ddocker_dir/endpoint")" = "$ddocker_endpoint" ] || return 2
    ddocker_network=$(cat "$ddocker_dir/network")
    case "$ddocker_network" in bridge|host) ;; *) return 2 ;; esac
    ddocker_image_id=$(cat "$ddocker_dir/image-id")
    case "$ddocker_image_id" in sha256:*) ;; *) return 2 ;; esac
    [ "${#ddocker_image_id}" = 71 ] || return 2
    case "${ddocker_image_id#sha256:}" in *[!a-f0-9]*) return 2 ;; esac
    # Parse data, never source the env file. Reject extra keys and line changes.
    ddocker_token= ddocker_name=
    while IFS= read -r ddocker_line; do
        case "$ddocker_line" in
            TOKEN=*) [ -z "$ddocker_token" ] || return 2; ddocker_token=${ddocker_line#TOKEN=} ;;
            DEVICE_NAME=*) [ -z "$ddocker_name" ] || return 2; ddocker_name=${ddocker_line#DEVICE_NAME=} ;;
            *) return 2 ;;
        esac
    done < "$ddocker_dir/container.env"
    ddnsto_docker_safe_value "$ddocker_token" && ddnsto_docker_safe_value "$ddocker_name" || return 2
    printf 'TOKEN=%s\nDEVICE_NAME=%s\n' "$ddocker_token" "$ddocker_name" | cmp -s - "$ddocker_dir/container.env" || return 2
    ddocker_recorded_id=$(cat "$ddocker_dir/container-id")
    [ "$ddocker_recorded_id" = "$ddocker_id" ] || return 2
}

ddnsto_docker_expected() {
    printf '%s\n' "image=$ddocker_image" "imageid=$ddocker_image_id" \
        'name=/ddnsto-managed' "network=$ddocker_network" "attached_network=$ddocker_network" 'restart=unless-stopped' \
        'user=' 'privileged=false' 'cmd=["/usr/bin/ddnsto-monitor.sh"]' 'entrypoint=null' \
        'readonly=false' 'pid=' 'ipc=private' 'caps=0|0' 'security=0' 'devices=0' 'ports=0' \
        'groups=0' 'volumesfrom=0' 'device_requests=0' 'network_links=0' \
        "mount=bind|$ddocker_dir/identity|/ddnsto-config|true|rprivate" \
        'env=PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin' \
        'env=TZ=Asia/Shanghai' 'env=LOG_LEVEL=2' "env=TOKEN=$ddocker_token" \
        "env=DEVICE_NAME=$ddocker_name" 'label=io.ddnsto.installer=docker-candidate-v1' \
        "label=io.ddnsto.state=$ddocker_dir" 'label=maintainer=Janson <janson@linkease.com>'
}

ddnsto_docker_owned() {
    # Compare the complete allowlisted env/labels/mounts and execution settings.
    # Never echo inspect output: it contains credentials.
    ddocker_actual=$(ddnsto_docker_cli inspect --format 'image={{.Config.Image}}
imageid={{.Image}}
name={{.Name}}
network={{.HostConfig.NetworkMode}}
{{range $k,$v := .NetworkSettings.Networks}}attached_network={{$k}}
{{end}}restart={{.HostConfig.RestartPolicy.Name}}
user={{.Config.User}}
privileged={{.HostConfig.Privileged}}
cmd={{json .Config.Cmd}}
entrypoint={{json .Config.Entrypoint}}
readonly={{.HostConfig.ReadonlyRootfs}}
pid={{.HostConfig.PidMode}}
ipc={{.HostConfig.IpcMode}}
caps={{len .HostConfig.CapAdd}}|{{len .HostConfig.CapDrop}}
security={{len .HostConfig.SecurityOpt}}
devices={{len .HostConfig.Devices}}
ports={{len .HostConfig.PortBindings}}
groups={{len .HostConfig.GroupAdd}}
volumesfrom={{len .HostConfig.VolumesFrom}}
device_requests={{len .HostConfig.DeviceRequests}}
network_links={{len .HostConfig.Links}}
{{range .Mounts}}mount={{.Type}}|{{.Source}}|{{.Destination}}|{{.RW}}|{{.Propagation}}
{{end}}{{range .Config.Env}}env={{.}}
{{end}}{{range $k,$v := .Config.Labels}}label={{$k}}={{$v}}
{{end}}' "$ddocker_id" 2>/dev/null) || return 2
    ddocker_actual=$(printf '%s\n' "$ddocker_actual" | LC_ALL=C sort)
    ddocker_expected=$(ddnsto_docker_expected | LC_ALL=C sort)
    [ "$ddocker_actual" = "$ddocker_expected" ] || {
        ddnsto_docker_error 'container ownership/configuration mismatch; no changes made'; return 2;
    }
}

ddnsto_docker_report() {
    ddocker_running=$(ddnsto_docker_cli inspect --format '{{.State.Running}}' "$ddocker_id" 2>/dev/null) || return 2
    case "$ddocker_running" in true|false) ;; *) return 2 ;; esac
    printf 'operation=%s container_running=%s client_process=unverified cloud_status=unverified identity_persistence=unverified\n' "$1" "$ddocker_running"
}

ddnsto_docker_lifecycle() (
    # Disable tracing before reading private state or resolving Token arguments.
    set +x
    umask 077
    ACTION=${ACTION:-install}
    case "$ACTION" in install|update|status|start|stop|restart|uninstall|repair) ;; *) ddnsto_docker_error 'unsupported Docker action'; exit 2 ;; esac
    if [ "$ACTION" != status ] && [ "$(id -u)" != 0 ]; then
        ddnsto_docker_error 'Docker write actions require a root shell: run sudo -i, then rerun the installer in that shell. Elevating only the operation lock is insufficient.'
        exit 2
    fi
    ddnsto_docker_discover || exit $?
    [ -z "${DEVICE_IDX:-}${PUID:-}${PGID:-}${SUPPLIER_CODE:-}${FORCE_VERSION:-}" ] && [ "${VERIFY_STATUS:-0}" = 0 ] || {
        ddnsto_docker_error 'unsupported Docker fields'; exit 2;
    }
    for ddocker_native in "${DDNSTO_BIN_PATH:-/usr/local/bin/ddnsto}" "${DDNSTO_LINUX_CONFIG_DIR:-/etc/ddnsto}"; do
        [ ! -e "$ddocker_native" ] && [ ! -L "$ddocker_native" ] || { ddnsto_docker_error 'native installation conflict'; exit 2; }
    done
    # Query success is mandatory: an inaccessible engine is never an empty host.
    ddocker_id=$(ddnsto_docker_cli ps -a --no-trunc --filter 'name=^/ddnsto-managed$' --format '{{.ID}}' 2>/dev/null) || exit 2
    ddocker_labeled=$(ddnsto_docker_cli ps -a --no-trunc --filter 'label=io.ddnsto.installer=docker-candidate-v1' --format '{{.ID}}' 2>/dev/null) || exit 2
    [ "$ddocker_labeled" = "$ddocker_id" ] || { ddnsto_docker_error 'conflicting or renamed managed container'; exit 2; }
    if [ -n "$ddocker_id" ]; then
        case "$ddocker_id" in *[!a-f0-9]*) exit 2 ;; esac
        [ "${#ddocker_id}" = 64 ] || exit 2
        [ -z "${TOKEN:-}${TOKEN_FILE:-}${DEVICE_NAME:-}${NETWORK:-}${DDNSTO_DOCKER_NETWORK:-}" ] || {
            ddnsto_docker_error 'existing installation preserves credentials and networking'; exit 2;
        }
        ddnsto_docker_load && ddnsto_docker_owned || exit 2
        case "$ACTION" in
            install|update)
                printf '%s\n' 'operation=none installation=existing version=4.2.6 cloud_status=unverified' \
                    'identity_persistence=unverified replacement_update=blocked'
                exit 0 ;;
            status) ddnsto_docker_report status; exit $? ;;
            uninstall)
                ddnsto_docker_cli stop "$ddocker_id" >/dev/null 2>&1 || exit 13
                ddocker_running=$(ddnsto_docker_cli inspect --format '{{.State.Running}}' "$ddocker_id" 2>/dev/null) || exit 13
                [ "$ddocker_running" = false ] || exit 13
                ddnsto_docker_cli rm "$ddocker_id" >/dev/null 2>&1 || exit 13
                printf '%s\n' 'operation=uninstall state=retained cloud_status=unverified reinstall=blocked-identity-unverified'
                exit 0 ;;
            repair) ddocker_command=start ;;
            *) ddocker_command=$ACTION ;;
        esac
        ddnsto_docker_cli "$ddocker_command" "$ddocker_id" >/dev/null 2>&1 || { ddnsto_docker_error 'container operation failed; retained state'; exit 13; }
        ddnsto_docker_report "$ACTION" || exit $?
        if [ "$ACTION" = stop ]; then [ "$ddocker_running" = false ] || exit 13
        else [ "$ddocker_running" = true ] || exit 13; fi
        exit 0
    fi
    [ ! -e "$ddocker_dir" ] || { ddnsto_docker_error 'retained/incomplete state: recreation blocked until identity persistence is verified'; exit 2; }
    [ "$ACTION" = install ] || { ddnsto_docker_error 'no managed container'; exit 2; }
    # Only this proven-fresh branch may collect interactive inputs.
    ddnsto_docker_fresh_inputs || exit $?
    ddnsto_docker_cli pull --platform linux/amd64 "$ddocker_image" >/dev/null 2>&1 || { ddnsto_docker_error 'pinned image pull failed'; exit 11; }
    ddocker_image_id=$(ddnsto_docker_cli image inspect --format '{{.Id}}' "$ddocker_image" 2>/dev/null) || exit 11
    case "$ddocker_image_id" in sha256:*) ;; *) exit 11 ;; esac
    [ "${#ddocker_image_id}" = 71 ] || exit 11
    case "${ddocker_image_id#sha256:}" in *[!a-f0-9]*) exit 11 ;; esac
    # Atomic exclusive directory creation. A partial transaction is deliberately
    # retained and refused on rerun; never guess whether engine creation succeeded.
    mkdir -m 700 "$ddocker_dir" || exit 2
    mkdir -m 700 "$ddocker_dir/identity" || exit 2
    printf 'TOKEN=%s\nDEVICE_NAME=%s\n' "$ddocker_token" "$ddocker_name" > "$ddocker_dir/container.env" || exit 2
    printf '%s\n' "$ddocker_endpoint" > "$ddocker_dir/endpoint" || exit 2
    printf '%s\n' "$ddocker_network" > "$ddocker_dir/network" || exit 2
    printf '%s\n' "$ddocker_image_id" > "$ddocker_dir/image-id" || exit 2
    ddocker_id=$(ddnsto_docker_cli create --name ddnsto-managed --platform linux/amd64 \
        --network "$ddocker_network" --restart unless-stopped \
        --label io.ddnsto.installer=docker-candidate-v1 --label "io.ddnsto.state=$ddocker_dir" \
        --env-file "$ddocker_dir/container.env" \
        --mount "type=bind,src=$ddocker_dir/identity,dst=/ddnsto-config" "$ddocker_image" 2>/dev/null) || {
        ddnsto_docker_error 'container creation failed; private state retained'; exit 13;
    }
    case "$ddocker_id" in ''|*[!a-f0-9]*) exit 13 ;; esac
    [ "${#ddocker_id}" = 64 ] || exit 13
    printf '%s\n' "$ddocker_id" > "$ddocker_dir/container-id" || exit 13
    ddnsto_docker_owned || exit 2
    ddnsto_docker_cli start "$ddocker_id" >/dev/null 2>&1 || { ddnsto_docker_error 'start failed; container/state retained for explicit repair'; exit 13; }
    ddnsto_docker_report install || exit $?
    [ "$ddocker_running" = true ] || exit 13
)

# Only offer Docker for a fresh generic Linux host and a verified local engine.
ddnsto_method_interactive() { [ -t 0 ]; }

ddnsto_choose_method() (
    exec 3<>/dev/tty || exit 2
    printf '%s\n' 'A local Linux amd64 Docker engine is available.' \
        '0) Native installation (default)' \
        '1) Experimental Docker: identity persistence and replacement upgrades are NOT accepted yet.' >&3
    printf 'Installation method [0]: ' >&3
    IFS= read -r method_choice <&3 || method_choice=
    case "$method_choice" in ''|0) printf native ;; 1) printf docker ;; *) exit 2 ;; esac
)

ddnsto_offer_install_method() {
    [ "$detected_platform" = linux ] || return 0
    [ "$REQUESTED_METHOD" != docker ] || return 0
    docker_state=${DDNSTO_DOCKER_STATE_DIR:-/etc/ddnsto-docker}
    if [ -e "$docker_state" ] || [ -L "$docker_state" ]; then
        ddnsto_error 'Docker state exists; use --method docker explicitly. Native/container migration is not supported.'
        return 2
    fi
    [ "$REQUESTED_METHOD" = auto ] && [ "$ACTION" = install ] || return 0
    ddnsto_method_interactive || return 0
    for native_path in "${DDNSTO_BIN_PATH:-/usr/local/bin/ddnsto}" "${DDNSTO_LINUX_CONFIG_DIR:-/etc/ddnsto}"; do
        [ ! -e "$native_path" ] && [ ! -L "$native_path" ] || return 0
    done
    (REQUESTED_METHOD=docker; ddnsto_docker_discover >/dev/null 2>&1) || return 0
    method_choice=$(ddnsto_choose_method) || { ddnsto_error 'invalid method selection'; return 2; }
    case "$method_choice" in native) ;; docker) REQUESTED_METHOD=docker ;; *) return 2 ;; esac
}

#!/bin/sh
# Generated from templates/synology-download.sh.in and platform-releases.json; edit those sources, then run scripts/build-entrypoints.py.
# Shared SPK selection; manual downloads and automatic DSM adapter use one pin.
ddnsto_synology_select() {
    synology_error() { printf 'DDNSTO: %s\n' "$1" >&2; }
    version_file=${DDNSTO_DSM_VERSION_FILE:-/etc.defaults/VERSION}
    [ -f "$version_file" ] && [ -r "$version_file" ] || {
        synology_error 'cannot read DSM VERSION'; return 2;
    }
    # Read data only. Do not source vendor VERSION or evaluate its contents.
    # Extract every occurrence so duplicate/ambiguous keys fail validation.
    # Count first: command substitution strips trailing empty lines.
    [ "$(grep -c '^[[:space:]]*majorversion[[:space:]]*=' "$version_file")" = 1 ] &&
        [ "$(grep -c '^[[:space:]]*buildnumber[[:space:]]*=' "$version_file")" = 1 ] || {
        synology_error 'DSM VERSION requires exactly one majorversion and buildnumber'; return 2;
    }
    major=$(sed -n '/^[[:space:]]*majorversion[[:space:]]*=/ {
        s/^[[:space:]]*majorversion[[:space:]]*=[[:space:]]*//
        s/[[:space:]]*$//
        s/^"\(.*\)"$/\1/
        p
    }' "$version_file") || return 2
    build=$(sed -n '/^[[:space:]]*buildnumber[[:space:]]*=/ {
        s/^[[:space:]]*buildnumber[[:space:]]*=[[:space:]]*//
        s/[[:space:]]*$//
        s/^"\(.*\)"$/\1/
        p
    }' "$version_file") || return 2
    case "$major" in 6|7) ;; *) synology_error 'unsupported or ambiguous DSM major version'; return 2 ;; esac
    case "$build" in ''|*[!0-9]*) synology_error 'invalid or ambiguous DSM build number'; return 2 ;; esac
    [ "${#build}" -le 9 ] || { synology_error 'invalid DSM build number'; return 2; }
    case "$major" in 6) minimum=5940 ;; 7) minimum=41890 ;; esac
    [ "$build" -ge "$minimum" ] || { synology_error 'DSM build is below the supported minimum'; return 2; }
    arch=$(uname -m) || return 2
    case "$arch" in
        x86_64) family=x86 ;;
        armv7|armv7l) family=arm ;;
        aarch64)
            # This model has a real ARM32 package canary; do not infer support
            # for every ARM64 DSM kernel from the SPK architecture list.
            model=$(cat "${DDNSTO_DSM_MODEL_FILE:-/proc/sys/kernel/syno_hw_version}" 2>/dev/null) || return 2
            [ "$major:$model" = 7:DS220j ] || { synology_error 'ARM64 model compatibility is unverified'; return 2; }
            family=arm ;;
        *) synology_error 'Synology SPK supports only x86_64 and armv7'; return 2 ;;
    esac
    case "$family:$major" in
        arm:6) digest=394600fead1a8a77fc6a90f402f185cb4a5dd6dc947c0c7ddfc7dbca5ac96e1c ;;
        arm:7) digest=95a4700e9b97392918ba191ebad1887559789aeb4f00936272aa9241aadd970d ;;
        x86:6) digest=7499c2ca7be79ee7d28e5d820b9594c8dea65a816d8598ac19beb0e145d17714 ;;
        x86:7) digest=40522b3df3a042ef694ae4710606a6bdd78cfae30cb411fd7a1967c0c3ea85f0 ;;
    esac
    filename="ddnsto_${family}-dsm${major}.spk"
    relative="synology/4.2.9-7/$filename"
}

# Source-only Synology SPK download/manual-handoff helper.
# Downloads and digest verification belong to the caller's ddnsto_download.
ddnsto_synology_download() (
    umask 077
    synology_error() { printf 'DDNSTO: %s\n' "$1" >&2; }
    case "${ACTION:-install}" in
        install|download) ;;
        *) synology_error 'Synology supports only download or manual install handoff'; exit 2 ;;
    esac
    if [ -n "${TOKEN:-}${TOKEN_FILE:-}${FORCE_VERSION:-}" ] ||
        [ "${VERIFY_STATUS:-0}" != 0 ]; then
        synology_error 'Synology download does not accept credentials or installation flags; configure the package in DSM'
        exit 2
    fi
    case "${REQUESTED_METHOD:-auto}" in
        auto|native) ;;
        *) synology_error 'Synology download supports only auto or native method'; exit 2 ;;
    esac
    case "${PLAN_ONLY:-0}" in 0|1) ;; *) synology_error 'invalid plan flag'; exit 2 ;; esac

    ddnsto_synology_select || exit $?
    handoff() {
        printf '%s\n' 'platform=synology' 'package_version=4.2.9-7' \
            "dsm_major=$major" "dsm_build=$build" "arch=$arch" \
            'installation_performed=false' 'installation_status=manual-required' \
            'Open DSM Package Center > Manual Install and import the downloaded SPK.' \
            'Identity migration: back up existing Token/configuration and device identity before upgrading or migrating; follow the package migration instructions and verify the device identity afterward. No identity migration is performed by this helper.'
    }
    if [ "${PLAN_ONLY:-0}" = 1 ]; then
        printf '%s\n' 'operation=plan' 'download_performed=false' "package_relative=$relative" "package_sha256=$digest"
        handoff
        exit 0
    fi
    OUTPUT_DIR=${OUTPUT_DIR:-$PWD/ddnsto-downloads}
    # Prefix relative paths to avoid interpreting a leading '-' as an option.
    case "$OUTPUT_DIR" in /*) output=$OUTPUT_DIR ;; *) output="./$OUTPUT_DIR" ;; esac
    [ ! -L "$output" ] || { synology_error 'output directory must not be a symlink'; exit 2; }
    mkdir -p "$output" || exit 2
    output=$(cd "$output" && pwd -P) || exit 2
    work=$(mktemp -d "$output/ddnsto-synology.XXXXXX") || exit 2
    keep=0
    cleanup_synology() {
        code=$?
        trap - EXIT HUP INT TERM
        if [ "$keep" = 0 ]; then
            # Only our private staging file; never remove an existing package
            # or recursively delete the caller's output directory.
            rm -f "$work/$filename.part"
            rmdir "$work" 2>/dev/null || true
        fi
        exit "$code"
    }
    trap cleanup_synology EXIT
    trap 'exit 129' HUP
    trap 'exit 130' INT
    trap 'exit 143' TERM
    ddnsto_download "$relative" "$work/$filename.part" "$digest" || exit "$?"
    [ -f "$work/$filename.part" ] && [ -s "$work/$filename.part" ] && [ ! -L "$work/$filename.part" ] || {
        synology_error 'verified download did not produce a regular nonempty SPK'; exit 11;
    }
    mv "$work/$filename.part" "$work/$filename" || exit 2
    keep=1
    printf '%s\n' 'operation=download' 'download_performed=true' "package_path=$work/$filename" "package_sha256=$digest"
    handoff
    [ "${ACTION:-install}" = download ] || exit 20
)

# Non-service adapters still use the published native downloader. They never
# enter the Linux system-service installer on a NAS or a Docker-selected path.
ddnsto_synology_entry() (
    if [ "${PLAN_ONLY:-0}" = 1 ]; then ddnsto_synology_download "$@"; exit $?; fi
    if [ "${ZSETUP_INSTALLER_MODE:-0}" != 1 ]; then
        ZSETUP_BIN=$(bootstrap_zsetup_path) || exit $?
    fi
    ZSETUP_SOURCE_BASES=${ZSETUP_SOURCE_BASES:-$DIRECT_PRIMARY_BASES}
    ZSETUP_SOURCE_FALLBACK=${ZSETUP_SOURCE_FALLBACK-$DIRECT_FALLBACK_BASE}
    ddnsto_download() (
        relative=$1; output=$2; digest=$3
        set -- "$ZSETUP_BIN" download -o "$output" --sha256 "$digest" \
            --max-bytes 33554432 --min-free-bytes 8388608
        [ -z "${ZSETUP_CA_FILE:-}" ] || set -- "$@" --ca-file "$ZSETUP_CA_FILE"
        for base in $ZSETUP_SOURCE_BASES; do set -- "$@" "${base%/}/ddnsto/$relative"; done
        [ -z "$ZSETUP_SOURCE_FALLBACK" ] || set -- "$@" --fallback-url "${ZSETUP_SOURCE_FALLBACK%/}/ddnsto/$relative"
        # The private download owner joins its child before caller cleanup.
        native_child=
        trap '[ -z "$native_child" ] || { kill -TERM "$native_child" 2>/dev/null || true; wait "$native_child" 2>/dev/null || true; }' EXIT
        trap 'exit 129' HUP
        trap 'exit 130' INT
        trap 'exit 143' TERM
        "$@" &
        native_child=$!
        result=0; wait "$native_child" || result=$?
        native_child=
        exit "$result"
    )
    ddnsto_synology_download "$@"
)

ddnsto_docker_locked() (
    ddnsto_machine_locked ddnsto_docker_lifecycle
)

ddnsto_machine_locked() (
    [ "$(id -u)" = 0 ] || { printf '%s\n' 'DDNSTO: changes require an explicit root shell' >&2; exit 2; }
    # The same root-owned lease is used by native package/service adapters.
    ddnsto_bootstrap_safe_ancestors /etc || exit 12
    for directory in /etc/zsetup /etc/zsetup/install-locks; do
        [ -e "$directory" ] || mkdir -m 755 "$directory" || exit 12
        ddnsto_bootstrap_safe_ancestors "$directory" || exit 12
    done
    docker_lock=/etc/zsetup/install-locks/ddnsto
    mkdir -m 700 "$docker_lock" 2>/dev/null || { printf '%s\n' 'DDNSTO: another installation or recovery lease exists' >&2; exit 16; }
    trap 'result=$?; trap - EXIT HUP INT TERM; rmdir "$docker_lock" || result=16; exit "$result"' EXIT
    trap 'exit 129' HUP
    trap 'exit 130' INT
    trap 'exit 143' TERM
    ( "$@" )
)

# Sourced/embedded by main. Caller validates platform/arguments, checks root and
# holds the shared machine lock. This function returns, never exits its caller.
# Inputs: ACTION, TOKEN, package_manager, binary, config, service_path.
# No downloader, package file synthesis, or implicit install/migration here.
# Returns 2 on preflight/config errors, 13 on service failure, 14 when recovery
# needs the retained backup, 15 on incomplete/unverifiable removal; package
# removal failures retain their exit code. Signal exits: 129/130/143.
# Public entries: ddnsto_openwrt_lifecycle and the retained-config wrapper below.
# No marker schema is assumed: lifecycle requires package metadata. Main must
# not treat retained config as an installed native client.
ddnsto_ow_error() { printf 'DDNSTO OpenWrt: %s\n' "$*" >&2; }

ddnsto_ow_safe_path() (
    case "$1" in /*) ;; *) return 1 ;; esac
    case "$1" in /|*/|*//*|*/../*|*/./*|*/..|*/.|*[!a-zA-Z0-9_./-]*) return 1 ;; esac
    ow_path=$1
    while [ "$ow_path" != / ] && [ -n "$ow_path" ]; do
        [ ! -L "$ow_path" ] || return 1
        ow_path=${ow_path%/*}
    done
)

# Read-only state check used by the OpenWrt existing-install policy. Marker
# binds platform/package manager AND all managed paths; it contains no token.
# Root-owned production config directory is the trust boundary, not a basename.
ddnsto_openwrt_retained_state_valid() (
    binary=${DDNSTO_OPENWRT_BIN_PATH:-/usr/sbin/ddnstod}
    config=${DDNSTO_CONFIG_PATH:-/etc/config/ddnsto}
    service_path=${DDNSTO_SERVICE_PATH:-/etc/init.d/ddnsto}
    ow_marker=${config%/*}/.uninstalled-openwrt-v1
    case "${package_manager:-}" in opkg|apk) ;; *) return 1 ;; esac
    for ow_file in "$binary" "$config" "$service_path" "$ow_marker"; do
        ddnsto_ow_safe_path "$ow_file" || return 1
    done
    [ -f "$config" ] && [ -f "$ow_marker" ] || return 1
    ow_expected=$(printf 'ddnsto-openwrt-retained-v1\n%s\n%s\n%s\n%s\n' "$package_manager" "$binary" "$config" "$service_path")
    ow_actual=$(cat "$ow_marker") || return 1
    [ "$ow_expected" = "$ow_actual" ]
)

# Metadata contracts, not basename guesses. opkg search uses fnmatch, hence
# safe_path excludes glob characters. print_pkg emits NAME - VERSION [- DESC].
# https://github.com/openwrt/opkg-lede/blob/master/libopkg/opkg_cmd.c
# APK quiet --who-owns emits exact dependency names (not name-version strings).
# https://github.com/alpinelinux/apk-tools/blob/v2.14.4/src/app_info.c
# https://github.com/alpinelinux/apk-tools/blob/v3.0.0/src/app_info.c
# Unknown CLI output/firmware variants fail closed; these are not integrity
# checks of installed bytes and do not certify third-party package hooks.
ddnsto_ow_owned() (
    if [ "$package_manager" = opkg ]; then
        ow_owner=$(opkg search "$1" 2>/dev/null) || return 1
        case "$ow_owner" in *'
'*) return 1 ;; esac
        case "$ow_owner" in
            'ddnsto - '?*) return 0 ;;
            '') ;; # Retained conffiles may be absent from opkg's file list.
            *) return 1 ;;
        esac
        [ "$1" = "${config:-/etc/config/ddnsto}" ] || return 1
        ow_status=$(opkg status ddnsto 2>/dev/null) || return 1
        printf '%s\n' "$ow_status" | LC_ALL=C awk -v target="$1" '
            /^Package:/ { packages++; if ($0 != "Package: ddnsto") bad=1 }
            /^Status:/ {
                statuses++
                if (NF!=4 || $4!="installed") bad=1
            }
            /^Conffiles:$/ { sections++; in_config=1; next }
            /^[^ \t]/ { in_config=0 }
            in_config && $1==target {
                matches++
                if (NF!=2 || $2 ~ /[^0-9a-f]/ || (length($2)!=32 && length($2)!=64)) bad=1
            }
            END { exit !(packages==1 && statuses==1 && sections==1 && matches==1 && !bad) }
        '
    else
        ow_owner=$(apk -q info --who-owns "$1" 2>/dev/null) || return 1
        [ "$ow_owner" = ddnsto ]
    fi
)

ddnsto_ow_packages() (
    if [ "$package_manager" = opkg ]; then
        ow_listing=$(opkg list-installed 2>/dev/null) || return 1
        printf '%s\n' "$ow_listing" | while read -r ow_name ow_dash ow_version ow_rest; do
            [ -n "$ow_name" ] || continue
            [ "$ow_dash" = - ] && [ -n "$ow_version" ] || exit 1
            case "$ow_name" in *[!a-zA-Z0-9+_.-]*) exit 1 ;; esac
            printf '%s\n' "$ow_name"
        done
    else
        ow_listing=$(apk info 2>/dev/null) || return 1
        printf '%s\n' "$ow_listing" | while IFS= read -r ow_name; do
            [ -n "$ow_name" ] || continue
            case "$ow_name" in *[!a-zA-Z0-9+_.-]*) exit 1 ;; esac
            printf '%s\n' "$ow_name"
        done
    fi
)

ddnsto_ow_has_package() {
    printf '%s\n' "$ow_packages" | grep -Fqx "$1"
}

ddnsto_ow_restore() {
    ddnsto_ow_safe_path "$config" &&
        { [ ! -e "$config" ] || [ -f "$config" ]; } || return 1
    cp -p "$ow_work/original" "$ow_work/restore" &&
        mv -f "$ow_work/restore" "$config"
}

ddnsto_ow_finish() {
    ow_rc=$?
    trap - 0 HUP INT TERM
    if [ "$ow_dirty" = 1 ]; then
        if ! ddnsto_ow_restore; then
            ddnsto_ow_error "configuration restore failed; backup retained at $ow_work/original"
            exit 14
        fi
        ddnsto_ow_error 'operation failed; configuration restored; service state requires inspection'
    elif [ "$ow_rc" != 0 ]; then
        ddnsto_ow_error 'operation failed; original configuration preserved'
    fi
    rm -f "$ow_work/original" "$ow_work/restore" "$ow_work/marker" "$ow_work/config/ddnsto" "$ow_work/delta/ddnsto"
    rmdir "$ow_work/config" "$ow_work/delta" "$ow_work" 2>/dev/null
    exit "$ow_rc"
}

# Main-only integration seam for reinstall of previously retained configuration.
# Caller holds the machine lock, has validated retained ownership/platform/root,
# and supplies its existing pinned-package install callback. Callback MUST NOT
# explicitly start services or overwrite this wrapper's private backup. Pinned
# package hooks may call start: all checked Standard/Lite IPK/APK init scripts
# gate procd startup on enabled=1, and shipped defaults have enabled=0. Disable
# UCI before hooks, stop the old service, restore only after all hooks complete.
# New product pins must revalidate this init/default-config contract. Runs in a
# subshell, so exports/variables/traps do not propagate back. Output is suppressed
# because package hooks can print credentials. No implicit downloads here.
# Restore completes before return, including callback failure. On return 0 main
# may invoke ACTION=repair with TOKEN empty to enable/start the restored config.
# Wrapper emits no operation-success record. Main owns the full reinstall result.
ddnsto_openwrt_with_retained_config() (
    set +x
    set +e
    umask 077
    [ "$#" -gt 0 ] || { ddnsto_ow_error 'package-only reinstall callback required'; return 2; }
    ddnsto_ow_safe_path "$config" && [ -f "$config" ] && [ "${config##*/}" = ddnsto ] || {
        ddnsto_ow_error 'safe retained UCI configuration required'; return 2
    }
    ow_pending=$(uci -c "${config%/*}" -q changes ddnsto 2>/dev/null) && [ -z "$ow_pending" ] || {
        ddnsto_ow_error 'pending UCI changes or unreadable configuration'; return 2
    }
    for ow_file in "$binary" "$service_path"; do
        ddnsto_ow_safe_path "$ow_file" || return 2
        if [ -e "$ow_file" ]; then
            [ -f "$ow_file" ] && [ -x "$ow_file" ] && ddnsto_ow_owned "$ow_file" || {
                ddnsto_ow_error 'existing program/service is not package owned'; return 2
            }
        fi
    done
    ow_work=$(mktemp -d "${config%/*}/.ddnsto-lifecycle.XXXXXX") || return 2
    ow_dirty=0
    trap ddnsto_ow_finish 0
    trap 'exit 129' HUP
    trap 'exit 130' INT
    trap 'exit 143' TERM
    mkdir "$ow_work/config" "$ow_work/delta" || return 2
    cp -p "$config" "$ow_work/original" || return 2
    cp -p "$config" "$ow_work/config/ddnsto" || return 2
    ow_section=$(uci -c "$ow_work/config" -t "$ow_work/delta" -q get 'ddnsto.@ddnsto[0]' 2>/dev/null)
    [ "$ow_section" = ddnsto ] && ! uci -c "$ow_work/config" -t "$ow_work/delta" -q get 'ddnsto.@ddnsto[1]' >/dev/null 2>&1 || {
        ddnsto_ow_error 'exactly one ddnsto UCI section required before package hooks'; return 2
    }
    uci -c "$ow_work/config" -t "$ow_work/delta" -q set 'ddnsto.@ddnsto[0].enabled=0' >/dev/null 2>&1 &&
        uci -c "$ow_work/config" -t "$ow_work/delta" -q commit ddnsto >/dev/null 2>&1 || return 2
    ow_dirty=1
    mv -f "$ow_work/config/ddnsto" "$config" || return 2
    if [ -f "$service_path" ]; then
        "$service_path" stop >/dev/null 2>&1 && ddnsto_ow_wait_service stopped || {
            ddnsto_ow_error 'could not stop existing client; package changes not attempted'; return 13
        }
    fi
    ow_callback_rc=0
    ( "$@" ) >/dev/null 2>&1 || ow_callback_rc=$?
    if ! ddnsto_ow_restore; then
        ddnsto_ow_error 'reinstall may be partial; configuration restore failed'; return 14
    fi
    ow_dirty=0
    if [ "$ow_callback_rc" != 0 ]; then
        ddnsto_ow_error 'reinstall callback failed; packages may be partial; configuration retained'
    fi
    return "$ow_callback_rc"
)

ddnsto_ow_wait_service() {
    ow_attempt=0
    while :; do
        ow_status=0
        "$service_path" status >/dev/null 2>&1 || ow_status=$?
        case "$1:$ow_status" in running:0|stopped:1|stopped:3) return 0 ;; esac
        case "$ow_status" in 0|1|3) ;; *) return 13 ;; esac
        ow_attempt=$((ow_attempt + 1))
        [ "$ow_attempt" -lt 10 ] || return 13
        sleep 1
    done
}

# Resume only after the original UCI bytes have been restored. Disabled installs
# stay disabled; this does not rewrite Token, enabled, index or identity fields.
ddnsto_openwrt_resume_config() (
    set +x
    set +e
    for ow_file in "$binary" "$config" "$service_path"; do
        ddnsto_ow_safe_path "$ow_file" && [ -f "$ow_file" ] && ddnsto_ow_owned "$ow_file" || {
            ddnsto_ow_error 'package installation incomplete; configuration retained'; return 15
        }
    done
    ow_enabled=$(uci -c "${config%/*}" -q get 'ddnsto.@ddnsto[0].enabled' 2>/dev/null) || ow_enabled=0
    case "$ow_enabled" in
        1|on|true|yes|enabled)
            "$service_path" enable >/dev/null 2>&1 && "$service_path" restart >/dev/null 2>&1 &&
                ddnsto_ow_wait_service running || { ddnsto_ow_error 'packages installed; service restart failed; configuration retained'; return 13; }
            ;;
        *)
            "$service_path" disable >/dev/null 2>&1 && "$service_path" stop >/dev/null 2>&1 &&
                ddnsto_ow_wait_service stopped || { ddnsto_ow_error 'packages installed; service stop failed; configuration retained'; return 13; }
            ;;
    esac
)

ddnsto_ow_uninstall() {
    # Client internal/identity/openwrt_uci.go stores index/router_id/mode/UUID
    # in /etc/config/ddnsto. Native /etc/ddnsto state is never deleted here.
    # Package Makefile declares this conffile. Its postinst runs uci-defaults;
    # OpenWrt lib/functions.sh default_prerm disables/stops package init files.
    # Read-only archive inspection (2026-10-21) matched product-pins.sh:
    # standard/4.2.6 x86_64 IPK a7d868da... and APK 470e4ea4... both invoke
    # default_prerm; Lite 4.2.2 and LuCI/language IPKs do likewise. APK's ADB
    # metadata also declares /etc/config/ddnsto. These hooks do not remove
    # additional identity files. This is not validation of every vendor build.
    # Snapshot BEFORE any service/package hooks, restore AFTER all hooks even
    # if removal fails. No --force, autoremove, purge or recursive file deletion.
    set --
    for ow_package in app-meta-ddnsto luci-i18n-ddnsto-zh-cn luci-app-ddnsto ddnsto; do
        if ddnsto_ow_has_package "$ow_package"; then set -- "$@" "$ow_package"; fi
    done
    ow_dirty=1
    if [ -f "$service_path" ]; then
        "$service_path" disable >/dev/null 2>&1 && "$service_path" stop >/dev/null 2>&1 || {
            ddnsto_ow_error 'service stop/disable failed; packages were not removed'; return 13
        }
    fi
    ow_remove_rc=0
    if [ "$package_manager" = opkg ]; then
        opkg remove "$@" >/dev/null 2>&1 || ow_remove_rc=$?
    else
        apk del "$@" >/dev/null 2>&1 || ow_remove_rc=$?
    fi
    if ! ddnsto_ow_restore; then
        ddnsto_ow_error 'uninstall may be partial; configuration restore failed'; return 14
    fi
    ow_dirty=0
    if [ "$ow_remove_rc" != 0 ]; then
        ddnsto_ow_error 'uninstall failed or partial; configuration retained; inspect package state before retry'
        return "$ow_remove_rc"
    fi
    ow_packages=$(ddnsto_ow_packages) || {
        ddnsto_ow_error 'uninstall may be partial; cannot verify remaining packages'; return 15
    }
    for ow_package do
        if ddnsto_ow_has_package "$ow_package"; then
            ddnsto_ow_error 'uninstall partial; requested package remains installed; configuration retained'; return 15
        fi
    done
    # Publish retained ownership only after verified removal and config restore.
    ddnsto_ow_safe_path "$ow_marker" && { [ ! -e "$ow_marker" ] || [ -f "$ow_marker" ]; } || {
        ddnsto_ow_error 'packages removed; configuration retained; marker destination became unsafe'; return 15
    }
    printf 'ddnsto-openwrt-retained-v1\n%s\n%s\n%s\n%s\n' "$package_manager" "$binary" "$config" "$service_path" > "$ow_work/marker" &&
        mv -f "$ow_work/marker" "$ow_marker" || {
        ddnsto_ow_error 'packages removed and configuration retained, but retained marker write failed'; return 15
    }
    printf 'operation=uninstall config=retained identity=retained cloud_status=unverified\n'
}

ddnsto_openwrt_lifecycle() (
    set +x
    set +e
    umask 077
    export LC_ALL=C
    case "${ACTION:-}" in start|stop|restart|configure|repair|uninstall) ;; *) ddnsto_ow_error 'unsupported lifecycle action'; return 2 ;; esac
    case "${package_manager:-}" in opkg|apk) ;; *) ddnsto_ow_error 'opkg or apk required'; return 2 ;; esac
    [ "${REQUESTED_METHOD:-auto}" != docker ] || { ddnsto_ow_error 'container migration is not supported'; return 2; }
    if [ "$ACTION" = configure ]; then
        case "${TOKEN:-}" in ''|*[!a-zA-Z0-9_-]*) ddnsto_ow_error 'invalid or missing token'; return 2 ;; esac
    elif [ -n "${TOKEN:-}" ]; then
        ddnsto_ow_error 'credentials are only accepted for configure'; return 2
    fi
    ow_marker=${config%/*}/.uninstalled-openwrt-v1
    if [ -e "$ow_marker" ] || [ -L "$ow_marker" ]; then
        ddnsto_openwrt_retained_state_valid || {
            ddnsto_ow_error 'unrecognized or unsafe retained marker'; return 2
        }
    fi
    for ow_file in "$binary" "$config" "$service_path"; do
        ddnsto_ow_safe_path "$ow_file" || {
            ddnsto_ow_error 'unsafe or symlink installation path'; return 2
        }
        if [ "$ACTION" = uninstall ] && [ "$ow_file" != "$config" ] && [ ! -e "$ow_file" ]; then
            continue
        fi
        [ -f "$ow_file" ] || {
            ddnsto_ow_error 'regular files and non-symlink paths required; use explicit update for missing package files'
            return 2
        }
    done
    [ "${config##*/}" = ddnsto ] || { ddnsto_ow_error 'UCI config filename must be ddnsto'; return 2; }
    if [ "$ACTION" != uninstall ]; then
        [ -x "$binary" ] && [ -x "$service_path" ] || {
            ddnsto_ow_error 'valid OpenWrt config and executable package files required'; return 2
        }
    elif [ -e "$service_path" ] && [ ! -x "$service_path" ]; then
        ddnsto_ow_error 'package init script is not executable'; return 2
    fi
    ow_packages=$(ddnsto_ow_packages) && ddnsto_ow_has_package ddnsto || {
        ddnsto_ow_error 'installed ddnsto package metadata unavailable'; return 2
    }
    for ow_file in "$binary" "$config" "$service_path"; do
        ddnsto_ow_owned "$ow_file" || {
            ddnsto_ow_error 'package ownership not verified; external/native/container migration refused'; return 2
        }
    done
    ow_pending=$(uci -c "${config%/*}" -q changes ddnsto 2>/dev/null) && [ -z "$ow_pending" ] || {
        ddnsto_ow_error 'pending UCI changes or unreadable UCI state; commit or revert them first'; return 2
    }
    ow_work=$(mktemp -d "${config%/*}/.ddnsto-lifecycle.XXXXXX") || return 2
    ow_dirty=0
    trap ddnsto_ow_finish 0
    trap 'exit 129' HUP
    trap 'exit 130' INT
    trap 'exit 143' TERM
    mkdir "$ow_work/config" "$ow_work/delta" || return 2
    cp -p "$config" "$ow_work/original" || return 2
    if [ "$ACTION" = uninstall ]; then
        ddnsto_ow_uninstall
        return $?
    fi
    cp -p "$config" "$ow_work/config/ddnsto" || return 2
    ow_section=$(uci -c "$ow_work/config" -t "$ow_work/delta" -q get 'ddnsto.@ddnsto[0]' 2>/dev/null)
    [ "$ow_section" = ddnsto ] && ! uci -c "$ow_work/config" -t "$ow_work/delta" -q get 'ddnsto.@ddnsto[1]' >/dev/null 2>&1 || {
        ddnsto_ow_error 'exactly one ddnsto UCI section required'; return 2
    }
    if [ "$ACTION" = configure ]; then
        uci -c "$ow_work/config" -t "$ow_work/delta" -q set "ddnsto.@ddnsto[0].token=$TOKEN" >/dev/null 2>&1 || return 2
    elif [ "$ACTION" != stop ]; then
        ow_token=$(uci -c "$ow_work/config" -t "$ow_work/delta" -q get 'ddnsto.@ddnsto[0].token' 2>/dev/null)
        [ -n "$ow_token" ] || { ddnsto_ow_error 'existing token required; use configure first'; return 2; }
        unset ow_token
    fi
    ow_enable=1
    [ "$ACTION" != stop ] || ow_enable=0
    uci -c "$ow_work/config" -t "$ow_work/delta" -q set "ddnsto.@ddnsto[0].enabled=$ow_enable" >/dev/null 2>&1 || return 2
    uci -c "$ow_work/config" -t "$ow_work/delta" -q commit ddnsto >/dev/null 2>&1 || return 2
    ow_dirty=1
    mv -f "$ow_work/config/ddnsto" "$config" || return 2
    if [ "$ACTION" = stop ]; then
        "$service_path" disable >/dev/null 2>&1 && "$service_path" stop >/dev/null 2>&1 &&
            ddnsto_ow_wait_service stopped || return 13
        ow_dirty=0
        printf 'operation=stop local_service=stopped cloud_status=unverified\n'
        return 0
    fi
    "$service_path" enable >/dev/null 2>&1 || return 13
    "$service_path" restart >/dev/null 2>&1 || return 13
    ow_attempt=0
    while ! "$service_path" status >/dev/null 2>&1; do
        ow_attempt=$((ow_attempt + 1))
        [ "$ow_attempt" -lt 10 ] || {
            ddnsto_ow_error 'service failed to reach running state'; return 13
        }
        sleep 1
    done
    ow_dirty=0
    printf 'operation=%s local_service=running cloud_status=unverified\n' "$ACTION"
)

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
                'luci-app-ddnsto:luci-app-ddnsto-4.2.8-r2 noarch '*' [installed]'|\
                'luci-i18n-ddnsto-zh-cn:luci-i18n-ddnsto-zh-cn-26.119.35588~d3ed445 noarch '*' [installed]') ;;
                *) return 2 ;;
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

# Companion UI is independent of the running client's version and identity.
ddnsto_luci_dependencies_ready() {
    ow_packages=$(ddnsto_ow_packages) || return 2
    [ "${LUCI_LEGACY:-0}" != 1 ] || ddnsto_ow_has_package block-mount || return 2
    [ "${LUCI_LEGACY:-0}" = 1 ] || ddnsto_ow_has_package luci-lua-runtime || return 2
    [ -s /usr/lib/lua/luci/cbi.lua ]
}

ddnsto_luci_dependency_help() {
    luci_dependencies='luci-lua-runtime'
    [ "${LUCI_LEGACY:-0}" != 1 ] || luci_dependencies='block-mount'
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
    OW_TMP_MODE=0; OW_LOWSPACE=0
    if [ -z "${installer_work_dir:-${ZSETUP_WORK_DIR:-}}" ] &&
        [ "$("$ZSETUP_BIN" storage /tmp get memory_backed 2>/dev/null)" = true ]; then OW_TMP_MODE=1; fi
    case "$package_manager" in opkg) pkg_ext=ipk ;; apk) pkg_ext=apk ;; *) return 2 ;; esac
    ddnsto_luci_select || return $?
    OW_DOWNLOAD_BYTES=0; OW_EXPANDED_BYTES=0
    for luci_budget_path in "$LUCI_APP_PATH" "$LUCI_LANGUAGE_PATH"; do
        [ -n "$luci_budget_path" ] || continue
        if [ "$luci_budget_path" = "$LUCI_APP_PATH" ]; then
            [ "${LUCI_APP_NEEDED:-1}" != 0 ] || continue
        else
            [ "${LUCI_LANGUAGE_NEEDED:-1}" != 0 ] || continue
        fi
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
        OW_DATABASE_BYTES=$(ddnsto_openwrt_database_bytes) || return 12
        OW_REQUIRED_BYTES=$((OW_EXPANDED_BYTES + OW_DATABASE_BYTES + 65536))
        OW_LOWSPACE=1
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
            luci_next='检查包管理器依赖和剩余空间；当前页面包需要可用的 LuCI Lua 运行库；不要卸载客户端'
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

# Default workflow. Platform executors keep their own locks and rollback.
# Logs contain bounded installer events, never raw child output or credentials.
ddnsto_flow_note() {
    [ -n "${DDNSTO_FLOW_DIR:-}" ] || return 0
    case "$1" in checking|installing|installed|starting|started) ;; *) return 2 ;; esac
    printf '%s\n' "$1" > "$DDNSTO_FLOW_DIR/state"
    printf 'stage=%s\n' "$1" >> "$DDNSTO_FLOW_DIR/events.log"
}

ddnsto_flow_error() {
    if [ -n "${DDNSTO_FLOW_DIR:-}" ]; then
        printf '%s\n' "$1" "$2" "$3" > "$DDNSTO_FLOW_DIR/reason"
        printf 'error=%s\n' "$1" >> "$DDNSTO_FLOW_DIR/events.log"
    fi
    if [ "${DDNSTO_FLOW_SUMMARY:-0}" != 1 ]; then
        printf 'DDNSTO [%s]：%s。%s\n' "$1" "$2" "$3" >&2
    fi
    return 2
}

# Strict numeric release triples. Unknown/prerelease versions require review,
# never lexical comparison or a silent downgrade. Bound arithmetic operands.
ddnsto_version_parts() (
    case "$1" in ''|*[!0-9.]*|.*|*.|*..*) exit 2 ;; esac
    IFS=.; set -- $1
    [ "$#" = 3 ] || exit 2
    for part do
        [ "${#part}" -le 6 ] || exit 2
        case "$part" in 0|[1-9]|[1-9][0-9]*) ;; *) exit 2 ;; esac
    done
    printf '%s %s %s\n' "$1" "$2" "$3"
)

ddnsto_version_order() (
    left=$(ddnsto_version_parts "$1") || exit 2
    right=$(ddnsto_version_parts "$2") || exit 2
    set -- $left $right
    while [ "$#" -gt 3 ]; do
        [ "$1" -le "$4" ] || { printf '1\n'; exit 0; }
        [ "$1" -ge "$4" ] || { printf '%s\n' -1; exit 0; }
        shift
    done
    printf '0\n'
)

ddnsto_ensure_decision() {
    ENSURE_ACTION=install
    [ -n "$1" ] || return 0
    ensure_order=$(ddnsto_version_order "$1" "$2") || {
        ddnsto_flow_error E_VERSION '无法安全判断已安装版本，未执行覆盖' '请检查现有安装来源'; return 2;
    }
    ENSURE_ACTION=start
    [ "$ensure_order" != -1 ] || ENSURE_ACTION=update
}

ddnsto_ensure_preflight() {
    case "$detected_platform" in linux|openwrt|synology|asus) ;; *)
        ddnsto_flow_error E_PLATFORM '此设备暂不支持自动安装' '请使用该设备的手动安装教程'; return 2 ;;
    esac
    [ -n "$TOKEN" ] && [ "${#TOKEN}" -le 16384 ] || {
        ddnsto_flow_error E_TOKEN '缺少有效的账号 Token' '请登录控制台重新复制完整命令'; return 2;
    }
    [ "$REQUESTED_METHOD" != docker ] || {
        ddnsto_flow_error E_METHOD 'Docker 自动安装尚未完成验收' '请使用已验收的原生平台；不会自动切换安装方式'; return 2;
    }
    { [ -z "$FORCE_VERSION" ] || [ "$detected_platform" = linux ]; } && [ "$VERIFY_STATUS" = 0 ] || {
        ddnsto_flow_error E_OPTIONS '默认流程不接受手选版本或云端检查选项' '请重新复制默认命令'; return 2;
    }
    [ -z "${DDNSTO_VERSION:-}" ] || [ "$DDNSTO_VERSION" = "$(ddnsto_recommended_version "$detected_platform")" ] || {
        ddnsto_flow_error E_VERSION '默认流程只使用该审核安装器固定的客户端版本' '请使用推荐版本入口'; return 2;
    }
}

ddnsto_flow_finish() {
    flow_rc=$1
    trap - EXIT
    # Once cancellation starts, repeated signals must not interrupt the join
    # or abandon the platform controller's rollback/lock cleanup.
    trap '' HUP INT TERM
    if [ -n "${flow_child:-}" ]; then
        kill -TERM "$flow_child" 2>/dev/null || true
        wait "$flow_child" 2>/dev/null || true
    fi
    flow_state=$(cat "$DDNSTO_FLOW_DIR/state")
    if [ "$flow_rc" = 0 ] && [ "$flow_state" != started ]; then flow_rc=13; fi
    if [ "$flow_rc" = 0 ]; then
        printf '%s\n' 'DDNSTO：安装成功，启动成功。' '仅验证本地运行；设备在线状态请查看客户端运行日志。'
        [ ! -f "$DDNSTO_FLOW_DIR/notice" ] || cat "$DDNSTO_FLOW_DIR/notice"
    else
        flow_code=E_EXECUTOR
        flow_reason="平台执行失败（退出码 $flow_rc），未能确认启动成功"
        flow_next='请检查安装状态和服务日志后重试；不要删除配置或强制重装'
        if [ -f "$DDNSTO_FLOW_DIR/reason" ]; then
            { IFS= read -r flow_code; IFS= read -r flow_reason; IFS= read -r flow_next; } < "$DDNSTO_FLOW_DIR/reason"
        fi
        printf '\n===== 安装结果 =====\nDDNSTO [%s]：%s\n' "$flow_code" "$flow_reason" >&2
        if [ "$flow_state" = checking ] && [ -f "$DDNSTO_FLOW_DIR/checks.txt" ]; then
            sed -n '/^\[.*\] blocked/p' "$DDNSTO_FLOW_DIR/checks.txt" >&2
        fi
        if [ -f "$DDNSTO_FLOW_DIR/protection" ]; then
            IFS= read -r flow_protection < "$DDNSTO_FLOW_DIR/protection" || flow_protection=
            printf '检查详情：%s\n' "$flow_protection" >&2
        fi
        case "$flow_state" in installed) printf '%s\n' '当前状态：安装成功，尚未确认启动；请检查上方原因，配置保留。' >&2 ;;
            started) printf '%s\n' '当前状态：客户端已安装并确认启动；后续附加步骤未完成，请查看上方原因。' >&2 ;;
            starting) printf '%s\n' '当前状态：安装成功，启动失败；配置保留，请检查服务日志。' >&2 ;;
            installing) printf '%s\n' '当前状态：安装未完成；恢复已由平台执行器尝试，需检查残留状态。' >&2 ;;
            *) printf '%s\n' '当前状态：未确认安装完成；未自动换绑或卸载。' >&2 ;; esac
        printf '\n===== 下一步 =====\n%s\n' "$flow_next" >&2
        if [ "$flow_state" = checking ] && [ -f "$DDNSTO_FLOW_DIR/checks.txt" ]; then
            # Only curated path diagnostics, never replay arbitrary check output.
            sed -n '/^只读检查命令：ls -ldn /p' "$DDNSTO_FLOW_DIR/checks.txt" >&2
        fi
        [ ! -f "$DDNSTO_FLOW_DIR/manual" ] || cat "$DDNSTO_FLOW_DIR/manual" >&2
    fi
    printf 'exit_code=%s\n' "$flow_rc" >> "$DDNSTO_FLOW_DIR/events.log"
    printf '脱敏诊断记录：%s/events.log\n' "$DDNSTO_FLOW_DIR" >&2
    [ ! -f "$DDNSTO_FLOW_DIR/checks.txt" ] || printf '详细自检记录：%s/checks.txt\n' "$DDNSTO_FLOW_DIR" >&2
    exit "$flow_rc"
}

# This terminal entry exits via ddnsto_flow_finish. Keep its traps in the public
# shell, not an implicit function subshell that SIGTERM to the public PID skips.
ddnsto_ensure_entry() {
    set +x
    umask 077
    DDNSTO_FLOW_SUMMARY=1
    # mktemp creates the private destination, never reuse an inherited path.
    if [ "${detected_platform:-}" = asus ]; then
        ddnsto_asus_storage || { ddnsto_flow_error E_STORAGE '华硕受保护存储不可用' '请检查 /jffs 挂载，不要放宽目录权限'; exit 12; }
        DDNSTO_FLOW_DIR=$(ddnsto_asus_mktemp "$ASUS_STATE") || exit 12
    else
        DDNSTO_FLOW_DIR=$(mktemp -d "${TMPDIR:-/tmp}/ddnsto-result.XXXXXX") || exit 12
    fi
    flow_child=
    trap 'ddnsto_flow_finish $?' EXIT
    trap 'exit 129' HUP
    trap 'exit 130' INT
    trap 'exit 143' TERM
    ddnsto_flow_note checking
    printf '%s\n' 'DDNSTO：正在检查并安装，请稍候…' >&2
    if type ddnsto_doctor_collect >/dev/null 2>&1; then
        DOCTOR_LOG=$DDNSTO_FLOW_DIR/checks.log
        printf '%s\n' 'DDNSTO：正在自检环境与历史安装问题…' >&2
        if ! ddnsto_doctor_collect > "$DDNSTO_FLOW_DIR/checks.txt" 2>&1; then
            if [ ! -f "$DDNSTO_FLOW_DIR/reason" ]; then
                ddnsto_flow_error E_PREFLIGHT '自检发现阻塞项，尚未执行修复或安装' '请按阻塞项指引处理；如有下方只读检查命令，请执行并提供输出' || :
            fi
            exit 2
        fi
        printf '%s\n' 'DDNSTO：检查通过后将按需修复本客户端服务，期间可能短暂停止 DDNSTO。'
    fi
    ( set -e; ddnsto_ensure_preflight; ddnsto_ensure_execute "$@" ) >/dev/null 2>&1 &
    flow_child=$!
    flow_rc=0; wait "$flow_child" || flow_rc=$?
    flow_child=
    exit "$flow_rc"
}

ddnsto_ensure_execute() {
    if [ "$detected_platform" = asus ]; then ddnsto_asus_ensure; return $?; fi
    if [ "$detected_platform" = synology ]; then ddnsto_synology_ensure; return $?; fi
    ZSETUP_INSTALL_SCOPE=${installer_scope:-system}
    ZSETUP_INSTALL_PREFIX=${installer_prefix:-}
    [ -z "${installer_work_dir:-}" ] || ZSETUP_WORK_DIR=$installer_work_dir
    if [ "${ZSETUP_INSTALLER_MODE:-0}" = 1 ]; then ddnsto_install "$@"
    else bootstrap_and_run "$@"; fi
}

# Linux default workflow: protected installation receipts + data-only identity.
ddnsto_ensure_tty_available() ( : <>/dev/tty ) 2>/dev/null

ddnsto_ensure_authorize() {
    if [ -x /usr/bin/sudo ]; then
        /usr/bin/sudo -n true 2>/dev/null && return 0
        # Only the operating system password prompt is interactive. The
        # existing verified-copy privilege bridge owns the actual root phase.
        if ddnsto_ensure_tty_available && /usr/bin/sudo -v </dev/tty >/dev/tty 2>&1; then return 0; fi
    fi
    ddnsto_flow_error E_PERMISSION '未取得系统服务所需的管理员权限' '请执行 sudo -i 后重新粘贴命令，或请管理员安装'
}

ddnsto_ensure_protected_config() {
    [ -f "$SERVICE_CONFIG" ] && [ ! -L "$SERVICE_CONFIG" ] || return 2
    [ "$("$ZSETUP_BIN" storage "$SERVICE_CONFIG" get system_protected)" = true ] || return 2
    ensure_config_size=$(wc -c < "$SERVICE_CONFIG") || return 2
    [ "$ensure_config_size" -le 16384 ]
}

ddnsto_ensure_linux_account() {
    ddnsto_ensure_protected_config &&
        DDNSTO_EXPECTED_ACCOUNT="$ENSURE_TOKEN" jq -e -s '
        length == 1 and (.[0] | type == "object" and
        (.token | type == "string" and length > 0) and
        .token == env.DDNSTO_EXPECTED_ACCOUNT)' "$SERVICE_CONFIG" >/dev/null 2>&1 || {
        ddnsto_flow_error E_ACCOUNT '现有安装不属于当前账号，或无法确认配置归属' '请使用原账号管理；不会自动换绑或覆盖配置'; return 2;
    }
}

ddnsto_ensure_jq() {
    command -v jq >/dev/null 2>&1 && return 0
    ddnsto_flow_error E_DEPENDENCY '缺少 jq；不会自动安装系统组件' '执行 --action doctor 获取当前系统的安装及验证命令'
    return 2
}

ddnsto_ensure_linux_running() {
    ensure_pid=$(ddnsto_managed_property MainPID) || return 13
    case "$ensure_pid" in ''|0|*[!0-9]*) return 13 ;; esac
    ensure_probe=0
    while [ "$ensure_probe" -lt 3 ]; do
        [ "$(ddnsto_managed_property ActiveState)" = active ] || return 13
        [ "$(ddnsto_managed_property MainPID)" = "$ensure_pid" ] || return 13
        ensure_probe=$((ensure_probe + 1))
        [ "$ensure_probe" = 3 ] || sleep 1
    done
}

ddnsto_ensure_linux() {
    case "$arch" in x86_64|aarch64) ;; *)
        ddnsto_flow_error E_ARCH '此 Linux CPU 架构尚未支持自动安装' '请使用对应平台的手动安装包'; return 2 ;; esac
    [ -d /run/systemd/system ] && command -v systemctl >/dev/null 2>&1 || {
        ddnsto_flow_error E_SERVICE_MANAGER '当前系统没有可用的 systemd 服务管理器' '请使用该平台手动安装方式；不会自动切换 Docker'; return 2;
    }
    installer_layout ddnsto system || return $?
    SERVICE_CONFIG=/etc/ddnsto/ddnsto-config.json
    ensure_current=
    if [ -e "$INSTALLER_PREFIX/.managed" ] || [ -L "$INSTALLER_PREFIX/.managed" ]; then
        ddnsto_managed_owned || {
            [ -z "${BUSINESS_ENV_FAILURE:-}" ] || return 2
            ddnsto_flow_error E_OWNERSHIP '现有安装不完整或不是可管理的安装' '请先检查安装来源和残留事务'; return 2;
        }
        ddnsto_ensure_jq || {
            ddnsto_flow_error E_DEPENDENCY '缺少 jq，不能安全确认账号' '请用系统包管理器安装 jq 后重试'; return 2;
        }
        ddnsto_ensure_linux_account || return $?
        ensure_current=${SERVICE_OLD#versions/}
    elif [ -e "$SERVICE_CONFIG" ] || [ -L "$SERVICE_CONFIG" ]; then
        ddnsto_ensure_jq || {
            ddnsto_flow_error E_DEPENDENCY '缺少 jq，不能安全迁移旧配置' '请用系统包管理器安装 jq 后重试'; return 2;
        }
        SERVICE_APP=ddnsto; SERVICE_NAME=com.linkease.ddnstoshell.service
        SERVICE_UNIT=/etc/systemd/system/$SERVICE_NAME; SERVICE_BACKEND=systemd
        DDNSTO_LEGACY_MIGRATION=1
        ddnsto_legacy_migrate
        return $?
    fi
    ensure_recommended=$(ddnsto_pinned_version standard linux) || return 2
    if [ -n "$ensure_current" ] && command -v ddnsto_linux_current_variant >/dev/null 2>&1 &&
        [ "$(ddnsto_linux_current_variant)" = zig ]; then
        ddnsto_process_product_metadata zig || return 2
        ensure_recommended=$PROCESS_VERSION
        [ "${FORCE_VERSION:-}" != standard ] || {
            ddnsto_error 'E_PRODUCT: Zig to standard migration is not verified'; return 2;
        }
    elif [ -n "$ensure_current" ] && [ "${FORCE_VERSION:-}" = lite ]; then
        ddnsto_error 'E_PRODUCT: standard to Zig migration or downgrade is not permitted'
        return 2
    fi
    ddnsto_ensure_decision "$ensure_current" "$ensure_recommended" || return $?
    if [ -n "$ensure_current" ] && [ "${BUSINESS_CURRENT_ENV:-production}" != "${BUSINESS_ENV:-production}" ]; then
        [ "$ensure_current" = "$(ddnsto_pinned_version standard linux)" ] || {
            ddnsto_flow_error E_ENV_VERSION '环境切换只支持审核版本，不能借切换降级或覆盖历史安装' '请先完成独立版本迁移'; return 2;
        }
        ENSURE_ACTION=update
    fi
    if [ "$ENSURE_ACTION" = start ]; then
        ddnsto_flow_note installed
        ddnsto_flow_note starting
        ( ACTION=start; TOKEN=; ddnsto_managed_write ) || return $?
    else
        ddnsto_flow_note installing
        set -- --env "${BUSINESS_ENV:-production}"
        [ -z "${FORCE_VERSION:-}" ] || set -- "$@" --force-version "$FORCE_VERSION"
        if [ "$ENSURE_ACTION" = install ]; then
            ddnsto_install --action install --token "$ENSURE_TOKEN" "$@" || return $?
        else
            if [ "${SWITCH_ENVIRONMENT:-0}" = 1 ]; then
                ddnsto_install --action update "$@" --switch-environment || return $?
            else
                ddnsto_install --action update "$@" || return $?
            fi
        fi
        ddnsto_flow_note installed
    fi
    ddnsto_ensure_linux_running || return 13
    ddnsto_flow_note started
}

# Called again while holding the shared machine lease, before mutation.
ddnsto_ensure_linux_locked() {
    [ "${DDNSTO_ENSURE_ACTIVE:-0}" = 1 ] || return 0
    if [ "${DDNSTO_LEGACY_MIGRATION:-0}" = 1 ]; then
        ddnsto_legacy_probe
        return $?
    fi
    if [ -n "${SERVICE_OLD:-}" ]; then
        ddnsto_ensure_linux_account || return $?
        if [ "${ACTION:-}" = update ]; then
            ensure_locked_order=$(ddnsto_version_order "${SERVICE_OLD#versions/}" "$(ddnsto_pinned_version standard linux)") || return 2
            [ "$ensure_locked_order" != 1 ] || {
                ddnsto_flow_error E_VERSION '已安装版本在执行期间变为更高版本' '请重新执行同一命令；不会降级'; return 2;
            }
        fi
    elif [ -e "$SERVICE_CONFIG" ] || [ -L "$SERVICE_CONFIG" ]; then
        ddnsto_flow_error E_OWNERSHIP '执行期间出现未归属的配置' '请检查并发安装；不会覆盖'; return 2
    fi
}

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

# Plain Linux fallback: no supervisor, privilege escalation or persistence promise.
ddnsto_process_needed() {
    [ ! -d /run/systemd/system ] || ! command -v systemctl >/dev/null 2>&1
}

ddnsto_process_paths() {
    PROCESS_PREFIX=${HOME:-}/.local/share/ddnsto
    case "${HOME:-}" in /*) ;; *) return 12 ;; esac
    case "$HOME" in *'
'*|*"$(printf '\r')"*) return 12 ;; esac
    process_home=$(CDPATH= cd -P -- "$HOME" && pwd -P) || return 12
    [ "$process_home" != / ] || return 12
    PROCESS_PREFIX=$process_home/.local/share/ddnsto
}

ddnsto_process_error() {
    ddnsto_flow_error "$1" "$2" "请检查 $PROCESS_PREFIX；启动输出在 startup.log，不会接管其他进程" || :
}

ddnsto_process_private() {
    [ -d "$1" ] && [ ! -L "$1" ] &&
        [ "$("$ZSETUP_BIN" storage "$1" get private_directory)" = true ]
}

ddnsto_process_storage() {
    # Check the nearest existing parent before creating ~/.local/share; never
    # follow a writable/foreign/symlink parent or chmod an existing directory.
    process_parent=${PROCESS_PREFIX%/*}
    process_existing=$process_parent
    while [ ! -e "$process_existing" ] && [ ! -L "$process_existing" ]; do
        process_existing=${process_existing%/*}
        [ -n "$process_existing" ] || process_existing=/
    done
    ddnsto_bootstrap_safe_ancestors "$process_existing" || return 12
    (umask 077; mkdir -p "$process_parent") || return 12
    ddnsto_bootstrap_safe_ancestors "$process_parent" || return 12
    [ ! -L "$PROCESS_PREFIX" ] || return 12
    if [ ! -e "$PROCESS_PREFIX" ]; then (umask 077; mkdir "$PROCESS_PREFIX") || return 12; fi
    ddnsto_process_private "$PROCESS_PREFIX" || return 12
    [ "$("$ZSETUP_BIN" storage "$PROCESS_PREFIX" get read_only)" = false ] || return 12
    [ "$("$ZSETUP_BIN" storage "$PROCESS_PREFIX" get noexec)" = false ] || return 12
    # tmpfs/overlay are allowed: files may disappear on reboot/recreation.
    for process_file in receipt config.yaml ddnsto pid startup.log .ddnsto_boot.cfg; do
        [ ! -L "$PROCESS_PREFIX/$process_file" ] || return 12
        [ ! -e "$PROCESS_PREFIX/$process_file" ] || [ -f "$PROCESS_PREFIX/$process_file" ] || return 12
    done
    for process_dir in tmp logs .staging; do
        [ ! -e "$PROCESS_PREFIX/$process_dir" ] && [ ! -L "$PROCESS_PREFIX/$process_dir" ] ||
            ddnsto_process_private "$PROCESS_PREFIX/$process_dir" || return 12
    done
}

ddnsto_process_read() {
    PROCESS_OLD_VERSION=; PROCESS_OLD_ENV=production; PROCESS_OLD_DIGEST=
    if [ ! -f "$PROCESS_PREFIX/receipt" ]; then
        [ ! -e "$PROCESS_PREFIX/config.yaml" ] && [ ! -e "$PROCESS_PREFIX/ddnsto" ] &&
            [ ! -e "$PROCESS_PREFIX/pid" ] || return 2
        return 0
    fi
    installer_file_size "$PROCESS_PREFIX/receipt" || return 2
    [ "$INSTALLER_FILE_SIZE" -le 1024 ] || return 2
    { IFS= read -r process_owner; IFS= read -r PROCESS_OLD_VERSION
      IFS= read -r PROCESS_OLD_DIGEST; IFS= read -r process_arch
      IFS= read -r PROCESS_OLD_ENV; } < "$PROCESS_PREFIX/receipt" || return 2
    [ "$process_owner" = ddnsto-process-v1 ] && [ "$process_arch" = "$arch" ] || return 2
    ddnsto_version_parts "$PROCESS_OLD_VERSION" >/dev/null || return 2
    case "$PROCESS_OLD_ENV" in production|test) ;; *) return 2 ;; esac
    [ -x "$PROCESS_PREFIX/ddnsto" ] || return 2
    installer_file_size "$PROCESS_PREFIX/config.yaml" || return 2
    [ "$INSTALLER_FILE_SIZE" -le 32768 ] || return 2
    IFS= read -r process_token_line < "$PROCESS_PREFIX/config.yaml" || return 2
}

# PID + kernel start ticks + exact executable: never signal a recycled PID.
ddnsto_process_ticks() (
    IFS= read -r process_stat < "/proc/$1/stat" || exit 1
    process_stat=${process_stat##*) }
    set -f; set -- $process_stat
    [ "$#" -ge 20 ] && [ "$1" != Z ] || exit 1
    shift 19; printf '%s\n' "$1"
)

ddnsto_process_running() {
    [ -f "$PROCESS_PREFIX/pid" ] && [ ! -L "$PROCESS_PREFIX/pid" ] || return 1
    IFS=' ' read -r process_pid process_birth < "$PROCESS_PREFIX/pid" || return 1
    case "$process_pid:$process_birth" in *[!0-9:]*|:*|*:) return 1 ;; esac
    [ "$process_pid" -gt 1 ] || return 1
    [ "$(readlink "/proc/$process_pid/exe" 2>/dev/null)" = "$PROCESS_PREFIX/ddnsto" ] || return 1
    [ "$(ddnsto_process_ticks "$process_pid" 2>/dev/null)" = "$process_birth" ]
}

ddnsto_process_stop() {
    ddnsto_process_running || return 0
    kill -TERM "$process_pid" || return 13
    process_wait=0
    while ddnsto_process_running; do
        process_wait=$((process_wait + 1)); [ "$process_wait" -lt 50 ] || return 13
        sleep .1
    done
}

ddnsto_process_start() {
    if ! ddnsto_process_running; then
        process_assignment=$(ddnsto_business_assignment "$BUSINESS_ENV") || return 2
        (
            trap '' HUP
            TMPDIR=$PROCESS_PREFIX/tmp
            DDNSTO_TEST_SERVER_ASSIGNMENT_JSON=$process_assignment
            export TMPDIR DDNSTO_TEST_SERVER_ASSIGNMENT_JSON
            # Detach from terminal/process-group cleanup when the base system
            # provides setsid; minimal systems still inherit ignored SIGHUP.
            if command -v setsid >/dev/null 2>&1; then
                exec setsid "$PROCESS_PREFIX/ddnsto" --config "$PROCESS_PREFIX/config.yaml"
            fi
            exec "$PROCESS_PREFIX/ddnsto" --config "$PROCESS_PREFIX/config.yaml"
        ) </dev/null > "$PROCESS_PREFIX/startup.log" 2>&1 &
        process_pid=$!
        process_birth=$(ddnsto_process_ticks "$process_pid") || return 13
        printf '%s %s\n' "$process_pid" "$process_birth" > "$PROCESS_PREFIX/pid"
        process_wait=0
        until ddnsto_process_running; do
            kill -0 "$process_pid" 2>/dev/null || return 13
            process_wait=$((process_wait + 1)); [ "$process_wait" -lt 30 ] || return 13
            sleep .1
        done
    fi
    process_wait=0
    while [ "$process_wait" -lt 3 ]; do
        sleep 1
        ddnsto_process_running || return 13
        process_wait=$((process_wait + 1))
    done
}

ddnsto_process_entry() (
    ddnsto_process_paths || { ddnsto_process_error E_HOME '用户主目录不存在或无效，无法安装后台进程'; exit 12; }
    case "$arch" in x86_64|aarch64) ;; *) ddnsto_process_error E_ARCH "Linux 二进制尚不支持架构 $arch"; exit 2 ;; esac
    [ -z "${installer_prefix:-}${installer_work_dir:-}" ] || {
        ddnsto_process_error E_OPTIONS '后台进程模式使用 ~/.local/share/ddnsto，不支持自定义安装路径'; exit 2;
    }
    case "$ACTION" in ensure|install|update|status|start|stop|restart|repair) ;;
        *) ddnsto_process_error E_ACTION '后台进程模式不支持此动作'; exit 2 ;; esac
    case "${TOKEN:-}" in *[!a-zA-Z0-9_-]*) ddnsto_process_error E_TOKEN 'Token 格式不正确'; exit 2 ;; esac
    case "$ACTION" in ensure|install) [ -n "${TOKEN:-}" ] || { ddnsto_process_error E_TOKEN '缺少账号 Token'; exit 2; } ;; esac
    ddnsto_process_storage || { ddnsto_process_error E_STORAGE '进程目录不安全、只读或不可执行'; exit 12; }
    umask 077
    INSTALLER_WORK_ROOT=$PROCESS_PREFIX/.staging
    installer_transaction_begin || { ddnsto_process_error E_LOCK '安装锁或工作目录不可用，请检查是否仍有安装进行中'; exit 12; }
    ddnsto_process_read || { ddnsto_process_error E_OWNERSHIP '现有安装记录或配置不属于此进程安装器，未覆盖'; exit 2; }
    if [ -n "$PROCESS_OLD_VERSION" ]; then
        [ -z "${TOKEN:-}" ] || [ "$process_token_line" = "userToken: '$TOKEN'" ] || {
            ddnsto_process_error E_ACCOUNT '已安装账号与提供的 Token 不一致，未换绑'; exit 2;
        }
        ddnsto_business_match "$PROCESS_OLD_ENV" || exit 2
        if [ "$BUSINESS_ENV" != "$PROCESS_OLD_ENV" ]; then
            case "$ACTION" in ensure|install|update) ;;
                *) ddnsto_process_error E_ENV_SWITCH '切换环境请使用安装或更新动作及 --switch-environment'; exit 2 ;;
            esac
        fi
    fi
    if [ "$ACTION" = status ]; then
        if ddnsto_process_running; then printf 'local_service=running cloud_status=unverified mode=process\n'
        else printf 'local_service=stopped cloud_status=unverified mode=process\n'; fi
        exit 0
    fi
    if [ "$ACTION" = ensure ] || [ "$ACTION" = install ] || [ "$ACTION" = update ]; then
        ddnsto_process_install || exit $?
    else
        [ -n "$PROCESS_OLD_VERSION" ] || { ddnsto_process_error E_NOT_INSTALLED '尚未安装后台进程'; exit 2; }
    fi
    case "$ACTION" in stop|restart)
        ddnsto_process_stop || { ddnsto_process_error E_STOP '进程未能停止，请检查进程状态'; exit 13; } ;;
    esac
    [ "$ACTION" != stop ] || exit 0
    ddnsto_flow_note installed
    ddnsto_flow_note starting
    ddnsto_process_start || { ddnsto_process_error E_START '客户端未能稳定启动，请检查 startup.log 中的运行错误'; exit 13; }
    PROCESS_CHANGED=0
    installer_transaction_finish || exit $?
    ddnsto_flow_note started
    [ -z "${DDNSTO_FLOW_DIR:-}" ] || printf '%s\n' '后台进程模式：文件位于 ~/.local/share/ddnsto；不提供开机自启或崩溃重启，系统重启或容器重建后请重新运行安装命令。' > "$DDNSTO_FLOW_DIR/notice"
    printf 'DDNSTO：后台进程已启动；目录 %s；不保证重启后恢复。\n' "$PROCESS_PREFIX"
)

# Product choice for the Linux user process adapter only. No package managers
# or systemd installs use this fallback. Mutable raw URLs remain digest/size
# pinned: a CDN update requires reviewed product metadata, never blind execution.
ddnsto_process_product_budget() {
    PROCESS_RESERVE=8388608
    [ "$PROCESS_VARIANT" != zig ] || PROCESS_RESERVE=1048576
    process_budget_sum=$((PROCESS_DOWNLOAD_BYTES + PROCESS_EXPANDED_BYTES + process_backup_bytes + 262144))
    PROCESS_REQUIRED_BYTES=$((process_budget_sum + (process_budget_sum + 9) / 10 + PROCESS_RESERVE))
}

ddnsto_process_product_plan() {
    ddnsto_process_product_metadata standard || return $?
    process_backup_bytes=0
    if [ -f "$PROCESS_PREFIX/ddnsto" ]; then
        installer_file_size "$PROCESS_PREFIX/ddnsto" || return 11
        [ "$INSTALLER_FILE_SIZE" -le 134217728 ] || return 11
        process_backup_bytes=$INSTALLER_FILE_SIZE
    fi
    ddnsto_process_product_budget
    process_available=$("$ZSETUP_BIN" storage "$PROCESS_PREFIX" get available_bytes) || return 12
    case "$process_available" in ''|*[!0-9]*)
        ddnsto_process_error E_STORAGE '无法确认客户端目录可用空间'; return 12 ;;
    esac
    if [ "${FORCE_VERSION:-}" = lite ] || [ "$process_available" -lt "$PROCESS_REQUIRED_BYTES" ]; then
        if [ "${FORCE_VERSION:-}" = standard ]; then
            ddnsto_process_error E_SPACE '空间不足以安装明确指定的 standard，不自动替换'; return 12
        fi
        if [ "${BUSINESS_ENV:-production}" != production ] || [ "${SWITCH_ENVIRONMENT:-0}" = 1 ]; then
            ddnsto_process_error E_SPACE 'standard 空间不足；Zig 尚未验证测试环境切换能力，未替换客户端'; return 12
        fi
        ddnsto_process_product_metadata zig || return $?
        if [ -n "${PROCESS_OLD_VERSION:-}" ]; then
            process_order=$(ddnsto_version_order "$PROCESS_OLD_VERSION" "$PROCESS_VERSION") || return 11
            [ "$process_order" != 1 ] || {
                ddnsto_process_error E_SPACE 'standard 空间不足，已发布 Zig 版本低于当前安装；不会自动降级'; return 12;
            }
            if [ "$process_order" = 0 ] && [ "${PROCESS_OLD_DIGEST:-}" = "$PROCESS_DIGEST" ] &&
                [ "${PROCESS_OLD_ENV:-production}" = "${BUSINESS_ENV:-production}" ]; then
                # Already-installed verified product: starting it is not a new
                # download/backup transaction, even when free space is now low.
                PROCESS_REQUIRED_BYTES=0
                printf '%s\n' 'DDNSTO：保留当前 Zig 客户端，无需重新下载。' >&2
                return 0
            fi
        fi
        ddnsto_process_product_budget
    fi
    if [ "$process_available" -lt "$PROCESS_REQUIRED_BYTES" ]; then
        ddnsto_process_error E_SPACE "客户端目录需要 $PROCESS_REQUIRED_BYTES 字节，可用 $process_available 字节"; return 12
    fi
    printf 'DDNSTO：选择 %s %s；空间预算 %s 字节，可用 %s 字节。\n' \
        "$PROCESS_VARIANT" "$PROCESS_VERSION" "$PROCESS_REQUIRED_BYTES" "$process_available" >&2
}

ddnsto_process_product_policy() {
    INSTALLER_REMOTE_APP=ddnsto
    INSTALLER_DOWNLOAD_BYTES=0; INSTALLER_EXPANDED_BYTES=0; INSTALLER_FILE_COUNT=0
    INSTALLER_RESERVE=$PROCESS_RESERVE
    INSTALLER_MAX_DOWNLOAD=$PROCESS_DOWNLOAD_BYTES
    INSTALLER_MAX_EXPANDED=$PROCESS_EXPANDED_BYTES
    INSTALLER_MAX_FILES=1
    INSTALLER_REQUIRED_BYTES=$PROCESS_REQUIRED_BYTES
}

# Reuse the native verified, bounded download/extraction and transaction owner.
ddnsto_process_fetch() {
    INSTALLER_REMOTE_APP=ddnsto
    process_output="$transaction_dir/package.tar.gz"
    [ "$PROCESS_VARIANT" != zig ] || process_output="$transaction_dir/ddnsto"
    installer_download "$PROCESS_PRODUCT_PATH" "$process_output" "$PROCESS_DIGEST" 0 "$PROCESS_DOWNLOAD_BYTES" || {
        ddnsto_process_error E_DOWNLOAD '客户端包下载或 SHA-256 校验失败，未更改运行中的客户端'; return 11;
    }
    if [ "$PROCESS_VARIANT" != zig ]; then
        installer_extract_member "$transaction_dir/ddnsto" tar -xOzf "$transaction_dir/package.tar.gz" \
        "ddnsto-standard-$PROCESS_VERSION/ddnsto.$arch" || {
        ddnsto_process_error E_EXTRACT '无法解出对应架构客户端，请检查空间和 tar 工具'; return 11;
    }
    fi
    chmod 0700 "$transaction_dir/ddnsto" || return 12
    process_version=$("$transaction_dir/ddnsto" -v 2>/dev/null) || {
        ddnsto_process_error E_BINARY '已校验的客户端无法运行，可能是内核、ABI 或执行权限不兼容'; return 13;
    }
    [ "$process_version" = "$PROCESS_VERSION" ] || { ddnsto_process_error E_VERSION '客户端实际版本与推荐版本不一致'; return 11; }
    ddnsto_linux_environment_capability "$transaction_dir/ddnsto"
}

ddnsto_process_rollback() {
    [ "${PROCESS_CHANGED:-0}" = 1 ] && [ -n "$PROCESS_OLD_VERSION" ] || return 0
    ddnsto_process_stop || return 13
    cp -p "$transaction_dir/old-ddnsto" "$PROCESS_PREFIX/ddnsto" || return 12
    cp -p "$transaction_dir/old-receipt" "$PROCESS_PREFIX/receipt" || return 12
    BUSINESS_ENV=$PROCESS_OLD_ENV
    [ "$PROCESS_WAS_RUNNING" = 0 ] || ddnsto_process_start || return 13
    PROCESS_CHANGED=0
}

ddnsto_process_install() {
    PROCESS_VERSION=$(ddnsto_pinned_version standard linux) || return 2
    PROCESS_DIGEST=$(ddnsto_pinned_sha "linux-binary/ddnsto-standard-$PROCESS_VERSION.tar.gz") || return 11
    [ "$ACTION" != update ] || [ -n "$PROCESS_OLD_VERSION" ] || {
        ddnsto_process_error E_NOT_INSTALLED '尚无可升级的后台进程安装'; return 2;
    }
    if [ -n "$PROCESS_OLD_VERSION" ]; then
        process_order=$(ddnsto_version_order "$PROCESS_OLD_VERSION" "$PROCESS_VERSION") || return 2
        [ "$process_order" != 1 ] || { ddnsto_process_error E_VERSION '已安装版本高于推荐版本，不会降级'; return 2; }
        if [ "$process_order" = 0 ]; then
            [ "$PROCESS_DIGEST" = "$PROCESS_OLD_DIGEST" ] || { ddnsto_process_error E_VERSION '相同版本的安装包摘要发生变化'; return 11; }
            [ "$BUSINESS_ENV" != "$PROCESS_OLD_ENV" ] || return 0
        fi
    fi
    ddnsto_process_product_plan || return $?
    if [ "$PROCESS_OLD_VERSION" = "$PROCESS_VERSION" ]; then
        [ "$PROCESS_OLD_DIGEST" = "$PROCESS_DIGEST" ] || {
            ddnsto_process_error E_VERSION '相同版本的客户端摘要发生变化，未替换'; return 11;
        }
        [ "$BUSINESS_ENV" != "$PROCESS_OLD_ENV" ] || return 0
    fi
    ddnsto_process_product_policy || return $?
    PROCESS_CHANGED=0; PROCESS_WAS_RUNNING=0
    INSTALLER_CLEANUP_HOOK=ddnsto_process_rollback
    ddnsto_flow_note installing
    ddnsto_process_fetch || return $?
    mkdir -p "$PROCESS_PREFIX/tmp" "$PROCESS_PREFIX/logs" || return 12
    if [ -n "$PROCESS_OLD_VERSION" ]; then
        cp -p "$PROCESS_PREFIX/ddnsto" "$transaction_dir/old-ddnsto" || return 12
        cp -p "$PROCESS_PREFIX/receipt" "$transaction_dir/old-receipt" || return 12
        if ddnsto_process_running; then PROCESS_WAS_RUNNING=1; fi
        PROCESS_CHANGED=1
        ddnsto_process_stop || return 13
    else
        installer_service_replace "$PROCESS_PREFIX" "'" "''"
        process_config_prefix=$service_replaced
        printf "userToken: '%s'\nbootConfigPath: '%s/.ddnsto_boot.cfg'\nlogPath: '%s/logs'\nhttpAddr: '127.0.0.1:0'\n" \
            "$TOKEN" "$process_config_prefix" "$process_config_prefix" > "$PROCESS_PREFIX/config.yaml" || return 12
        if [ "$PROCESS_VARIANT" = zig ]; then
            # A tunnel-only fallback must not enable the example's WebDAV server.
            printf 'webdav:\n  enabled: false\n' >> "$PROCESS_PREFIX/config.yaml" || return 12
        fi
    fi
    mv "$transaction_dir/ddnsto" "$PROCESS_PREFIX/ddnsto" || return 12
    printf '%s\n' ddnsto-process-v1 "$PROCESS_VERSION" "$PROCESS_DIGEST" "$arch" "$BUSINESS_ENV" > "$transaction_dir/receipt" || return 12
    mv "$transaction_dir/receipt" "$PROCESS_PREFIX/receipt" || return 12
}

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

# Generated from templates/auto-synology.sh.in and platform-releases.json; edit those sources, then run scripts/build-entrypoints.py.
# DSM package-managed default workflow. Never install a generic Linux service.
ddnsto_synopkg() { /usr/syno/bin/synopkg "$@"; }

# Local read-only status must not bootstrap a binary in DSM's noexec /tmp.
ddnsto_synology_status() (
    [ "$(id -u)" = 0 ] || {
        ddnsto_flow_error E_PRIVILEGE '群晖状态检查需要管理员权限' '请 sudo -i 后执行 --action status'; exit 2;
    }
    syno_pkg=/var/packages/ddnsto
    syno_config=$syno_pkg/var/ddnsto-config.json
    if [ ! -e "$syno_pkg/INFO" ]; then
        printf '%s\n' 'local_service=not_installed cloud_status=unverified'
        exit 0
    fi
    command -v jq >/dev/null 2>&1 && ddnsto_synology_check_paths || {
        ddnsto_flow_error E_OWNERSHIP '无法安全检查群晖套件文件' '请检查 jq、套件来源和文件权限'; exit 2;
    }
    syno_status=$(ddnsto_synopkg status ddnsto) || {
        ddnsto_flow_error E_STATUS 'DSM 套件状态查询失败' '请检查套件中心和运行日志' || :; exit 13;
    }
    syno_state=$(printf '%s' "$syno_status" | jq -er '.status') || exit 13
    case "$syno_state" in
        running)
            if ddnsto_synology_running; then
                printf '%s\n' 'local_service=running cloud_status=unverified'
            else
                printf '%s\n' 'local_service=unverified cloud_status=unverified'
                ddnsto_flow_error E_STATUS '套件报告运行但未确认本地进程稳定' '请检查套件日志和 PID 文件' || :; exit 13
            fi ;;
        stopped|stop) printf '%s\n' 'local_service=stopped cloud_status=unverified' ;;
        *) ddnsto_flow_error E_STATUS 'DSM 返回未知套件状态' '请检查套件中心' || :; exit 13 ;;
    esac
)

ddnsto_synology_storage() {
    # DSM /tmp is noexec; /var/tmp can be world-writable without sticky bit.
    # Do not change mounts or weaken the shared cache ownership rules.
    syno_storage=/var/lib/ddnsto-installer
    ddnsto_bootstrap_safe_ancestors /var/lib && ddnsto_bootstrap_private_dir "$syno_storage" || {
        ddnsto_flow_error E_STORAGE '群晖安装器缓存目录不安全或不可写' '请检查 /var/lib/ddnsto-installer 权限'; return 12;
    }
}

ddnsto_synology_preflight() {
    [ "$(id -u)" = 0 ] || { ddnsto_flow_error E_PRIVILEGE '群晖套件安装需要管理员权限' '请使用 sudo -i 后重新执行'; return 2; }
    for tool in jq readlink stat; do
        command -v "$tool" >/dev/null 2>&1 || { ddnsto_flow_error E_DEPENDENCY '缺少群晖配置或进程检查工具' '请检查 DSM 的 jq、stat、readlink'; return 2; }
    done
    [ -x /usr/syno/bin/synopkg ] || { ddnsto_flow_error E_DEPENDENCY '找不到 DSM 套件管理器' '请通过套件中心手动安装'; return 2; }
    ddnsto_synology_select || { ddnsto_flow_error E_PLATFORM '此 DSM 版本或架构尚未支持自动安装' '请使用匹配机型的手动套件'; return 2; }
    [ "$major" = 7 ] || { ddnsto_flow_error E_PLATFORM 'DSM 6 暂仅支持手动安装' '请使用套件中心手动安装'; return 2; }
    syno_pkg=/var/packages/ddnsto
    syno_config=$syno_pkg/var/ddnsto-config.json
    ddnsto_synology_storage
}

ddnsto_synology_check_paths() {
    # DSM owns target/var symlinks. Resolve and check their actual ancestors;
    # package data may be owned by the dedicated service user, never strangers.
    syno_uid=$(id -u ddnsto) || return 2
    for path in "$syno_pkg/INFO" "$syno_pkg/target/bin/ddnsto" "$syno_config"; do
        [ -f "$path" ] || return 2
        resolved=$(readlink -f "$path") || return 2
        while [ "$resolved" != / ]; do
            owner=$(stat -c %u "$resolved") || return 2
            mode=$(stat -c %a "$resolved") || return 2
            case "$owner" in 0|"$syno_uid") ;; *) return 2 ;; esac
            [ "$((0$mode & 0022))" = 0 ] || return 2
            resolved=${resolved%/*}; [ -n "$resolved" ] || resolved=/
        done
    done
}

ddnsto_synology_account() {
    ddnsto_synology_check_paths || { ddnsto_flow_error E_OWNERSHIP '群晖套件文件缺失或权限不安全' '请核对套件来源与配置权限，不要强制覆盖'; return 2; }
    # Token comes via stdin, never jq argv or diagnostic output.
    printf '%s' "$TOKEN" | jq -Rse --slurpfile config "$syno_config" '
        . as $expected | ($config | length == 1) and
        ($config[0] | type == "object" and (.token == $expected) and
        (.routeridx | type == "number" and . >= 0 and . <= 99 and floor == .))
    ' >/dev/null 2>&1 || {
        ddnsto_flow_error E_ACCOUNT '套件账号不匹配或设备编号无法安全确认' '请使用原账号检查套件设置，不会自动换绑'; return 2;
    }
}

ddnsto_synology_version() {
    syno_version=$(ddnsto_synopkg version ddnsto) || return 2
    case "$syno_version" in *-*) ;; *) return 2 ;; esac
    syno_release=${syno_version%-*}; syno_revision=${syno_version##*-}
    ddnsto_version_parts "$syno_release" >/dev/null || return 2
    case "$syno_revision" in ''|*[!0-9]*|0*) return 2 ;; esac
    [ "${#syno_revision}" -le 6 ]
}

ddnsto_synology_fetch() (
    ddnsto_synology_storage || exit $?
    WORK_ROOT="$syno_storage/native"
    ACTIVE_ZSETUP=$(bootstrap_zsetup_path) || { ddnsto_flow_error E_BOOTSTRAP 'zsetup 下载或校验失败' '请检查 HTTPS 下载和缓存权限'; exit 2; }
    ddnsto_synology_select || exit 2
    "$ACTIVE_ZSETUP" download -o "$1" --sha256 "$digest" --max-bytes 33554432 --min-free-bytes 8388608 \
        "https://fw.koolcenter.com/binary/ddnsto/$relative" \
        "https://fw.d4ctech.com/binary/ddnsto/$relative" \
        --fallback-url "https://fw20.koolcenter.com/binary/ddnsto/$relative"
)

ddnsto_synology_running() {
    binary=$(readlink -f "$syno_pkg/target/bin/ddnsto") || return 13
    pid=$(cat "$syno_pkg/var/ddnsto.pid") || return 13
    case "$pid" in ''|*[!0-9]*) return 13 ;; esac
    [ "$pid" -gt 1 ] || return 13
    for probe in 1 2 3; do
        ddnsto_synopkg status ddnsto | jq -e '.status == "running"' >/dev/null || return 13
        kill -0 "$pid" 2>/dev/null && [ "$(readlink "/proc/$pid/exe")" = "$binary" ] || return 13
        [ "$(cat "$syno_pkg/var/ddnsto.pid")" = "$pid" ] || return 13
        [ "$probe" = 3 ] || sleep 1
    done
}

ddnsto_synology_ensure_locked() (
    umask 077
    ddnsto_synology_preflight || exit $?
    case "$TOKEN" in ''|*[!a-zA-Z0-9_-]*) ddnsto_flow_error E_TOKEN 'Token 格式不适用于群晖套件' '请从控制台重新复制'; exit 2 ;; esac
    need_install=1; existing=0
    if [ -e "$syno_pkg/INFO" ]; then
        existing=1
        ddnsto_synology_account || exit $?
        ddnsto_synology_version || { ddnsto_flow_error E_VERSION '无法识别当前套件版本' '请检查套件中心，不会强制覆盖'; exit 2; }
        order=$(ddnsto_version_order "$syno_release" 4.2.9) || exit 2
        if [ "$order" = 1 ] || { [ "$order" = 0 ] && [ "$syno_revision" -ge 7 ]; }; then need_install=0; fi
    elif [ -e "$syno_config" ] || [ -e "$syno_pkg/target" ] || [ -L "$syno_pkg/target" ]; then
        ddnsto_flow_error E_OWNERSHIP '发现未登记的群晖套件残留' '请在套件中心检查，不会覆盖原配置'; exit 2
    else
        ddnsto_synology_fresh_preflight || exit $?
    fi
    if [ "$need_install" = 1 ]; then
        syno_work=$(mktemp -d "$syno_storage/package.XXXXXX") || exit 12
        # Keep private backup and package for recovery; never auto-uninstall.
        [ "$existing" = 0 ] || cp -p "$syno_config" "$syno_work/config.before.json" || exit 12
        ddnsto_synology_fetch "$syno_work/package.spk" || {
            ddnsto_flow_error E_DOWNLOAD '群晖套件下载或校验失败，尚未修改套件' '请检查下载连通性后重试'; exit 11;
        }
        if [ "$existing" = 1 ]; then
            ddnsto_synology_account || exit $?
            cmp -s "$syno_config" "$syno_work/config.before.json" || { ddnsto_flow_error E_CONFIG '下载期间配置已改变' '请重新执行，不会覆盖修改'; exit 2; }
            ddnsto_synology_version || exit 2
            order=$(ddnsto_version_order "$syno_release" 4.2.9) || exit 2
            [ "$order" != 1 ] && { [ "$order" != 0 ] || [ "$syno_revision" -le 7 ]; } || {
                ddnsto_flow_error E_VERSION '下载期间已安装版本变更' '请重新执行，不会降级'; exit 2;
            }
        fi
        ddnsto_flow_note installing
        if [ "$existing" = 0 ]; then
            ddnsto_synology_fresh_install "$syno_work/package.spk" || exit $?
        else
            ddnsto_synopkg install "$syno_work/package.spk" >/dev/null 2>&1 || {
            ddnsto_flow_error E_PACKAGE 'DSM 套件安装失败，未自动卸载或删除配置' "请检查套件中心；私有备份目录：$syno_work"; exit 11;
            }
        fi
        ddnsto_synology_version && [ "$syno_version" = 4.2.9-7 ] || {
            ddnsto_flow_error E_PACKAGE '套件版本未达到预期' '请检查套件中心安装记录'; exit 11;
        }
        if [ "$existing" = 1 ]; then
            cmp -s "$syno_config" "$syno_work/config.before.json" || {
                ddnsto_flow_error E_CONFIG '升级后配置与备份不一致' "停止自动操作，请检查私有备份：$syno_work"; exit 12;
            }
        fi
    fi
    ddnsto_synology_account || exit $?
    ddnsto_flow_note installed
    ddnsto_flow_note starting
    ddnsto_synopkg start ddnsto >/dev/null 2>&1 && ddnsto_synology_running || {
        ddnsto_flow_error E_START '套件已安装，但未确认稳定启动' '请检查套件中心和套件运行日志，配置已保留'; exit 13;
    }
    ddnsto_flow_note started
)

ddnsto_synology_ensure() { ddnsto_machine_locked ddnsto_synology_ensure_locked; }

# DSM's Package Center API carries wizard values; synopkg drops shell env.
ddnsto_synowebapi() { /usr/syno/bin/synowebapi --exec "$@"; }

ddnsto_synology_absent_paths() {
    for path do
        if [ -e "$path" ] || [ -L "$path" ]; then
            ddnsto_flow_error E_OWNERSHIP '发现群晖套件或历史配置残留，未执行新装' '请检查套件中心和原配置，不会自动删除或换绑'; return 2
        fi
    done
}

ddnsto_synology_fresh_check() {
    ddnsto_synology_absent_paths "$syno_pkg" /volume*/@appdata/ddnsto \
        /volume*/@appstore/ddnsto /tmp/.ddnsto/ddnsto-config.json
}

ddnsto_synology_fresh_preflight() {
    [ -x /usr/syno/bin/synowebapi ] || {
        ddnsto_flow_error E_DEPENDENCY 'DSM 缺少套件中心本机安装接口' '请通过套件中心手动安装 SPK'; return 2;
    }
    syno_check=$(ddnsto_synowebapi api=SYNO.Core.Package.Installation method=check version=1 'id="ddnsto"' 2>/dev/null) &&
    syno_volume=$(printf '%s' "$syno_check" | jq -er '
        select(.success == true and .data.is_occupied == false) |
        .data | .volume_path as $v | select(.volume_list | any(.mount_point == $v)) |
        $v | select(type == "string")
    ' 2>/dev/null) || {
        ddnsto_flow_error E_STORAGE 'DSM 无法确认可用的默认套件安装卷，或安装器正忙' '请在套件中心设置默认安装卷，等待其他安装完成后重试'; return 2;
    }
    # DSM jq 1.5 may be compiled without regex support.
    case "$syno_volume" in
        /volume*) volume_number=${syno_volume#/volume} ;;
        *) volume_number=invalid ;;
    esac
    case "$volume_number" in ''|*[!0-9]*)
        ddnsto_flow_error E_STORAGE 'DSM 返回的默认安装卷路径不受支持' '请通过套件中心手动安装'; return 2 ;;
    esac
    ddnsto_bootstrap_safe_ancestors "$syno_volume" || {
        ddnsto_flow_error E_STORAGE '群晖安装卷权限不安全' '请检查默认安装卷权限'; return 2;
    }
    ddnsto_synology_fresh_check
}

ddnsto_synology_fresh_install() (
    ddnsto_synology_fresh_check || exit $?
    # JSON string containing a JSON object: same encoding as DSM Package Center.
    # No shared temporary token file. Native CLI requires argv; suppress its
    # argument-echoing stderr and never copy its raw reply into diagnostics.
    extra=$(printf '%s' "$TOKEN" | jq -Rsc '{wizard_ddnsto_token:.,wizard_ddnsto_idx:"0"}|tojson') || exit 2
    package_path=$(printf '%s' "$1" | jq -Rsc .) || exit 2
    result=$(ddnsto_synowebapi api=SYNO.Core.Package.Installation method=install version=1 \
        "path=$package_path" "volume_path=\"$syno_volume\"" "extra_values=$extra" \
        check_codesign=false force=false installrunpackage=false 2>/dev/null) || {
        ddnsto_flow_error E_PACKAGE 'DSM 本机安装接口执行失败' '请检查套件中心安装记录；不会自动卸载或强制重装'; exit 11;
    }
    unset extra
    # Accept only this SHA-verified third-party SPK, as in Package Center's
    # third-party confirmation. Never change global trust settings or force.
    printf '%s' "$result" | jq -e '.success == true and (.data.has_fail != true)' >/dev/null 2>&1 || {
        code=$(printf '%s' "$result" | jq -r '.error.code | select(type == "number" and floor == .)' 2>/dev/null) || code=
        case "$code" in ''|*[!0-9]*) code=unknown ;; esac
        ddnsto_flow_error E_PACKAGE "DSM 套件安装被拒绝（接口错误码 $code）" '请检查套件中心安装记录；不会自动卸载或强制重装'; exit 11;
    }
)

# Generated from templates/asus-platform.sh.in and platform-releases.json; edit those sources, then run scripts/build-entrypoints.py.
# Pure channel selection. Inputs are firmware facts, never executable settings.
# Caller must first establish ASUS firmware + an existing software center.
# Keep CPU selection separate: each modern archive contains two binaries.
ddnsto_asus_channel() (
    model=$1 kernel=$2 architecture=$3 source=$4
    model_channel= source_channel=
    case "$kernel" in ''|*[!a-zA-Z0-9._+-]*) return 2 ;; esac
    release=${kernel%%-*}; release=${release%%+*}
    case "$release" in ''|*[!0-9.]*|.*|*.|*..*) return 2 ;; esac
    # Validate every numeric component, without arithmetic on untrusted input.
    IFS=.; set -- $release; unset IFS
    [ "$#" -ge 3 ] || return 2
    for component do
        case "$component" in 0|[1-9]*) ;; *) return 2 ;; esac
    done
    case "$architecture" in armv7l|aarch64) ;; *) return 2 ;; esac
    case "$model" in
        TX-AX6000|TUF-AX4200Q|RT-AX57_Go|GS7|ZenWiFi_BT8P|GS7_Air|GS-BE7200X)
            model_channel=mtksoft ;;
        ZenWiFi_BD4) model_channel=ipq32soft ;;
        TUF_6500) model_channel=ipq64soft ;;
        RT-AX89X) model_channel=qcasoft ;;
    esac
    # Only use a source as a classification hint. It is never a download URL.
    # Do not guess HND from ARM64 or an unfamiliar model alone.
    case "${source%/}" in
        '') ;;
        https://rogsoft.ddnsto.com) source_channel=rogsoft ;;
        https://armsoft.ddnsto.com) source_channel=armsoft ;;
        https://mtksoft.ddnsto.com) source_channel=mtksoft ;;
        https://ipq32soft.ddnsto.com) source_channel=ipq32soft ;;
        https://ipq64soft.ddnsto.com) source_channel=ipq64soft ;;
        https://qcasoft.ddnsto.com) source_channel=qcasoft ;;
        *) return 2 ;;
    esac
    if [ -n "$model_channel" ] && [ -n "$source_channel" ]; then
        [ "$model_channel" = "$source_channel" ] || return 2
    fi
    channel=${model_channel:-$source_channel}
    case "$kernel" in
        2.6.*)
            [ "$architecture" = armv7l ] || return 2
            [ -z "$channel" ] || [ "$channel" = armsoft ] || return 2
            channel=armsoft ;;
        4.[1-9]*|5.*|6.*)
            [ -n "$channel" ] && [ "$channel" != armsoft ] || return 2 ;;
        *) return 2 ;;
    esac
    printf '%s\n' "$channel"
)

# Reviewed CDN bytes on 2026-12-09. These URLs are mutable, so a changed
# package must fail verification until a new installer reviews its pin.
# Output: URL, plugin version, .valid marker, byte size, SHA-256.
ddnsto_asus_version() {
    case "$1" in
        armsoft) printf '%s\n' 4.2.8 ;;
        rogsoft|mtksoft|ipq32soft|ipq64soft|qcasoft) printf '%s\n' 4.2.9 ;;
        *) return 2 ;;
    esac
}

ddnsto_asus_package() (
    case "$1" in
        rogsoft) marker=hnd size=8220440 sha=15de1f64831d0344ea0892263fd06538119d60cbcde6caa95c900e3abf410a60 ;;
        armsoft) marker=arm384 size=3430887 sha=8e0ff71269b8ba8674427896310d99309d97eae92b007d97cb968eb1d880664d ;;
        mtksoft) marker=mtk size=8220447 sha=68ae50a4edfdbb27a75def66b59f98117e31b50999341e7b94c2c3df2ed1f21c ;;
        ipq32soft) marker=ipq32 size=8220443 sha=505f6ffe1bbac0c6dea80b1bea6b4acee0bb2a23d64dbc621924824d1d42e458 ;;
        ipq64soft) marker=ipq64 size=8220443 sha=23a281c9e84a393d3c2480f8fe471ab9e5febaeff68a2cf2098be4d770e5c478 ;;
        qcasoft) marker=qca size=8220447 sha=58fe6304b891de40ce684230db90ff8eff0238ea0d518f250306166d8653d418 ;;
        *) return 2 ;;
    esac
    version=$(ddnsto_asus_version "$1") || return 2
    printf '%s\n' "https://asusgo.koolcenter.com/$1/ddnsto/ddnsto.tar.gz" "$version" "$marker" "$size" "$sha"
)

# Source-only ASUS storage helpers. No environment-selected trust roots.
# Caller must supply a trusted shell/PATH and establish ASUS firmware identity.
# Public predicates return 0 on success, nonzero on refusal/error. Only uid,
# fields, hash and mktemp print results; storage sets ASUS_STATE in the caller.
# Checks are not protection against concurrent root writers or mount changes:
# callers must serialize transactions. This does not secure legacy /koolshare.
_ddnsto_asus_status() { cat /proc/self/status; }

# Print effective UID, or fail without output on malformed/duplicate records.
ddnsto_asus_uid() (
    status=$(_ddnsto_asus_status) || return 1
    printf '%s\n' "$status" | LC_ALL=C awk '
        $1 == "Uid:" {
            count++
            if (NF != 5) bad=1
            for (i=2; i<=5; i++) if ($i !~ /^[0-9]+$/) bad=1
            uid=$3
        }
        END { if (count != 1 || bad) exit 1; print uid }
    '
)

ddnsto_asus_has() { [ "$#" = 1 ] && type "$1" >/dev/null 2>&1; }

_ddnsto_asus_ls() { LC_ALL=C ls -nd "$1"; }

# Internal output adds the file type as a fourth field.
# Restrict names and reject ACL/extra-line output, never eval it.
_ddnsto_asus_metadata() (
    [ "$#" = 1 ] || return 1
    case "$1" in /*) ;; *) return 1 ;; esac
    case "$1" in *[!a-zA-Z0-9_./-]*|*/|*//*|*/../*|*/..|*/./*|*/.) return 1 ;; esac
    listing=$(_ddnsto_asus_ls "$1") || return 1
    printf '%s\n' "$listing" | LC_ALL=C awk '
        NR == 1 && NF == 9 &&
        $1 ~ /^[-d][r-][w-][xsS-][r-][w-][xsS-][r-][w-][xtT-]$/ &&
        $2 ~ /^[1-9][0-9]*$/ && $3 ~ /^[0-9]+$/ &&
        $4 ~ /^[0-9]+$/ && $5 ~ /^[0-9]+$/ {
            mode=0
            for (i=2; i<=10; i++) {
                c=substr($1,i,1)
                mode=mode*2 + (c != "-" && c != "S" && c != "T")
            }
            if (substr($1,4,1) ~ /[sS]/) mode+=2048
            if (substr($1,7,1) ~ /[sS]/) mode+=1024
            if (substr($1,10,1) ~ /[tT]/) mode+=512
            value=sprintf("%s %o %s %s", $3, mode, $2, substr($1,1,1)); ok=1
        }
        END { if (NR != 1 || !ok) exit 1; print value }
    '
)

# Equivalent to stat -c "%u %a %h" for supported unambiguous paths.
ddnsto_asus_fields() (
    fields=$(_ddnsto_asus_metadata "$@") || return 1
    set -- $fields
    printf '%s %s %s\n' "$1" "$2" "$3"
)

_ddnsto_asus_mounts() { cat /proc/mounts; }
_ddnsto_asus_mkdir() { mkdir -m 700 "$1"; }

# Bounded ASUS compatibility exception: a live mount cannot be renamed or
# unlinked by writers of /. Never extend this to ordinary writable ancestors.
# Trust kernel /proc/mounts, not user-selected paths or source-device symlinks.
# Approve local block ext2/3/4, MTD jffs2, and UBI ubifs sources only. These
# records do not prove backing-media durability or protect against privileged
# mount attackers; six-channel device acceptance remains a separate check.
ddnsto_asus_anchor() (
    [ "$(ddnsto_asus_uid)" = 0 ] || return 1
    mounts=$(_ddnsto_asus_mounts) || return 1
    printf '%s\n' "$mounts" | LC_ALL=C awk '
        function approved_source(source, fs) {
            if (fs == "ext2" || fs == "ext3" || fs == "ext4")
                return source ~ /^\/dev\/[a-zA-Z0-9_-]+(\/[a-zA-Z0-9_-]+)*$/
            if (fs == "jffs2")
                return source ~ /^\/dev\/mtdblock([0-9]+|\/[0-9]+)$/
            if (fs == "ubifs")
                return source ~ /^\/dev\/ubi[0-9]+_[0-9]+$/ ||
                       source ~ /^ubi[0-9]+:[a-zA-Z0-9_][a-zA-Z0-9_.-]*$/
            return 0
        }
        $2 == "/jffs" {
            count++
            if (NF != 6 || !approved_source($1,$3)) bad=1
            n=split($4,opts,","); rw=0
            for (i=1;i<=n;i++) {
                if (opts[i] == "rw") rw++
                if (opts[i] == "ro" || opts[i] == "noexec" || opts[i] == "bind" || opts[i] == "rbind") bad=1
            }
            if (rw != 1) bad=1
        }
        index($2,"/jffs/") == 1 { bad=1 }
        END { if (count != 1 || bad) exit 1 }
    ' || return 1
    fields=$(_ddnsto_asus_metadata /jffs) || return 1
    set -- $fields
    [ "$1" = 0 ] && [ "$4" = d ] || return 1
    case "$2" in 700|750|755) ;; *) return 1 ;; esac
)

# Initialize only our own directory; never repair modes of existing objects.
# On failure ASUS_STATE is empty, even if inherited from the environment.
ddnsto_asus_storage() {
    ASUS_STATE=
    ddnsto_asus_anchor || return 1
    if ! _ddnsto_asus_metadata /jffs/.ddnsto-installer >/dev/null 2>&1; then
        (umask 077; _ddnsto_asus_mkdir /jffs/.ddnsto-installer) || return 1
    fi
    _ddnsto_asus_private_existing /jffs/.ddnsto-installer || return 1
    ASUS_STATE=/jffs/.ddnsto-installer
}

_ddnsto_asus_private_existing() (
    fields=$(_ddnsto_asus_metadata "$1") || return 1
    set -- $fields
    [ "$1" = 0 ] && [ "$2" = 700 ] && [ "$4" = d ]
)

_ddnsto_asus_descendant() {
    [ "$#" = 1 ] || return 1
    case "$1" in /jffs/*) ;; *) return 1 ;; esac
    case "$1" in *[!a-zA-Z0-9_./-]*|*/|*//*|*/../*|*/..|*/./*|*/.) return 1 ;; esac
}

# Check parents of PATH (leaf may not exist); stop at the mounted /jffs.
# The leaf is excluded: to validate directory DIR itself, pass "$DIR/probe".
# No probe file is opened or created.
# Walk top-down so metadata lookup never traverses an unverified symlink.
ddnsto_asus_safe_ancestors() (
    _ddnsto_asus_descendant "$@" || return 1
    ddnsto_asus_anchor || return 1
    rest=${1#/jffs/} parent=/jffs
    while case "$rest" in */*) true;; *) false;; esac; do
        parent=$parent/${rest%%/*}; rest=${rest#*/}
        fields=$(_ddnsto_asus_metadata "$parent") || return 1
        set -- $fields
        [ "$1" = 0 ] && [ "$4" = d ] || return 1
        case "$2" in 7[0145][0145]) ;; *) return 1 ;; esac
    done
)

_ddnsto_asus_private_path() {
    _ddnsto_asus_descendant "$@" || return 1
    case "$1" in /jffs/.ddnsto-installer|/jffs/.ddnsto-installer/*) ;; *) return 1 ;; esac
    ddnsto_asus_safe_ancestors "$1" || return 1
    _ddnsto_asus_private_existing /jffs/.ddnsto-installer
}

# Idempotent mkdir of one leaf inside initialized state; no mkdir -p/chmod.
ddnsto_asus_private_dir() (
    _ddnsto_asus_private_path "$@" || return 1
    if ! _ddnsto_asus_metadata "$1" >/dev/null 2>&1; then
        (umask 077; _ddnsto_asus_mkdir "$1") || return 1
    fi
    _ddnsto_asus_private_existing "$1"
)

# Existing regular root-owned single-link file inside private state; readable
# by root, no group/other writes or special bits. Never opens FIFOs/devices.
ddnsto_asus_safe_file() (
    _ddnsto_asus_private_path "$@" || return 1
    fields=$(_ddnsto_asus_metadata "$1") || return 1
    set -- $fields
    [ "$1" = 0 ] && [ "$3" = 1 ] && [ "$4" = - ] || return 1
    case "$2" in [4567][0145][0145]) ;; *) return 1 ;; esac
)

_ddnsto_asus_random() { openssl rand -hex 12; }

# Print a fresh 0700 directory. Atomic mkdir claims ownership; an existing
# name is never reused, removed, or repaired. Eight attempts bound collisions.
# Caller owns cleanup and transaction locking; this helper acquires no lock.
ddnsto_asus_mktemp() (
    _ddnsto_asus_private_path "$@" || return 1
    _ddnsto_asus_private_existing "$1" || return 1
    parent=$1 attempt=0
    umask 077
    while [ "$attempt" -lt 8 ]; do
        random=$(_ddnsto_asus_random) || return 1
        [ "${#random}" = 24 ] || return 1
        case "$random" in *[!0-9a-f]*) return 1 ;; esac
        path=$parent/tmp.$random
        if _ddnsto_asus_mkdir "$path" 2>/dev/null; then
            _ddnsto_asus_private_existing "$path" || return 1
            printf '%s\n' "$path"
            return 0
        fi
        attempt=$((attempt + 1))
    done
    return 1
)

_ddnsto_asus_openssl_hash() { openssl dgst -sha256 < "$1"; }
_ddnsto_asus_sha256_hash() { sha256sum < "$1"; }

# Hash only a checked private-state file. stdin avoids filename-dependent
# digest output. A present but failing backend is an error, not a fallback.
ddnsto_asus_hash() (
    ddnsto_asus_safe_file "$@" || return 1
    if ddnsto_asus_has openssl; then
        output=$(_ddnsto_asus_openssl_hash "$1") || return 1
        backend=openssl
    elif ddnsto_asus_has sha256sum; then
        output=$(_ddnsto_asus_sha256_hash "$1") || return 1
        backend=sha256sum
    else
        return 1
    fi
    printf '%s\n' "$output" | LC_ALL=C awk -v backend="$backend" '
        NR == 1 && NF == 2 {
            if (backend == "openssl" && ($1 == "SHA256(stdin)=" || $1 == "SHA2-256(stdin)=" || $1 == "(stdin)=")) digest=$2
            if (backend == "sha256sum" && $2 == "-") digest=$1
        }
        END {
            if (NR != 1 || length(digest) != 64 || digest ~ /[^0-9a-fA-F]/) exit 1
            print tolower(digest)
        }
    '
)

# Generated from templates/asus-package.sh.in and platform-releases.json; edit those sources, then run scripts/build-entrypoints.py.
# Controlled ASUS package adapter; source asus-platform.sh before this module.
# ddnsto_asus_extract ARCHIVE DEST CHANNEL ARCH -> 0 success, nonzero rejection.
# Caller MUST verify ARCHIVE size + SHA256 against ddnsto_asus_package CHANNEL,
# keep it immutable through this call, and establish trusted owner state for
# DEST's parent and all ancestors. A private child of writable /tmp or
# /koolshare is NOT sufficient. This module does not establish that trust.
# Success leaves only three private staged files; it never runs package code.
# OS commands remain shell-function mockable; no stat/id/command dependency.
# Requires tar (-t/-v/-xO/-z), awk, wc, cmp, mkdir/rmdir, rm, chmod and shell
# ulimit/type. od is optional: absent od relies on the caller-verified pin;
# present but failing od is fatal. ARCH is armv7l or aarch64 (armsoft: armv7l).
# Limits: compressed archive/binary 12 MiB, other members 64 KiB, metadata
# extraction 64 B, each listing 16 KiB, declared aggregate 26 MiB.
# Validation covers the complete logical member listing reported by tar, not
# raw extension headers or bytes tar ignores after its end marker. Exact pins
# remain mandatory. Output is bounded; decompression CPU time is not bounded
# on the legacy path; trusted native capture bounds each command to 30s.
# Caller owns cancellation, trusted storage, and subsequent installation.
# On failure only this call's fixed staging filenames are removed. An existing
# DEST is never reused/deleted. SIGKILL or I/O failure may leave private residue;
# never consume DEST unless the function returned zero.
_ddnsto_asus_package_tar() { tar "$@"; }
_ddnsto_asus_package_od() { od "$@"; }
_ddnsto_asus_package_has_od() { type od >/dev/null 2>&1; }

# Modern installation supplies ASUS_ZSETUP after verified bootstrap/download.
# Reuse its bounded capture; failure never falls back to shell extraction.
# Standalone callers without a trusted core and armsoft retain the legacy path.
# Per-file kernel ceiling before opening output, then an exact byte ceiling.
# POSIX/ash uses 512-byte blocks; shells using 1024-byte blocks can transiently
# write up to twice the ceiling. No unbounded command substitution or pipeline
# masks tar failure. gzip/tar stream data; no archive tree is ever materialized.
_ddnsto_asus_package_capture() (
    ceiling=$1 output=$2; shift 2
    if [ "${channel:-}" != armsoft ] && [ -n "${ASUS_ZSETUP:-}" ]; then
        "$ASUS_ZSETUP" capture -o "$output" --max-bytes "$ceiling" \
            --min-free-bytes 8388608 --timeout 30s -- tar "$@" || return 1
    else
        (ulimit -c 0 || exit 1
         ulimit -f "$(((ceiling + 511) / 512))" || exit 1
         _ddnsto_asus_package_tar "$@" > "$output" 2>/dev/null) || return 1
    fi
    bytes=$(wc -c < "$output") || return 1
    [ "$bytes" -gt 0 ] && [ "$bytes" -le "$ceiling" ]
)

_ddnsto_asus_package_member() (
    member=$1 output=$2 ceiling=$3
    expected=$(awk -v name="$member" '$6 == name {print $3}' .types) || return 1
    _ddnsto_asus_package_capture "$ceiling" "$output" -xOzf "$archive" "$member" || return 1
    [ "$(wc -c < "$output")" -eq "$expected" ]
)

ddnsto_asus_extract() (
    [ "$#" = 4 ] || return 2
    unset IFS # POSIX default splitting, independent of caller overrides.
    archive=$1 dest=$2 channel=$3 arch=$4
    # Use the existing platform authority, not a second marker/version table.
    pins=$(ddnsto_asus_package "$channel") || return 2
    set -f
    set -- $pins
    [ "$#" = 5 ] && [ "$2" = "$(ddnsto_asus_version "$channel")" ] || return 2
    version=$2 marker=$3
    case "$channel:$arch" in
        armsoft:armv7l) binary=ddnsto ;;
        armsoft:*) return 2 ;;
        *:armv7l) binary=ddnsto_arm ;;
        *:aarch64) binary=ddnsto_aarch64 ;;
        *) return 2 ;;
    esac
    # Absolute, unambiguous paths only. Ownership/ancestor permissions are the
    # caller storage adapter contract; reject symlinks as an extra guard.
    for path in "$archive" "$dest"; do
        case "$path" in /*) ;; *) return 2 ;; esac
        case "$path" in /|*/|*//*|*/./*|*/../*|*/.|*/..|*[!a-zA-Z0-9_./+-]*) return 2 ;; esac
        while [ "$path" != / ]; do
            [ ! -L "$path" ] || return 2
            path=${path%/*}; path=${path:-/}
        done
    done
    [ -f "$archive" ] || return 2
    bytes=$(wc -c < "$archive") || return 1
    [ "$bytes" -gt 0 ] && [ "$bytes" -le 12582912 ] || return 1
    LC_ALL=C; export LC_ALL
    unset TAR_OPTIONS GZIP
    umask 077
    mkdir "$dest" || return 1
    cd "$dest" || { rmdir "$dest"; return 1; }
    trap 'rm -f ddnsto Module_ddnsto.asp icon-ddnsto.png .names .types .valid .version; rmdir "$dest"' 0
    trap 'exit 1' 1 2 3 15
    _ddnsto_asus_package_capture 16384 .names -tzf "$archive" || return 1
    _ddnsto_asus_package_capture 16384 .types -tvzf "$archive" || return 1
    # GNU and BusyBox verbose listings have mode, owner/group, size, date,
    # time, name. Reject every other grammar rather than guessing a name.
    LC_ALL=C awk -v channel="$channel" '
        BEGIN {
            split("ddnsto/ ddnsto/webs/ ddnsto/res/ ddnsto/bin/ ddnsto/scripts/", dirs, " ")
            for (i in dirs) want[dirs[i]] = "d"
            split("webs/Module_ddnsto.asp res/icon-ddnsto.png .valid version install.sh uninstall.sh scripts/ddnsto_config.sh scripts/ddnsto_status.sh", files, " ")
            for (i in files) want["ddnsto/" files[i]] = "-"
            if (channel == "armsoft") {
                want["ddnsto/bin/ddnsto"] = "-"
                want["ddnsto/res/ddnsto_check.html"] = "-"
            } else {
                want["ddnsto/bin/ddnsto_arm"] = "-"
                want["ddnsto/bin/ddnsto_aarch64"] = "-"
            }
        }
        NR == FNR {
            if (!($0 in want) || seen[$0]++) bad = 1
            names[FNR] = $0
            count++
            next
        }
        {
            if (NF != 6 || $6 != names[FNR] || substr($1, 1, 1) != want[$6] ||
                length($1) != 10 || $3 !~ /^[0-9]+$/) bad = 1
            ceiling = ($6 ~ /^ddnsto\/bin\/ddnsto/) ? 12582912 : 65536
            if (want[$6] == "d") { if ($3 != 0) bad = 1 }
            else if ($3 < 1 || $3 > ceiling) bad = 1
            total += $3
            types++
        }
        END {
            for (name in want) if (seen[name] != 1) bad = 1
            if (count != 15 || types != count || total > 27262976) bad = 1
            exit bad
        }
    ' .names .types || return 1
    _ddnsto_asus_package_member ddnsto/.valid .valid 64 || return 1
    _ddnsto_asus_package_member ddnsto/version .version 64 || return 1
    printf '%s\n' "$marker" | cmp -s .valid - || return 1
    printf '%s\n' "$version" | cmp -s .version - || return 1
    _ddnsto_asus_package_member "ddnsto/bin/$binary" ddnsto 12582912 || return 1
    _ddnsto_asus_package_member ddnsto/webs/Module_ddnsto.asp Module_ddnsto.asp 65536 || return 1
    _ddnsto_asus_package_member ddnsto/res/icon-ddnsto.png icon-ddnsto.png 65536 || return 1
    if _ddnsto_asus_package_has_od; then
        header=$(_ddnsto_asus_package_od -An -v -tu1 -N20 ddnsto) || return 1
        set -- $header
        [ "$#" = 20 ] || return 1
        [ "$1 $2 $3 $4 $6 $7" = '127 69 76 70 1 1' ] || return 1
        class=$5
        shift 16
        case "$1 $2" in '2 0'|'3 0') ;; *) return 1 ;; esac
        case "$arch:$class:$3:$4" in armv7l:1:40:0|aarch64:2:183:0) ;; *) return 1 ;; esac
    fi
    chmod 700 ddnsto || return 1
    rm -f .names .types .valid .version || return 1
    trap - 0
)

# Generated from templates/asus-service.sh.in and platform-releases.json; edit those sources, then run scripts/build-entrypoints.py.
# Controlled ASUS lifecycle. Source after asus-storage.sh; caller owns the
# transaction lock and verified payload. Never execute the native plugin scripts.
# Software-center execution trust is inherited: writable firmware dispatchers
# can still execute arbitrary code. These bridges do not secure the whole router.
# All publication uses a same-filesystem source with the EXACT leaf basename,
# and destination '.' in a pinned physical directory. No mv -T requirement.
# Never execute original root scripts, even during recovery.

_ddnsto_asus_plugin_files() {
    printf '%s\n' bin/ddnsto scripts/ddnsto_config.sh scripts/ddnsto_status.sh \
        scripts/uninstall_ddnsto.sh init.d/S70ddnsto.sh webs/Module_ddnsto.asp res/icon-ddnsto.png
}

_ddnsto_asus_metadata_keys() {
    printf '%s\n' ddnsto_token ddnsto_enable ddnsto_version ddnsto_client_version \
        softcenter_module_ddnsto_version softcenter_module_ddnsto_install \
        softcenter_module_ddnsto_name softcenter_module_ddnsto_title \
        softcenter_module_ddnsto_description
}

# Called in a subshell. Each operation stays relative to the pinned physical
# directory; a changed ancestor either fails validation or cannot redirect it.
_ddnsto_asus_plugin_cd() {
    case "$1" in bin|scripts|init.d|webs|res) ;; *) return 1 ;; esac
    cd -P /jffs || return 1
    [ ! -L .koolshare ] && cd -P .koolshare || return 1
    [ "$(pwd -P)" = /jffs/.koolshare ] || return 1
    [ ! -L "$1" ] && cd -P "$1" || return 1
    [ "$(pwd -P)" = "/jffs/.koolshare/$1" ]
}

# Destination is always the pinned cwd, never a separately resolved leaf path.
# mv appends the source basename once; rename replaces a leaf symlink instead
# of traversing it. Verify firmware semantics in private state before stop.
_ddnsto_asus_publish() { mv -f "$1" .; }

_ddnsto_asus_probe_mv() (
    probe="$ASUS_ATTEMPT/mv-probe"
    mkdir "$probe" "$probe/source" "$probe/dest" "$probe/outside" || return 1
    printf probe > "$probe/source/leaf"
    ln -s "$probe/outside" "$probe/dest/leaf" || return 1
    cd -P "$probe/dest" || return 1
    _ddnsto_asus_publish "$probe/source/leaf" || return 1
    [ ! -L leaf ] && [ -f leaf ] && [ "$(cat leaf)" = probe ] || return 1
    [ ! -e "$probe/outside/leaf" ] || return 1
    mkdir "$probe/dest/directory" || return 1
    printf probe > "$probe/source/directory"
    if _ddnsto_asus_publish "$probe/source/directory" 2>/dev/null; then return 1; fi
    [ ! -e "$probe/dest/directory/directory" ]
)

ddnsto_asus_backup_plugin() (
    umask 077
    ddnsto_asus_private_dir "$ASUS_ATTEMPT" || return 1
    mkdir "$ASUS_ATTEMPT/backup" "$ASUS_ATTEMPT/changed" || return 1
    mkdir "$ASUS_ATTEMPT/backup/files" "$ASUS_ATTEMPT/backup/config" || return 1
    _ddnsto_asus_probe_mv || return 1
    for key in $(_ddnsto_asus_metadata_keys); do
        ddnsto_asus_get "$key" > "$ASUS_ATTEMPT/backup/config/$key" || return 1
    done
    for entry in $(_ddnsto_asus_plugin_files); do
        (
            _ddnsto_asus_plugin_cd "${entry%/*}" || exit 1
            leaf=${entry##*/}
            if [ -e "$leaf" ] || [ -L "$leaf" ]; then
                [ -L "$leaf" ] || [ -f "$leaf" ] || exit 1
                cp -pP "$leaf" "$ASUS_ATTEMPT/backup/files/$leaf" || exit 1
                [ -L "$ASUS_ATTEMPT/backup/files/$leaf" ] ||
                    ddnsto_asus_safe_file "$ASUS_ATTEMPT/backup/files/$leaf" || exit 1
            fi
        ) || return 1
    done
    if [ -L "$ASUS_STATE/current" ]; then
        previous=$(readlink -f "$ASUS_STATE/current") || return 1
        case "$previous" in "$ASUS_STATE"/*/runtime) ;; *) return 1 ;; esac
        ddnsto_asus_safe_file "$previous/ddnsto" &&
            ddnsto_asus_safe_file "$previous/service.sh" || return 1
        cp -pP "$ASUS_STATE/current" "$ASUS_ATTEMPT/backup/current" || return 1
    elif [ -e "$ASUS_STATE/current" ]; then return 1
    fi
    # Rollback may run ONLY reviewed bytes. Native originals remain complete in
    # backup even when they cannot be trusted to execute. Fail before stop if an
    # enabled legacy binary cannot be matched to this reviewed package.
    if [ ! -L "$ASUS_ATTEMPT/backup/current" ] &&
        [ "$(cat "$ASUS_ATTEMPT/backup/config/ddnsto_enable")" = 1 ]; then
        old="$ASUS_ATTEMPT/backup/files/ddnsto"
        ddnsto_asus_safe_file "$old" && cmp -s "$old" "$ASUS_ATTEMPT/payload/ddnsto" || {
            printf '%s\n' 'ASUS: enabled native binary is not reviewed recovery material' >&2
            return 1
        }
    fi
    # Prepare recovery before the first stop, including failures before install.
    _ddnsto_asus_prepare_runtime || return 1
    : > "$ASUS_ATTEMPT/backup/complete"
)

_ddnsto_asus_runtime() {
    cat <<'ASUS_RUNTIME'
#!/bin/sh
PATH=/usr/sbin:/usr/bin:/sbin:/bin
export PATH
unset ENV BASH_ENV CDPATH
umask 077
service_binary=/jffs/.ddnsto-installer/current/ddnsto

asus_service_get() { /usr/bin/dbus get "$1"; }

# pidof is only an enumerator. Root ownership, executable and process birth
# time are checked independently, immediately before each signal/probe.
asus_service_identity() (
    case "$1" in ''|*[!0-9]*|0|1) exit 1 ;; esac
    target=$(readlink "/proc/$1/exe") || exit 1
    case "$target" in
        /.koolshare/bin/ddnsto|/jffs/.koolshare/bin/ddnsto)
            [ "${2:-}" = legacy ] || exit 1 ;;
        *) wanted=$(readlink -f "$service_binary") || exit 1
            [ "$target" = "$wanted" ] || exit 1 ;;
    esac
    role=$(awk '
        $1=="Uid:" {u++; if (NF!=5 || $2!=0 || $3!=0 || $4!=0 || $5!=0) bad=1}
        $1=="PPid:" {p++; parent=$2}
        END {if (u!=1 || p!=1 || bad || parent !~ /^[0-9]+$/) exit 1; print parent}
    ' "/proc/$1/status") || exit 1
    birth=$(sed 's/^.*) //' "/proc/$1/stat" | awk 'NF>=20 && $20 ~ /^[0-9]+$/ {print $20}')
    [ -n "$birth" ] || exit 1
    printf '%s:%s:%s\n' "$target" "$role" "$birth"
)

asus_service_main() {
    main=
    for pid in $(pidof ddnsto 2>/dev/null); do
        ident=$(asus_service_identity "$pid") || return 1
        case "$ident" in *:1:*)
            [ -z "$main" ] || return 1
            main=$pid; main_identity=$ident ;;
        esac
    done
    [ -n "$main" ]
}

asus_service_running() {
    asus_service_main || return 1
    stable_pid=$main stable_identity=$main_identity
    for probe in 2 3; do
        sleep 1
        asus_service_main || return 1
        [ "$main" = "$stable_pid" ] && [ "$main_identity" = "$stable_identity" ] || return 1
    done
}

asus_service_stop() {
    # Include the legacy executable only for installer migration, never for UI.
    mains= children=
    for pid in $(pidof ddnsto 2>/dev/null); do
        ident=$(asus_service_identity "$pid" "${1:-}") || continue
        case "$ident" in *:1:*) mains="$mains $pid" ;; *) children="$children $pid" ;; esac
    done
    # Stop the supervisor first so it cannot respawn the WebDAV child. Recheck
    # identity at signal time (children may have become reparented meanwhile).
    for pid in $mains $children; do
        ident=$(asus_service_identity "$pid" "${1:-}") || continue
        [ "$(asus_service_identity "$pid" "${1:-}")" = "$ident" ] || return 1
        kill -TERM "$pid" 2>/dev/null || {
            [ "$(asus_service_identity "$pid" "${1:-}")" != "$ident" ] || return 1
        }
    done
    for probe in 1 2 3 4 5; do
        remaining=0
        # Unknown or inaccessible ddnsto PIDs are never signalled, but prevent
        # replacement/startup. Otherwise migration could launch duplicates.
        for pid in $(pidof ddnsto 2>/dev/null); do remaining=1; done
        [ "$remaining" = 0 ] && return 0
        sleep 1
    done
    # No broad killall or forced kill. A resistant process blocks replacement.
    return 1
}

asus_service_start() {
    [ "$(asus_service_get ddnsto_enable)" = 1 ] || return 0
    asus_service_main && return 0
    [ -z "$(pidof ddnsto 2>/dev/null)" ] || return 1
    token=$(asus_service_get ddnsto_token) || return 1
    case "$token" in ''|*[!a-zA-Z0-9_-]*) return 1 ;; esac
    enabled=$(asus_service_get ddnsto_feat_enabled) || return 1
    user=$(asus_service_get ddnsto_feat_username) || return 1
    pass=$(asus_service_get ddnsto_feat_password) || return 1
    port=$(asus_service_get ddnsto_feat_port) || return 1
    disk=$(asus_service_get ddnsto_feat_disk_path_selected) || return 1
    set -- -u "$token" -d
    if [ "$enabled" = 1 ] && [ -n "$user" ] && [ -n "$pass" ] && [ -n "$port" ]; then
        case "$port" in *[!0-9]*|'') return 1 ;; esac
        [ "${#port}" -le 5 ] && [ "$port" -gt 0 ] && [ "$port" -le 65535 ] || return 1
        set -- "$@" -n "$user" -k "$pass" -p "$port" -s "${disk:-/}"
    fi
    "$service_binary" "$@" >/dev/null 2>&1
}

asus_service_json() {
    # Escape every control byte representable in shell strings, without eval.
    LC_ALL=C awk 'BEGIN {printf "\""; for(i=1;i<32;i++) ctrl[sprintf("%c",i)]=i}
        {if(NR>1) printf "\\n"; for(i=1;i<=length($0);i++) {
            c=substr($0,i,1)
            if(c=="\\" || c=="\"") printf "\\%s",c
            else if(c in ctrl) printf "\\u%04x",ctrl[c]
            else printf "%s",c
        }} END {printf "\""}'
}

asus_service_response() {
    case "$1" in ''|*[!0-9]*) return 1 ;; esac
    [ "${#1}" -le 16 ] || return 1
    curl --noproxy '*' --connect-timeout 2 --max-time 5 -fsS \
        -H 'Content-Type: application/json' --data-binary "$2" \
        "http://127.0.0.1:3030/_resp/$1" >/dev/null
}

asus_service_router_id() (
    # config.go prints "%s %s\n", VERSION, RouterId for -w and exits before
    # connecting. identity/routerid.go derives ASUS IDs as 12 lowercase hex
    # digits. Never run the writable software-center binary or vendor scripts.
    query=/jffs/.ddnsto-installer/router-query.lock
    mkdir -m 700 "$query" 2>/dev/null || exit 1
    child=
    cleanup_query() {
        if [ -n "$child" ]; then
            kill -KILL "$child" 2>/dev/null || :
            wait "$child" 2>/dev/null || :
        fi
        rm -f "$query/output"
        rmdir "$query" 2>/dev/null || :
    }
    trap cleanup_query 0
    trap 'exit 1' 1 2 3 15
    # -f is in 512-byte or 1024-byte units across supported shells. Either
    # cap is <=1 KiB. Reject >128 bytes as well; no output reaches shell eval.
    (ulimit -c 0 && ulimit -f 1 && exec "$service_binary" -w) > "$query/output" 2>/dev/null &
    child=$!
    for probe in 1 2 3; do
        sleep 1
        kill -0 "$child" 2>/dev/null || break
    done
    # This PID is our directly spawned query, never a daemon discovered by name.
    if kill -0 "$child" 2>/dev/null; then exit 1; fi
    wait "$child" 2>/dev/null; result=$?
    child=
    [ "$result" = 0 ] || exit 1
    [ "$(wc -c < "$query/output")" -le 128 ] || exit 1
    LC_ALL=C awk '
        NR==1 && NF==2 && $1 ~ /^[0-9]+\.[0-9]+\.[0-9]+$/ &&
            length($2)==12 && $2 ~ /^[0-9a-f]+$/ { id=$2; valid=1 }
        END { if(NR!=1 || !valid) exit 1; print id }
    ' "$query/output"
)

asus_service_plugin_cd() {
    case "$1" in bin|scripts|init.d|webs|res) ;; *) return 1 ;; esac
    cd -P /jffs || return 1
    [ ! -L .koolshare ] && cd -P .koolshare || return 1
    [ "$(pwd -P)" = /jffs/.koolshare ] || return 1
    [ ! -L "$1" ] && cd -P "$1" || return 1
    [ "$(pwd -P)" = "/jffs/.koolshare/$1" ]
}

asus_service_owned_leaf() {
    case "$1" in Module_ddnsto.asp|icon-ddnsto.png)
        [ ! -L "./$1" ] && [ -f "./$1" ] &&
            cmp -s "./$1" "/jffs/.ddnsto-installer/current/$1" ;;
        *) [ -L "./$1" ] &&
            [ "$(readlink "./$1")" = "/jffs/.ddnsto-installer/current/$1" ] ;;
    esac
}

asus_service_uninstall() {
    # Explicit software-center uninstall only. Keep protected runtime and all
    # original backups; never call a vendor hook or enumerate wildcard paths.
    owned='bin/ddnsto scripts/ddnsto_config.sh scripts/ddnsto_status.sh scripts/uninstall_ddnsto.sh init.d/S70ddnsto.sh webs/Module_ddnsto.asp res/icon-ddnsto.png'
    for entry in $owned; do
        (asus_service_plugin_cd "${entry%/*}" &&
            asus_service_owned_leaf "${entry##*/}") || {
            printf '%s\n' 'ASUS: uninstall refused: plugin file ownership changed' >&2
            return 1
        }
    done
    asus_service_stop || return 1
    for entry in $owned; do
        (
            asus_service_plugin_cd "${entry%/*}" || exit 1
            leaf=${entry##*/}
            asus_service_owned_leaf "$leaf" || exit 1
            rm -f "./$leaf"
        ) || return 1
    done
    for key in ddnsto_token ddnsto_enable ddnsto_version ddnsto_client_version \
        ddnsto_feat_enabled ddnsto_feat_username ddnsto_feat_password \
        ddnsto_feat_port ddnsto_feat_disk_path_selected \
        softcenter_module_ddnsto_version softcenter_module_ddnsto_install \
        softcenter_module_ddnsto_name softcenter_module_ddnsto_title \
        softcenter_module_ddnsto_description; do
        /usr/bin/dbus remove "$key" || return 1
    done
}

asus_service_status() {
    request=$1
    case "$request" in ''|*[!0-9]*) return 1 ;; esac
    [ "${#request}" -le 16 ] || return 1
    state=0 feat=0 pidtext=
    if asus_service_main; then
        state=1; pidtext=$main
        for pid in $(pidof ddnsto 2>/dev/null); do
            ident=$(asus_service_identity "$pid") || continue
            case "$ident" in *:"$main":*) feat=1 ;; esac
        done
    fi
    version=$(asus_service_get ddnsto_version | asus_service_json) || return 1
    username=$(asus_service_get ddnsto_feat_username | asus_service_json) || return 1
    port=$(asus_service_get ddnsto_feat_port | asus_service_json) || return 1
    router_id=$(asus_service_router_id) || router_id=
    asus_service_response "$request" "{\"version\":$version,\"status\":$state,\"router_id\":\"$router_id\",\"pid\":\"$pidtext\",\"feat\":{\"status\":\"$feat\",\"username\":$username,\"port\":$port,\"disk_path\":\"/webdav/\"}}"
}

# UI/autostart shares the installer lock. The trusted installer already owns
# it and uses explicit internal operations; status is read-only.
case "${1:-}" in
    start|stop|config|uninstall)
        mkdir -m 700 /jffs/.ddnsto-installer/install.lock 2>/dev/null || exit 16
        trap 'rmdir /jffs/.ddnsto-installer/install.lock 2>/dev/null || :' 0
        trap 'exit 1' 1 2 3 15 ;;
esac
case "${1:-}" in
    library) ;; # private installer/test source use; performs no action
    start|installer-start) asus_service_start ;;
    stop) asus_service_stop ;;
    migrate-stop) asus_service_stop legacy ;;
    running) asus_service_running ;;
    status) asus_service_status "${2:-}" ;;
    uninstall) asus_service_uninstall ;;
    config)
        case "${2:-}" in ''|*[!0-9]*) exit 2 ;; esac
        [ "${#2}" -le 16 ] || exit 2
        result=0
        asus_service_stop && asus_service_start || result=1
        asus_service_response "$2" "$2" || exit 1
        exit "$result" ;;
    *) exit 2 ;;
esac
ASUS_RUNTIME
}

_ddnsto_asus_prepare_runtime() (
    umask 077
    mkdir "$ASUS_ATTEMPT/runtime" || return 1
    ddnsto_asus_safe_file "$ASUS_ATTEMPT/payload/ddnsto" || return 1
    cp "$ASUS_ATTEMPT/payload/ddnsto" "$ASUS_ATTEMPT/runtime/ddnsto" || return 1
    chmod 700 "$ASUS_ATTEMPT/runtime/ddnsto" || return 1
    _ddnsto_asus_runtime > "$ASUS_ATTEMPT/runtime/service.sh" || return 1
    chmod 700 "$ASUS_ATTEMPT/runtime/service.sh" || return 1
    pins=$(ddnsto_asus_package "$ASUS_CHANNEL") || return 1
    printf '%s\n' "$pins" > "$ASUS_ATTEMPT/runtime/source-pin" || return 1
    digest=$(ddnsto_asus_hash "$ASUS_ATTEMPT/runtime/ddnsto") || return 1
    printf '%s\n' "$digest" > "$ASUS_ATTEMPT/runtime/binary.sha256" || return 1
)

# Read-only fast path, called after main's storage preflight and snapshot.
# No execution or sourcing of an installed hook; no new files or directories.
ddnsto_asus_reusable() (
    [ "$(ddnsto_asus_get ddnsto_version)" = "$(ddnsto_asus_version "$ASUS_CHANNEL")" ] || return 1
    [ -L "$ASUS_STATE/current" ] || return 1
    runtime=$(readlink -f "$ASUS_STATE/current") || return 1
    case "$runtime" in "$ASUS_STATE"/*/runtime) ;; *) return 1 ;; esac
    for name in ddnsto service.sh source-pin binary.sha256 \
        ddnsto_config.sh ddnsto_status.sh uninstall_ddnsto.sh S70ddnsto.sh \
        Module_ddnsto.asp icon-ddnsto.png; do
        ddnsto_asus_safe_file "$runtime/$name" || return 1
    done
    [ -x "$runtime/ddnsto" ] || return 1
    pins=$(ddnsto_asus_package "$ASUS_CHANNEL") || return 1
    printf '%s\n' "$pins" | cmp -s "$runtime/source-pin" - || return 1
    digest=$(ddnsto_asus_hash "$runtime/ddnsto") || return 1
    printf '%s\n' "$digest" | cmp -s "$runtime/binary.sha256" - || return 1
    _ddnsto_asus_runtime | cmp -s "$runtime/service.sh" - || return 1
    for kind in config status uninstall init; do
        case "$kind" in config) leaf=ddnsto_config.sh ;; status) leaf=ddnsto_status.sh ;;
            uninstall) leaf=uninstall_ddnsto.sh ;; init) leaf=S70ddnsto.sh ;; esac
        _ddnsto_asus_bridge "$kind" | cmp -s "$runtime/$leaf" - || return 1
    done
    for entry in $(_ddnsto_asus_plugin_files); do
        (
            _ddnsto_asus_plugin_cd "${entry%/*}" || exit 1
            leaf=${entry##*/}
            case "$leaf" in Module_ddnsto.asp|icon-ddnsto.png)
                [ ! -L "$leaf" ] && [ -f "$leaf" ] && cmp -s "$leaf" "$runtime/$leaf" ;;
                *) [ -L "$leaf" ] && [ "$(readlink "$leaf")" = "$ASUS_STATE/current/$leaf" ] ;;
            esac
        ) || return 1
    done
)

_ddnsto_asus_bridge() {
    printf '%s\n' '#!/bin/sh' 'PATH=/usr/sbin:/usr/bin:/sbin:/bin' 'export PATH' \
        'unset ENV BASH_ENV CDPATH'
    case "$1" in
        config) printf '%s\n' 'case "${1:-}" in start|stop) action=$1; shift ;; *) action=config ;; esac' \
            'exec /bin/sh /jffs/.ddnsto-installer/current/service.sh "$action" "$@"' ;;
        status) printf '%s\n' 'exec /bin/sh /jffs/.ddnsto-installer/current/service.sh status "$@"' ;;
        uninstall) printf '%s\n' 'exec /bin/sh /jffs/.ddnsto-installer/current/service.sh uninstall' ;;
        init) printf '%s\n' 'case "${1:-start}" in start|stop) ;; *) exit 2 ;; esac' \
            'exec /bin/sh /jffs/.ddnsto-installer/current/service.sh "${1:-start}"' ;;
    esac
}

ddnsto_asus_install_plugin() (
    umask 077
    [ -f "$ASUS_ATTEMPT/backup/complete" ] || return 1
    ddnsto_asus_safe_file "$ASUS_ATTEMPT/runtime/ddnsto" &&
        ddnsto_asus_safe_file "$ASUS_ATTEMPT/runtime/service.sh" || return 1
    for name in Module_ddnsto.asp icon-ddnsto.png; do
        ddnsto_asus_safe_file "$ASUS_ATTEMPT/payload/$name" || return 1
        cp "$ASUS_ATTEMPT/payload/$name" "$ASUS_ATTEMPT/runtime/$name" || return 1
        chmod 644 "$ASUS_ATTEMPT/runtime/$name" || return 1
    done
    _ddnsto_asus_bridge config > "$ASUS_ATTEMPT/runtime/ddnsto_config.sh" || return 1
    _ddnsto_asus_bridge status > "$ASUS_ATTEMPT/runtime/ddnsto_status.sh" || return 1
    _ddnsto_asus_bridge init > "$ASUS_ATTEMPT/runtime/S70ddnsto.sh" || return 1
    _ddnsto_asus_bridge uninstall > "$ASUS_ATTEMPT/runtime/uninstall_ddnsto.sh" || return 1
    chmod 755 "$ASUS_ATTEMPT/runtime/ddnsto_config.sh" \
        "$ASUS_ATTEMPT/runtime/ddnsto_status.sh" "$ASUS_ATTEMPT/runtime/S70ddnsto.sh" \
        "$ASUS_ATTEMPT/runtime/uninstall_ddnsto.sh" || return 1
    mkdir "$ASUS_ATTEMPT/publish" || return 1
    ln -s "$ASUS_ATTEMPT/runtime" "$ASUS_ATTEMPT/publish/current" || return 1
    : > "$ASUS_ATTEMPT/changed/current"
    (cd -P "$ASUS_STATE" && _ddnsto_asus_publish "$ASUS_ATTEMPT/publish/current") || return 1
    for entry in $(_ddnsto_asus_plugin_files); do
        (
            _ddnsto_asus_plugin_cd "${entry%/*}" || exit 1
            leaf=${entry##*/}
            # Static UI files must remain readable by the firmware HTTP user.
            # Copy them to the anchored destination; protected runtime stays 0700.
            case "$leaf" in Module_ddnsto.asp|icon-ddnsto.png)
                cp "$ASUS_ATTEMPT/runtime/$leaf" "$ASUS_ATTEMPT/publish/$leaf" || exit 1
                chmod 644 "$ASUS_ATTEMPT/publish/$leaf" || exit 1 ;;
                *) ln -s "$ASUS_STATE/current/$leaf" "$ASUS_ATTEMPT/publish/$leaf" || exit 1 ;;
            esac
            : > "$ASUS_ATTEMPT/changed/$leaf"
            _ddnsto_asus_publish "$ASUS_ATTEMPT/publish/$leaf"
        ) || return 1
    done
    for key in ddnsto_version ddnsto_client_version softcenter_module_ddnsto_version \
        softcenter_module_ddnsto_install softcenter_module_ddnsto_name \
        softcenter_module_ddnsto_title softcenter_module_ddnsto_description; do
        case "$key" in
            *_version) value=$(ddnsto_asus_version "$ASUS_CHANNEL") || return 1 ;; *_install) value=1 ;;
            *_name) value=ddnsto ;; *_title) value=DDNSTO ;;
            *_description) value='DDNSTO remote access' ;;
        esac
        : > "$ASUS_ATTEMPT/changed/$key"
        ddnsto_asus_set "$key" "$value" || return 1
    done
)

# Always emit a fresh protected runner, including before initial installation.
_ddnsto_asus_service_call() (
    umask 077
    ddnsto_asus_private_dir "$ASUS_ATTEMPT" || return 1
    runner=$(ddnsto_asus_mktemp "$ASUS_ATTEMPT") || return 1
    _ddnsto_asus_runtime > "$runner/service.sh" || return 1
    /bin/sh "$runner/service.sh" "$1"
)
ddnsto_asus_stop() { _ddnsto_asus_service_call migrate-stop; }
ddnsto_asus_start() { _ddnsto_asus_service_call installer-start; }
ddnsto_asus_running() { _ddnsto_asus_service_call running; }

ddnsto_asus_restore_plugin() (
    umask 077
    [ -f "$ASUS_ATTEMPT/backup/complete" ] || return 1
    ddnsto_asus_stop || return 1
    restore=$(ddnsto_asus_mktemp "$ASUS_ATTEMPT") || return 1
    for entry in $(_ddnsto_asus_plugin_files); do
        (
            leaf=${entry##*/}
            [ -f "$ASUS_ATTEMPT/changed/$leaf" ] || exit 0
            _ddnsto_asus_plugin_cd "${entry%/*}" || exit 1
            saved="$ASUS_ATTEMPT/backup/files/$leaf"
            if [ -e "$saved" ] || [ -L "$saved" ]; then
                cp -pP "$saved" "$restore/$leaf" || exit 1
                _ddnsto_asus_publish "$restore/$leaf" || exit 1
            else
                rm -f "./$leaf" || exit 1
            fi
        ) || return 1
    done
    recovery_conflict=0
    for key in $(_ddnsto_asus_metadata_keys); do
        [ -f "$ASUS_ATTEMPT/changed/$key" ] || continue
        case "$key" in ddnsto_token|ddnsto_enable)
            # Main journals the intended literal value BEFORE setting dbus.
            # Never overwrite account edits made outside our transaction.
            expected=$(cat "$ASUS_ATTEMPT/changed/$key") || return 1
            live=$(ddnsto_asus_get "$key") || return 1
            if [ "$live" != "$expected" ]; then
                recovery_conflict=1
                continue
            fi ;;
        esac
        value=$(cat "$ASUS_ATTEMPT/backup/config/$key") || return 1
        ddnsto_asus_set "$key" "$value" || return 1
    done
    if [ -f "$ASUS_ATTEMPT/changed/current" ]; then
        if [ -L "$ASUS_ATTEMPT/backup/current" ]; then
            cp -pP "$ASUS_ATTEMPT/backup/current" "$restore/current" || return 1
            (cd -P "$ASUS_STATE" && _ddnsto_asus_publish "$restore/current") || return 1
        elif [ "$(cat "$ASUS_ATTEMPT/backup/config/ddnsto_enable")" != 1 ]; then
            rm -f "$ASUS_STATE/current" || return 1
        fi
        # For native rollback the reviewed runtime remains available, while
        # original plugin files are restored byte-for-byte (never executed).
    fi
    if [ "$recovery_conflict" = 1 ]; then
        printf '%s\n' 'ASUS: recovery refused: concurrent account/enable change; external values preserved' >&2
        return 1
    fi
    if [ "$(cat "$ASUS_ATTEMPT/backup/config/ddnsto_enable")" = 1 ]; then
        if [ ! -L "$ASUS_STATE/current" ]; then
            ln -s "$ASUS_ATTEMPT/runtime" "$restore/current" || return 1
            (cd -P "$ASUS_STATE" && _ddnsto_asus_publish "$restore/current") || return 1
        fi
        ddnsto_asus_start && ddnsto_asus_running || return 1
    fi
)

# Generated from templates/asus-transaction.sh.in and platform-releases.json; edit those sources, then run scripts/build-entrypoints.py.
# Controlled transaction. OS/package/service boundaries live in ASUS adapters.
# No vendor install.sh, uninstall.sh, base.sh or dbus export is executed.
ddnsto_asus_identity() {
    if [ "$#" = 2 ]; then
        asus_existing_token=$1 asus_version=$2
    else
        asus_existing_token=$(ddnsto_asus_get ddnsto_token) || return 2
        asus_version=$(ddnsto_asus_get ddnsto_version) || return 2
    fi
    [ -z "$asus_existing_token" ] || [ "$asus_existing_token" = "$TOKEN" ] || {
        ddnsto_flow_error E_ACCOUNT '插件属于其他账号，未执行换绑' '请使用原账号重新复制命令'; return 2;
    }
    if [ -n "$asus_version" ]; then
        asus_order=$(ddnsto_version_order "$asus_version" "$(ddnsto_asus_version "$ASUS_CHANNEL")") || asus_order=unknown
        case "$asus_order" in -1|0) ;; *)
            ddnsto_flow_error E_VERSION '插件版本更新或无法识别，未覆盖现有版本' '请使用对应版本安装器；不会降级'; return 2 ;;
        esac
        [ -n "$asus_existing_token" ] || {
            ddnsto_flow_error E_ACCOUNT '已安装插件缺少账号信息，未修改配置' '请先在软件中心检查 Token'; return 2;
        }
    fi
}

ddnsto_asus_checkpoint() {
    [ -z "${ASUS_CANCEL:-}" ] || [ ! -f "$ASUS_CANCEL" ] || {
        ddnsto_flow_error E_CANCELLED '安装已取消，正在完成必要恢复' '请等待当前命令结束后检查状态'; return 143;
    }
}

ddnsto_asus_snapshot_config() {
    mkdir "$ASUS_ATTEMPT/config" || return 12
    for key in ddnsto_token ddnsto_enable ddnsto_version ddnsto_client_version \
        ddnsto_feat_enabled ddnsto_feat_username ddnsto_feat_password \
        ddnsto_feat_port ddnsto_feat_disk_path_selected; do
        ddnsto_asus_get "$key" > "$ASUS_ATTEMPT/config/$key" || return 12
    done
}

ddnsto_asus_config_unchanged() {
    for key in ddnsto_token ddnsto_enable ddnsto_version ddnsto_client_version \
        ddnsto_feat_enabled ddnsto_feat_username ddnsto_feat_password \
        ddnsto_feat_port ddnsto_feat_disk_path_selected; do
        ddnsto_asus_get "$key" > "$ASUS_ATTEMPT/compare" || return 12
        cmp -s "$ASUS_ATTEMPT/config/$key" "$ASUS_ATTEMPT/compare" || return 2
    done
}

ddnsto_asus_ensure_locked() (
    umask 077
    ddnsto_asus_preflight || exit $?
    case "$TOKEN" in ''|*[!a-zA-Z0-9_-]*)
        ddnsto_flow_error E_TOKEN 'Token 格式无效' '请从控制台重新复制'; exit 2 ;;
    esac
    ddnsto_asus_busy || { ddnsto_flow_error E_BUSY '软件中心正在安装其他插件' '请等待软件中心任务结束'; exit 16; }
    ddnsto_asus_identity || exit $?
    ASUS_ATTEMPT=$(ddnsto_asus_mktemp "$ASUS_STATE") || exit 12
    # Keep the private evidence/backup on both success and failure. Never clean
    # arbitrary /tmp/ddnsto* paths; no credentials reach the diagnostic stream.
    ddnsto_asus_snapshot_config || exit $?
    ddnsto_asus_identity "$(cat "$ASUS_ATTEMPT/config/ddnsto_token")" "$(cat "$ASUS_ATTEMPT/config/ddnsto_version")" || exit $?
    ddnsto_asus_checkpoint || exit $?
    if [ "$asus_version" = "$(ddnsto_asus_version "$ASUS_CHANNEL")" ] && [ "$(cat "$ASUS_ATTEMPT/config/ddnsto_enable")" = 1 ] &&
        ddnsto_asus_reusable && ddnsto_asus_running; then
        ddnsto_asus_config_unchanged && ddnsto_asus_checkpoint || exit 2
        ddnsto_flow_note installed
        ddnsto_flow_note starting
        ddnsto_flow_note started
        exit 0
    fi
    ddnsto_asus_fetch "$ASUS_ATTEMPT/package.tar.gz" || {
        case "${ASUS_FETCH_FAILURE:-E_DOWNLOAD}" in
            E_PACKAGE_CHANGED) ddnsto_flow_error E_PACKAGE_CHANGED '下载包与安装器审核的版本、大小或摘要不一致，现有服务未停止' '下载站可能已更新同名插件包；请反馈渠道与安装器版本，等待更新安装器，不要关闭校验' || : ;;
            E_INSTALL_TOOL) ddnsto_flow_error E_INSTALL_TOOL '安装工具准备或校验失败，现有服务未停止' '请检查安装工具下载源和私有缓存目录' || : ;;
            *) ddnsto_flow_error E_DOWNLOAD '插件 HTTPS 下载失败，现有服务未停止' '请检查设备联网及插件下载地址后重试' || : ;;
        esac
        exit 11;
    }
    ddnsto_asus_extract "$ASUS_ATTEMPT/package.tar.gz" "$ASUS_ATTEMPT/payload" "$ASUS_CHANNEL" "$ASUS_ARCH" || {
        ddnsto_flow_error E_PACKAGE '插件包结构或平台标记不符合审核记录' '请联系发布者检查安装包，未执行包内脚本'; exit 11;
    }
    ddnsto_asus_checkpoint || exit $?
    ddnsto_asus_busy && ddnsto_asus_config_unchanged || {
        ddnsto_flow_error E_CONFIG '下载期间软件中心或配置发生变化' '请稍后重新执行，未覆盖修改'; exit 2;
    }
    ddnsto_asus_backup_plugin || {
        ddnsto_flow_error E_BACKUP '无法安全备份现有插件' '请检查存储和插件文件，未停止服务'; exit 12;
    }
    changed=0
    finish_asus() {
        result=$?
        trap - EXIT HUP INT TERM
        if [ "$result" != 0 ] && [ "$changed" = 1 ]; then
            if ! ddnsto_asus_restore_plugin; then
                ddnsto_flow_error E_RECOVERY '安装失败且恢复未完成，已保留私有备份' "请检查 $ASUS_ATTEMPT" || :
            fi
        fi
        exit "$result"
    }
    trap finish_asus EXIT
    trap 'exit 129' HUP
    trap 'exit 130' INT
    trap 'exit 143' TERM
    ddnsto_asus_checkpoint || exit $?
    ddnsto_flow_note installing
    changed=1
    ddnsto_asus_stop || { ddnsto_flow_error E_STOP '未确认旧进程停止，未覆盖文件' '请检查客户端进程'; exit 13; }
    ddnsto_asus_install_plugin || {
        ddnsto_flow_error E_PACKAGE '插件文件安装失败，正在尝试恢复' "备份位于 $ASUS_ATTEMPT"; exit 11;
    }
    ddnsto_asus_checkpoint || exit $?
    # Only initialize an empty account. Existing feature settings are untouched.
    [ "$(ddnsto_asus_get ddnsto_token)" = "$asus_existing_token" ] || {
        ddnsto_flow_error E_ACCOUNT '安装期间账号发生变化，不覆盖新配置' '请检查软件中心账号后重试'; exit 2;
    }
    if [ -z "$asus_existing_token" ]; then
        printf '%s' "$TOKEN" > "$ASUS_ATTEMPT/changed/ddnsto_token" || exit 12
        ddnsto_asus_set ddnsto_token "$TOKEN" || exit 12
    fi
    printf '1' > "$ASUS_ATTEMPT/changed/ddnsto_enable" || exit 12
    ddnsto_asus_set ddnsto_enable 1 || exit 12
    [ "$(ddnsto_asus_get ddnsto_token)" = "$TOKEN" ] || {
        ddnsto_flow_error E_ACCOUNT '启动前账号发生变化，不覆盖新配置' '请停止并发修改后重试'; exit 2;
    }
    ddnsto_flow_note installed
    ddnsto_flow_note starting
    ddnsto_asus_start && ddnsto_asus_running || {
        ddnsto_flow_error E_START '插件安装后未确认稳定启动，正在尝试恢复' "请检查私有备份 $ASUS_ATTEMPT"; exit 13;
    }
    ddnsto_asus_checkpoint || exit $?
    [ "$(ddnsto_asus_get ddnsto_token)" = "$TOKEN" ] || {
        ddnsto_flow_error E_ACCOUNT '启动期间账号发生变化，不能确认安装成功' '请停止并发修改后检查软件中心配置'; exit 2;
    }
    changed=0
    ddnsto_flow_note started
)

# ASUS appliance adapter. Never dispatch through the generic Linux installer.
ddnsto_asus_get() { /usr/bin/dbus get "$1"; }
ddnsto_asus_set() { /usr/bin/dbus set "$1=$2"; }

ddnsto_asus_busy() {
    [ -z "$(ddnsto_asus_get softcenter_installing_name)" ] &&
        [ -z "$(ddnsto_asus_get softcenter_installing_todo)" ]
}

ddnsto_asus_facts() {
    [ -x /bin/nvram ] && [ -x /usr/bin/dbus ] && [ -d /koolshare ] || {
        ddnsto_flow_error E_PLATFORM '需要兼容的华硕软件中心固件' '不会自动刷机或安装软件中心'; return 2;
    }
    asus_model=$(/bin/nvram get odmpid)
    [ -n "$asus_model" ] || asus_model=$(/bin/nvram get productid)
    ASUS_ARCH=$(uname -m)
    ASUS_CHANNEL=$(ddnsto_asus_channel "$asus_model" "$(uname -r)" "$ASUS_ARCH" "$(/bin/nvram get sc_url)") || {
        ddnsto_flow_error E_PLATFORM '无法安全确定华硕插件渠道或处理器兼容性' '请核对软件中心来源和机型'; return 2;
    }
}

ddnsto_asus_preflight() {
    # Do not load plugin-supplied commands or exported shell expressions.
    PATH=/usr/sbin:/usr/bin:/sbin:/bin; export PATH
    ddnsto_asus_facts || return $?
    ddnsto_asus_storage || { ddnsto_flow_error E_STORAGE '华硕私有目录不安全或不可写' '请检查 /jffs 挂载及剩余空间'; return 12; }
    for tool in awk openssl curl tar cmp wc readlink df; do
        ddnsto_asus_has "$tool" || { ddnsto_flow_error E_DEPENDENCY '固件缺少安装校验工具' "缺少 $tool，请通过软件中心手动安装"; return 2; }
    done
    asus_available=$(df -Pk /jffs | awk 'NR==2 { print $4 }')
    case "$asus_available" in ''|*[!0-9]*) return 12 ;; esac
    [ "$asus_available" -ge 98304 ] || {
        ddnsto_flow_error E_SPACE '安装及恢复备份需要至少 96 MiB 可用空间' '请释放 JFFS 空间后重试，不会删除现有插件'; return 12;
    }
}

ddnsto_asus_transport() (
    # Reuse the audited bounded HTTPS transport without changing other shells.
    if ! type command >/dev/null 2>&1; then
        command() { [ "$1" = -v ] && [ "$#" = 2 ] && type "$2"; }
    fi
    ddnsto_https_fetch "$@"
)

ddnsto_asus_native() {
    umask 077
    # Legacy ASUS ash lacks command. Shared metadata/hash discovery uses only
    # command -v; keep this bounded compatibility helper in the ASUS worker.
    if ! type command >/dev/null 2>&1; then
        command() { [ "$1" = -v ] && [ "$#" = 2 ] && type "$2"; }
    fi
    case "$ASUS_ARCH" in aarch64) ZSETUP_ARCH=aarch64 ;; armv7l) ZSETUP_ARCH=armv7 ;; *) return 2 ;; esac
    bootstrap_arch || return $?
    native_metadata=$(ddnsto_asus_mktemp "$ASUS_STATE") || return 12
    native_metadata_rc=0
    fetch_bootstrap_metadata https "$native_metadata/stable" "$native_metadata/SHA256SUMS" || native_metadata_rc=$?
    rm -f "$native_metadata/stable" "$native_metadata/SHA256SUMS"
    rmdir "$native_metadata" || return 12
    [ "$native_metadata_rc" = 0 ] || return "$native_metadata_rc"
    case "$EXPECTED_SHA256" in ''|*[!0-9a-f]*) return 11 ;; esac
    [ "${#EXPECTED_SHA256}" = 64 ] || return 11
    native_cache=$ASUS_STATE/native-$RESCUE_VERSION-$ZSETUP_ARCH
    ddnsto_asus_private_dir "$native_cache" || return 12
    ASUS_ZSETUP=$native_cache/zsetup
    if [ -e "$ASUS_ZSETUP" ] || [ -L "$ASUS_ZSETUP" ]; then
        ddnsto_asus_safe_file "$ASUS_ZSETUP" && [ -x "$ASUS_ZSETUP" ] &&
            [ "$(ddnsto_asus_hash "$ASUS_ZSETUP")" = "$EXPECTED_SHA256" ] || return 11
        return 0
    fi
    native_dir=$(ddnsto_asus_mktemp "$native_cache") || return 12
    native_code=0
    ddnsto_asus_transport "https://fw.koolcenter.com/binary/zsetup/$RESCUE_VERSION/zsetup-linux-$ZSETUP_ARCH" "$native_dir/zsetup" 16777216 || native_code=11
    if [ "$native_code" = 0 ]; then
        [ "$(ddnsto_asus_hash "$native_dir/zsetup")" = "$EXPECTED_SHA256" ] || native_code=11
    fi
    if [ "$native_code" = 0 ]; then
        chmod 700 "$native_dir/zsetup" && (cd "$native_cache" && mv -f "$native_dir/zsetup" .) || native_code=12
    fi
    rm -f "$native_dir/zsetup"
    rmdir "$native_dir" || return 12
    return "$native_code"
}

ddnsto_asus_fetch() {
    ASUS_FETCH_FAILURE=E_DOWNLOAD
    package_facts=$(ddnsto_asus_package "$ASUS_CHANNEL") || return 2
    set -- "$1" $package_facts
    asus_output=$1 asus_url=$2 asus_size=$5 asus_digest=$6
    if [ "$ASUS_CHANNEL" = armsoft ]; then
        # Explicitly approved Linux 2.6 compatibility path. Never unverified
        # execution or silent fallback after a modern native download fails.
        ddnsto_asus_transport "$asus_url" "$asus_output" "$asus_size" || return 11
        [ "$(wc -c < "$asus_output")" -eq "$asus_size" ] &&
            [ "$(ddnsto_asus_hash "$asus_output")" = "$asus_digest" ] || { ASUS_FETCH_FAILURE=E_PACKAGE_CHANGED; return 11; }
    else
        ddnsto_asus_native || { ASUS_FETCH_FAILURE=E_INSTALL_TOOL; return 11; }
        # The pinned native verifies digest AND exact size before publication.
        # No copy/privilege boundary follows this call: do not rehash the same
        # private file with a second implementation. Bootstrap trust and the
        # package-content validation in ddnsto_asus_extract remain unchanged.
        # Do not expose arbitrary native stderr. Classify its fixed integrity
        # diagnostic; only bounded static advice reaches the user/events.
        if asus_fetch_message=$("$ASUS_ZSETUP" download -o "$asus_output" --sha256 "$asus_digest" \
            --size "$asus_size" --max-bytes "$asus_size" --min-free-bytes 8388608 "$asus_url" 2>&1); then
            unset asus_fetch_message
        else
            case "$asus_fetch_message" in *'integrity check failed'*) ASUS_FETCH_FAILURE=E_PACKAGE_CHANGED ;; esac
            unset asus_fetch_message
            return 11
        fi
    fi
}

ddnsto_asus_ensure() {
    ddnsto_asus_preflight || return $?
    mkdir -m 700 "$ASUS_STATE/install.lock" 2>/dev/null || {
        ddnsto_flow_error E_BUSY '另一安装或恢复任务持有华硕安装锁' '请确认任务结束后再处理残留锁'; return 16;
    }
    ASUS_CANCEL=$ASUS_STATE/install.lock/cancel
    asus_cancel_rc=0 asus_worker= asus_worker_rc=0
    # Cancel at transaction checkpoints, then join recovery. Killing only an
    # intermediate shell can orphan its installer or release the lock too early.
    trap 'asus_cancel_rc=129; : > "$ASUS_CANCEL"' HUP
    trap 'asus_cancel_rc=130; : > "$ASUS_CANCEL"' INT
    trap 'asus_cancel_rc=143; : > "$ASUS_CANCEL"' TERM
    ddnsto_asus_ensure_locked &
    asus_worker=$!
    while :; do
        asus_worker_rc=0
        wait "$asus_worker" || asus_worker_rc=$?
        kill -0 "$asus_worker" 2>/dev/null || break
    done
    trap - HUP INT TERM
    rm -f "$ASUS_CANCEL"
    rmdir "$ASUS_STATE/install.lock" || return 16
    [ "$asus_cancel_rc" = 0 ] || return "$asus_cancel_rc"
    return "$asus_worker_rc"
}

DDNSTO_INSTALLER_VERSION=0.4.11
installer_privileged_program() {
cat <<'ZSETUP_PRIVATE_ROOT_PROGRAM'
set -eu
if [ -z "${ZSETUP_CA_FILE:-}" ]; then unset ZSETUP_CA_FILE; fi
status() { printf '%s\n' "$*" >&2; }
# Shared Linux installer policy. Native facts come only from canonical Rust
# zsetup; this file does not download, execute metadata or install packages.

installer_storage_error() { printf 'Installer storage: %s\n' "$*" >&2; }

installer_valid_directory() {
    case "$1" in
        /*) ;;
        *) installer_storage_error 'directory must be absolute'; return 2 ;;
    esac
    case "$1" in
        /|*/../*|*/..|*/./*|*/.|*//*|*'
'*|*'	'*) installer_storage_error 'directory must be a normalized non-root path'; return 2 ;;
    esac
}

# Pure layout; no directory is created and no permission is inferred from UID.
# The business adapter must separately validate that the requested scope works.
installer_layout() {
    is_app=$1
    case "$is_app" in ''|*[!a-z0-9_-]*) return 2 ;; esac
    INSTALLER_SCOPE=${installer_scope:-$2}
    case "$INSTALLER_SCOPE" in user|system) ;; *) installer_storage_error 'scope must be user or system'; return 2 ;; esac
    if [ "$INSTALLER_SCOPE" = user ]; then
        : "${HOME:?HOME is required for user installation}"
        installer_valid_directory "$HOME" || return $?
        INSTALLER_PREFIX=${installer_prefix:-$HOME/.local/lib/linkease/$is_app}
        INSTALLER_COMMAND="$HOME/.local/bin/$is_app"
    else
        INSTALLER_PREFIX=${installer_prefix:-/opt/linkease/$is_app}
        INSTALLER_COMMAND="$INSTALLER_PREFIX/current/bin/$is_app"
    fi
    INSTALLER_PREFIX=${INSTALLER_PREFIX%/}
    installer_valid_directory "$INSTALLER_PREFIX"
}

# Extra simultaneously needed bytes: download + expanded files + commit copies
# + backup copies. An existing version already occupies disk; count it again
# only if this transaction creates an additional copy. Unknown sizes are errors.
# Keep arithmetic within signed 32-bit POSIX shell range, including the margin.
installer_space_budget() {
    [ "$#" = 4 ] || return 2
    is_sum=0
    for is_size in "$@"; do
        case "$is_size" in ''|*[!0-9]*) installer_storage_error 'artifact size budget is unknown or invalid'; return 2 ;; esac
        [ "${#is_size}" -le 10 ] && [ "$is_size" -le 1900000000 ] || return 2
        # Reject leading zeroes so shell arithmetic cannot interpret octal.
        case "$is_size" in 0) ;; 0*) return 2 ;; esac
        is_sum=$((is_sum + is_size))
        [ "$is_sum" -le 1900000000 ] || return 2
    done
    INSTALLER_REQUIRED_BYTES=$((is_sum + (is_sum + 9) / 10 + 8388608))
}

# Check at planning and again under the installation lock before activation.
# Arguments: path, peak-extra byte budget, executes-files(0/1), needs-write(0/1).
# Explicit target paths do not silently authorize tmpfs or unknown backing.
installer_storage_check() {
    is_path=$1; is_needed=$2; is_exec=$3; is_write=$4
    case "$is_needed" in ''|*[!0-9]*) return 2 ;; esac
    [ "${#is_needed}" -le 10 ] && [ "$is_needed" -le 2147483647 ] || return 2
    case "$is_exec:$is_write" in 0:0|0:1|1:0|1:1) ;; *) return 2 ;; esac
    is_memory=$("$ZSETUP_BIN" storage "$is_path" get memory_backed) || {
        installer_storage_error 'storage probe unavailable; a Rust zsetup with storage support is required'; return 12;
    }
    case "$is_memory" in
        false) ;;
        true)
            # Only an adapter-owned temporary workspace may opt in. Installed
            # files always use the default persistent check.
            [ "${5:-persistent}" = temporary ] || {
                installer_storage_error "memory filesystem at $is_path; choose a persistent directory"; return 12;
            } ;;
        *) installer_storage_error "cannot establish persistent backing at $is_path; choose a verified directory"; return 12 ;;
    esac
    is_readonly=$("$ZSETUP_BIN" storage "$is_path" get read_only) || return 12
    [ "$is_readonly" = false ] || { installer_storage_error "read-only or unknown mount at $is_path"; return 12; }
    if [ "$is_exec" = 1 ]; then
        is_noexec=$("$ZSETUP_BIN" storage "$is_path" get noexec) || return 12
        [ "$is_noexec" = false ] || { installer_storage_error "execution is unavailable at $is_path"; return 12; }
    fi
    if [ "$is_write" = 1 ]; then
        is_writable=$("$ZSETUP_BIN" storage "$is_path" get writable) || return 12
        [ "$is_writable" = true ] || { installer_storage_error "write permission is required at $is_path"; return 12; }
    fi
    is_available=$("$ZSETUP_BIN" storage "$is_path" get available_bytes) || return 12
    case "$is_available" in ''|*[!0-9]*) return 12 ;; esac
    [ "$is_available" -ge "$is_needed" ] || {
        installer_storage_error "insufficient space at $is_path: need $is_needed bytes, available $is_available; choose another directory"; return 12;
    }
    is_inodes=$("$ZSETUP_BIN" storage "$is_path" get available_inodes) || return 12
    case "$is_inodes" in
        unknown) installer_storage_error "inode availability is unknown at $is_path" ;;
        ''|*[!0-9]*) return 12 ;;
        *) [ "$is_inodes" -gt 0 ] || { installer_storage_error "no free inodes at $is_path"; return 12; } ;;
    esac
}

# Directory selection never creates files. In unattended mode a failed check
# is terminal; only an actual foreground terminal may supply another location.
installer_storage_select() {
    INSTALLER_STORAGE_PATH=$1
    is_select_needed=$2; is_select_exec=$3; is_select_write=$4
    while :; do
        if installer_storage_check "$INSTALLER_STORAGE_PATH" "$is_select_needed" "$is_select_exec" "$is_select_write"; then
            return 0
        fi
        [ -t 0 ] || return 12
        printf 'Enter another persistent absolute directory (empty cancels): ' >&2
        IFS= read -r INSTALLER_STORAGE_PATH || return 12
        [ -n "$INSTALLER_STORAGE_PATH" ] || return 12
        installer_valid_directory "$INSTALLER_STORAGE_PATH" || return 2
    done
}

# A single peak budget covers both locations when they share a filesystem;
# checking the same budget on each path does not sum it twice. No files created.
installer_preflight() {
    installer_layout "$1" "$2" || return $?
    installer_storage_select "$INSTALLER_PREFIX" "$3" 1 "$4" || return $?
    INSTALLER_PREFIX=$INSTALLER_STORAGE_PATH
    INSTALLER_WORK_ROOT=${installer_work_dir:-${ZSETUP_WORK_DIR:-$INSTALLER_PREFIX/.staging}}
    installer_valid_directory "$INSTALLER_WORK_ROOT" || return $?
    installer_storage_select "$INSTALLER_WORK_ROOT" "$3" 1 "$4" || return $?
    INSTALLER_WORK_ROOT=$INSTALLER_STORAGE_PATH
    printf 'Install plan: application=%s scope=%s prefix=%s staging=%s peak-extra-bytes=%s\n' \
        "$1" "$INSTALLER_SCOPE" "$INSTALLER_PREFIX" "$INSTALLER_WORK_ROOT" "$3" >&2
}

# Compatibility B: measured ceilings, not authoritative artifact size metadata.
# Measurements: docs/2026-10-16-storage-measurements.json. Ceilings allow growth;
# a future product above them needs reviewed new script policy, never bypasses.
installer_policy() {
    INSTALLER_DOWNLOAD_BYTES=0; INSTALLER_EXPANDED_BYTES=0; INSTALLER_FILE_COUNT=0
    INSTALLER_RESERVE=8388608
    case "$1" in
        fastnet|fastpve|linkspace|ks-cli|kspeeder) INSTALLER_MAX_DOWNLOAD=33554432; INSTALLER_MAX_EXPANDED=0; INSTALLER_MAX_FILES=1 ;;
        ddnsto)
            if [ "${business_platform:-}" = linux ] && command -v ddnsto_linux_storage_policy >/dev/null 2>&1; then
                if [ -z "${DDNSTO_VERSION:-}" ] || [ "$DDNSTO_VERSION" = "$(ddnsto_pinned_version standard linux)" ]; then
                    ddnsto_linux_storage_policy
                    return $?
                fi
            fi
            INSTALLER_MAX_DOWNLOAD=33554432; INSTALLER_MAX_EXPANDED=67108864; INSTALLER_MAX_FILES=16 ;;
        linkease) INSTALLER_MAX_DOWNLOAD=134217728; INSTALLER_MAX_EXPANDED=268435456; INSTALLER_MAX_FILES=128 ;;
        *) return 2 ;;
    esac
    ib_commit_budget=$INSTALLER_MAX_EXPANDED
    [ "$ib_commit_budget" != 0 ] || ib_commit_budget=$INSTALLER_MAX_DOWNLOAD
    installer_space_budget "$INSTALLER_MAX_DOWNLOAD" "$INSTALLER_MAX_EXPANDED" "$ib_commit_budget" 0
    printf '%s\n' 'Artifact size metadata is incomplete; using measured safety ceilings, not a guaranteed space estimate.' >&2
}

installer_file_size() {
    [ -f "$1" ] && [ ! -L "$1" ] || return 11
    set -- $(wc -c < "$1")
    case "$1" in ''|*[!0-9]*) return 11 ;; esac
    INSTALLER_FILE_SIZE=$1
}

# Single canonical download adapter shared by all business policies. Metadata
# remains data; no source/eval, redirects/HTTPS/roots/SHA remain native-owned.
installer_download() {
    ib_relative=$1; ib_output=$2; ib_sha=${3:-}; ib_fresh=${4:-0}; ib_expected_size=${5:-}
    case "${ib_relative##*/}" in
        version.txt|ks-cli-version.txt|VERSION|VERSION_LITE|SHA256SUMS) ib_metadata=1; ib_limit=16384 ;;
        *) ib_metadata=0; ib_limit=$((INSTALLER_MAX_DOWNLOAD - INSTALLER_DOWNLOAD_BYTES)); [ "$ib_limit" -gt 0 ] || return 11 ;;
    esac
    # Cross-UID inputs are copied into the root-owned destination with native
    # bounds, then the ordinary native download path revalidates their digest.
    # Untrusted metadata is never imported as the root phase's authority.
    if [ "$ib_metadata" = 0 ] && [ -n "${ZSETUP_PRIVILEGED_STAGE:-}" ] && [ -n "$ib_sha" ]; then
        ib_prepared="$ZSETUP_PRIVILEGED_STAGE/${ib_relative##*/}"
        if [ -f "$ib_prepared" ] && [ ! -L "$ib_prepared" ]; then
            installer_exec_native "$ZSETUP_BIN" capture -o "$ib_output" --max-bytes "$ib_limit" --min-free-bytes "$INSTALLER_RESERVE" --timeout 30s -- cat "$ib_prepared" || return $?
        fi
    fi
    set -- "$ZSETUP_BIN" download -o "$ib_output" --max-bytes "$ib_limit" --min-free-bytes "$INSTALLER_RESERVE"
    [ -z "$ib_sha" ] || set -- "$@" --sha256 "$ib_sha"
    [ -z "${ib_expected_size:-}" ] || set -- "$@" --size "$ib_expected_size"
    [ "$ib_fresh" = 0 ] || set -- "$@" --no-cache
    [ -z "${ZSETUP_CA_FILE:-}" ] || set -- "$@" --ca-file "$ZSETUP_CA_FILE"
    for ib_base in $ZSETUP_SOURCE_BASES; do set -- "$@" "${ib_base%/}/$INSTALLER_REMOTE_APP/$ib_relative"; done
    [ -z "${ZSETUP_SOURCE_FALLBACK:-}" ] || set -- "$@" --fallback-url "${ZSETUP_SOURCE_FALLBACK%/}/$INSTALLER_REMOTE_APP/$ib_relative"
    installer_exec_native "$@" || return $?
    if [ "$ib_metadata" = 0 ]; then
        installer_file_size "$ib_output" || return $?
        INSTALLER_DOWNLOAD_BYTES=$((INSTALLER_DOWNLOAD_BYTES + INSTALLER_FILE_SIZE))
        [ "$INSTALLER_DOWNLOAD_BYTES" -le "$INSTALLER_MAX_DOWNLOAD" ] || return 11
    fi
}

installer_extract_member() {
    ib_output=$1; shift
    ib_remaining=$((INSTALLER_MAX_EXPANDED - INSTALLER_EXPANDED_BYTES))
    [ "$ib_remaining" -gt 0 ] && [ "$INSTALLER_FILE_COUNT" -lt "$INSTALLER_MAX_FILES" ] || return 11
    installer_exec_native "$ZSETUP_BIN" capture -o "$ib_output" --max-bytes "$ib_remaining" --min-free-bytes "$INSTALLER_RESERVE" -- "$@" || return $?
    installer_file_size "$ib_output" || return $?
    [ "$INSTALLER_FILE_SIZE" -gt 0 ] || return 11
    INSTALLER_EXPANDED_BYTES=$((INSTALLER_EXPANDED_BYTES + INSTALLER_FILE_SIZE))
    INSTALLER_FILE_COUNT=$((INSTALLER_FILE_COUNT + 1))
}

installer_exec_native() {
    if [ "${INSTALLER_TRANSACTION_ACTIVE:-0}" = 1 ]; then installer_owned_native "$@"; else "$@"; fi
}

# One shell coordinator owns the lease, transaction, native child and cleanup.
# Native download/capture own their task/connection/process trees. Do not wrap
# them in another run owner that could SIGKILL a coordinator before its join.
installer_transaction_begin() {
    umask 077
    INSTALLER_CHILD=
    INSTALLER_SPAWNING=0
    INSTALLER_SIGNAL=0
    INSTALLER_LOCK_HELD=0
    INSTALLER_TRANSACTION_ACTIVE=0
    transaction_dir=
    [ ! -L "$INSTALLER_WORK_ROOT" ] || return 12
    mkdir -p "$INSTALLER_WORK_ROOT" || return 12
    [ "$("$ZSETUP_BIN" storage "$INSTALLER_WORK_ROOT" get private_directory)" = true ] || {
        printf 'Installer: staging must be a private directory owned by the current user: %s\n' "$INSTALLER_WORK_ROOT" >&2
        return 12
    }
    INSTALLER_LOCK="$INSTALLER_WORK_ROOT/.install-lock"
    if ! mkdir "$INSTALLER_LOCK" 2>/dev/null; then
        printf 'Installer: active or interrupted transaction at %s; inspect/recover it before retrying.\n' "$INSTALLER_LOCK" >&2
        return 2
    fi
    INSTALLER_LOCK_HELD=1
    trap 'installer_transaction_exit $?' EXIT
    trap 'installer_transaction_signal 129' HUP
    trap 'installer_transaction_signal 130' INT
    trap 'installer_transaction_signal 143' TERM
    printf '%s\n' "$$" > "$INSTALLER_LOCK/owner"
    transaction_dir=$(mktemp -d "$INSTALLER_WORK_ROOT/.transaction.XXXXXX") || return 12
    printf '%s\n' "$$" > "$transaction_dir/.owner"
    INSTALLER_TRANSACTION_ACTIVE=1
}

installer_transaction_signal() {
    INSTALLER_SIGNAL=$1
    # During spawn, record the signal until the PID has been adopted. All other
    # phases exit through the single cleanup coordinator immediately.
    [ "$INSTALLER_SPAWNING" = 1 ] || exit "$INSTALLER_SIGNAL"
}

installer_owned_native() {
    [ "$1" = "$ZSETUP_BIN" ] || return 2
    [ "$INSTALLER_SIGNAL" = 0 ] || return "$INSTALLER_SIGNAL"
    INSTALLER_SPAWNING=1
    if [ "${INSTALLER_BRIDGE_OPEN:-0}" = 1 ]; then
        "$@" <&0 3>&- 4>&- &
    else
        "$@" <&0 &
    fi
    INSTALLER_CHILD=$!
    INSTALLER_SPAWNING=0
    [ "$INSTALLER_SIGNAL" = 0 ] || exit "$INSTALLER_SIGNAL"
    it_status=0
    wait "$INSTALLER_CHILD" || it_status=$?
    INSTALLER_CHILD=
    return "$it_status"
}

installer_transaction_cleanup() {
    if [ -n "$INSTALLER_CHILD" ]; then
        kill -TERM "$INSTALLER_CHILD" 2>/dev/null || true
        wait "$INSTALLER_CHILD" 2>/dev/null || true
        INSTALLER_CHILD=
    fi
    # Business rollback runs only after all native operations have joined.
    if [ -n "${INSTALLER_CLEANUP_HOOK:-}" ]; then
        # The original signal exit is retained by transaction_exit. Recovery
        # itself must be allowed to run joined native operations after cancel.
        INSTALLER_SIGNAL=0
        "$INSTALLER_CLEANUP_HOOK" || {
            printf 'Installer: recovery incomplete; staging and lease retained at %s\n' "$INSTALLER_WORK_ROOT" >&2
            return 12
        }
    fi
    installer_transaction_release_files
}

# Also used after a fully rolled-back fresh installation, while its app-wide
# lease remains held. Deletes only this coordinator's authenticated staging.
installer_transaction_release_files() {
    if [ -n "$transaction_dir" ]; then
        case "$transaction_dir" in "$INSTALLER_WORK_ROOT"/.transaction.*) ;; *) return 12 ;; esac
        [ ! -L "$transaction_dir" ] && [ ! -L "$transaction_dir/.owner" ] && [ -f "$transaction_dir/.owner" ] || return 12
        set -- $(wc -c < "$transaction_dir/.owner")
        [ "$1" -le 16 ] || return 12
        it_owner=
        IFS= read -r it_owner < "$transaction_dir/.owner" || return 12
        [ "$it_owner" = "$$" ] || return 12
        rm -rf "$transaction_dir" || return 12
        transaction_dir=
    fi
    if [ "$INSTALLER_LOCK_HELD" = 1 ]; then
        rm -f "$INSTALLER_LOCK/owner" || return 12
        rmdir "$INSTALLER_LOCK" || return 12
        INSTALLER_LOCK_HELD=0
    fi
    INSTALLER_TRANSACTION_ACTIVE=0
}

installer_transaction_exit() {
    it_exit=$1
    INSTALLER_EXIT_CODE=$it_exit
    trap - EXIT
    trap '' HUP INT TERM
    installer_transaction_cleanup || { [ "$it_exit" != 0 ] || it_exit=12; }
    exit "$it_exit"
}

installer_transaction_finish() {
    INSTALLER_EXIT_CODE=0
    installer_transaction_cleanup || return $?
    trap - EXIT HUP INT TERM
}

# Common options precede business arguments; -- ends installer parsing.
installer_dispatch() {
    il_app=$1; shift
    installer_scope=${ZSETUP_INSTALL_SCOPE:-}
    installer_prefix=${ZSETUP_INSTALL_PREFIX:-}
    installer_work_dir=
    il_seen_scope=0; il_seen_prefix=0; il_seen_work=0
    while [ "$#" -gt 0 ]; do
        case "$1" in
            --installer-scope|--installer-prefix|--installer-work-dir)
                [ "$#" -ge 2 ] && [ -n "$2" ] || return 2
                case "$1" in
                    --installer-scope) [ "$il_seen_scope" = 0 ] || return 2; installer_scope=$2; il_seen_scope=1 ;;
                    --installer-prefix) [ "$il_seen_prefix" = 0 ] || return 2; installer_prefix=$2; il_seen_prefix=1 ;;
                    *) [ "$il_seen_work" = 0 ] || return 2; installer_work_dir=$2; il_seen_work=1 ;;
                esac
                shift 2 ;;
            --) shift; break ;;
            --installer-*) printf 'Unknown installer option: %s\n' "$1" >&2; return 2 ;;
            *) break ;;
        esac
    done
    # Application ids are fixed safe tokens; split/join needs no external tool.
    il_function=$(IFS=-; set -- $il_app; IFS=_; printf '%s' "$*")
    "${il_function}_install" "$@"
}

# Linux system-service adapter. Business programs own registration/configuration;
# this coordinator owns protected payloads, activation, health and rollback.
# An optional unprivileged preparation hands off to a distinct root owner;
# the control pipe requests cancellation and the root owner joins rollback.
installer_require_root() {
    if [ "$("$ZSETUP_BIN" storage / get effective_uid)" != 0 ]; then
        printf '%s\n' 'Installer: this operation installs a system service and requires root.' \
            'Run the downloaded installer explicitly with sudo (or from a root shell); unattended installation never requests a password.' >&2
        return 2
    fi
}

installer_service_prepare() {
    SERVICE_APP=$1
    installer_layout "$1" system || return $?
    [ "$INSTALLER_SCOPE" = system ] || { printf 'Installer: %s requires system scope; user services are not supported.\n' "$1" >&2; return 2; }
    installer_require_root || return $?
    installer_policy "$1" || return $?
    installer_preflight "$1" system "$INSTALLER_REQUIRED_BYTES" 1 || return $?
    for service_protected_path in "$INSTALLER_PREFIX" "$INSTALLER_WORK_ROOT"; do
        [ "$("$ZSETUP_BIN" storage "$service_protected_path" get system_protected)" = true ] || {
            printf 'Installer: system payload/staging ancestors must be root-owned, without symlinks or group/other write access: %s\n' "$service_protected_path" >&2; return 12;
        }
    done
    case "$1" in
        ddnsto) SERVICE_NAME=com.linkease.ddnstoshell.service; SERVICE_CONFIG=/etc/ddnsto/ddnsto-config.json ;;
        linkease) SERVICE_NAME=com.linkease.linkeasedaemon.service; SERVICE_CONFIG= ;;
        *) return 2 ;;
    esac
    SERVICE_UNIT="/etc/systemd/system/$SERVICE_NAME"
    SERVICE_BACKEND=systemd
    if [ ! -d /run/systemd/system ] || ! command -v systemctl >/dev/null 2>&1; then
        printf '%s\n' 'Installer: migration of non-systemd service supervision is pending; retain the legacy installer for this system.' >&2
        return 2
    fi
    [ "$("$ZSETUP_BIN" storage "$SERVICE_UNIT" get system_protected)" = true ] || return 12
    if [ -n "$SERVICE_CONFIG" ]; then
        [ "$("$ZSETUP_BIN" storage "$SERVICE_CONFIG" get system_protected)" = true ] || return 12
    fi
    SERVICE_OLD=
    SERVICE_CHANGED=0; SERVICE_NEW_VERSION=0; SERVICE_CANDIDATE=; SERVICE_GOOD=0
    SERVICE_HAD_UNIT=0; SERVICE_WAS_ACTIVE=0; SERVICE_WAS_ENABLED=0; SERVICE_HAD_CONFIG=0; SERVICE_CONFIG_TOUCHED=0
    SERVICE_DEST_LOCK_HELD=0
    SERVICE_COMMAND="${HOME:?HOME is required}/.local/bin/$SERVICE_APP"
    SERVICE_ALIAS_USER=
    case "${SUDO_UID:-0}" in ''|*[!0-9]*) return 2 ;; esac
    if [ "${SUDO_UID:-0}" != 0 ]; then
        command -v getent >/dev/null 2>&1 && command -v runuser >/dev/null 2>&1 || {
            printf '%s\n' 'Installer: getent and runuser are required to create the sudo caller command without root writes into its HOME.' >&2; return 2;
        }
        SERVICE_ALIAS_USER=pending
    elif [ "$("$ZSETUP_BIN" storage "${SERVICE_COMMAND%/*}" get system_protected)" != true ]; then
        printf '%s\n' 'Installer: invoke sudo with its root HOME; do not preserve a user-writable HOME for root writes.' >&2; return 2;
    fi
    # Unknown old files or service definitions are migration conflicts, never
    # an invitation to stop another installer or replace package-owned files.
    if [ -e "$INSTALLER_PREFIX/.managed" ] || [ -L "$INSTALLER_PREFIX/.managed" ]; then
        [ "$("$ZSETUP_BIN" storage "$INSTALLER_PREFIX/.managed" get system_protected)" = true ] || return 12
        installer_file_size "$INSTALLER_PREFIX/.managed" || return 2
        [ "$INSTALLER_FILE_SIZE" -le 65 ] || return 2
        IFS= read -r service_owner < "$INSTALLER_PREFIX/.managed" || return 2
        [ "$service_owner" = "$SERVICE_APP" ] || return 2
        [ "$("$ZSETUP_BIN" storage "$INSTALLER_PREFIX" get system_protected)" = true ] || return 12
    else
        for service_entry in "$INSTALLER_PREFIX"/* "$INSTALLER_PREFIX"/.[!.]* "$INSTALLER_PREFIX"/..?*; do
            [ ! -e "$service_entry" ] && [ ! -L "$service_entry" ] || { printf 'Installer: unowned installation at %s\n' "$INSTALLER_PREFIX" >&2; return 2; }
        done
        for service_legacy in "/usr/bin/$1" "/usr/local/bin/$1" "/usr/sbin/$1" "$SERVICE_UNIT" "/etc/init.d/$SERVICE_NAME" "/etc/init.d/${SERVICE_NAME%.service}"; do
            [ ! -e "$service_legacy" ] && [ ! -L "$service_legacy" ] || { printf 'Installer: existing installation requires explicit migration: %s\n' "$service_legacy" >&2; return 2; }
        done
    fi
    for service_path in "$INSTALLER_PREFIX/versions" "$INSTALLER_PREFIX/.managed"; do [ ! -L "$service_path" ] || return 2; done
    installer_service_read_current || return $?
    umask 022
    mkdir -p "$INSTALLER_PREFIX" "$INSTALLER_PREFIX/versions" || return 12
    [ "$("$ZSETUP_BIN" storage "$INSTALLER_PREFIX/versions" get system_protected)" = true ] || return 12
    if [ ! -e "$INSTALLER_PREFIX/.managed" ]; then
        (set -C; printf '%s\n' "$SERVICE_APP" > "$INSTALLER_PREFIX/.managed") || return 2
    fi
    installer_transaction_begin || return $?
    INSTALLER_CLEANUP_HOOK=installer_service_cleanup
    # Optional app-wide lease: acquired before destination snapshots and held
    # through recovery. The hook may extend cleanup, never replace rollback.
    if command -v "${SERVICE_APP}_service_lock" >/dev/null 2>&1; then
        "${SERVICE_APP}_service_lock" || return $?
    fi
    if ! mkdir "$INSTALLER_PREFIX/.service-lock" 2>/dev/null; then
        printf 'Installer: active or interrupted destination transaction at %s/.service-lock\n' "$INSTALLER_PREFIX" >&2; return 2
    fi
    SERVICE_DEST_LOCK_HELD=1
    printf '%s\n' "$$" > "$INSTALLER_PREFIX/.service-lock/owner"
    # The preliminary check is read-only. Another coordinator may have
    # committed between it and our lock acquisition; snapshot only now.
    installer_service_read_current || return $?
    if [ "$SERVICE_ALIAS_USER" = pending ]; then
        installer_exec_native "$ZSETUP_BIN" capture -o "$transaction_dir/passwd" --max-bytes 4096 --timeout 5s -- getent passwd "$SUDO_UID" || return 2
        IFS=: read -r service_user service_pass service_uid service_gid service_gecos service_home service_shell < "$transaction_dir/passwd" || return 2
        [ "$service_uid" = "$SUDO_UID" ] && [ "$service_uid" != 0 ] && [ -n "$service_user" ] || return 2
        installer_valid_directory "$service_home" || return 2
        SERVICE_ALIAS_USER=$service_user
        SERVICE_COMMAND="$service_home/.local/bin/$SERVICE_APP"
    fi
    installer_exec_native "$ZSETUP_BIN" capture -o "$transaction_dir/fragment" --max-bytes 4096 --timeout 5s -- systemctl show --property=FragmentPath --value "$SERVICE_NAME" || return $?
    service_fragment=
    IFS= read -r service_fragment < "$transaction_dir/fragment" || service_fragment=
    [ -z "$service_fragment" ] || { [ "$service_fragment" = "$SERVICE_UNIT" ] && [ "$SERVICE_HAD_UNIT" = 1 ]; } || {
        printf 'Installer: existing service belongs to another installation: %s\n' "$service_fragment" >&2; return 2;
    }
    if [ "$SERVICE_HAD_UNIT" = 1 ]; then
        cp -p "$SERVICE_UNIT" "$transaction_dir/old-unit" || return 12
        if installer_service_manager is-active; then SERVICE_WAS_ACTIVE=1; fi
        if installer_service_manager is-enabled; then SERVICE_WAS_ENABLED=1; fi
    fi
    if [ -n "$SERVICE_CONFIG" ] && [ -e "$SERVICE_CONFIG" ]; then
        [ "$("$ZSETUP_BIN" storage "$SERVICE_CONFIG" get system_protected)" = true ] || return 12
        installer_file_size "$SERVICE_CONFIG" || return 2
        [ "$INSTALLER_FILE_SIZE" -le 16384 ] || return 11
        cp -p "$SERVICE_CONFIG" "$transaction_dir/old-config" || return 12
        SERVICE_HAD_CONFIG=1
    fi
    # This alias belongs to the invoking account. Privilege boundaries never
    # follow arbitrary HOME links to write a root-owned system file.
    if [ -z "$SERVICE_ALIAS_USER" ] && { [ -e "$SERVICE_COMMAND" ] || [ -L "$SERVICE_COMMAND" ]; }; then
        [ -L "$SERVICE_COMMAND" ] && [ "$(readlink "$SERVICE_COMMAND")" = "$INSTALLER_PREFIX/current/bin/$SERVICE_APP" ] || return 2
    fi
}

installer_service_read_current() {
    SERVICE_OLD=; SERVICE_HAD_UNIT=0
    if [ -L "$INSTALLER_PREFIX/current" ]; then
        SERVICE_OLD=$(readlink "$INSTALLER_PREFIX/current") || return 2
        case "$SERVICE_OLD" in versions/*) ;; *) return 2 ;; esac
        service_old_version=${SERVICE_OLD#versions/}
        installer_service_version "$service_old_version" || return 2
        [ -x "$INSTALLER_PREFIX/$SERVICE_OLD/bin/$SERVICE_APP" ] || return 2
        [ "$("$ZSETUP_BIN" storage "$INSTALLER_PREFIX/$SERVICE_OLD/bin/$SERVICE_APP" get system_protected)" = true ] || return 12
    elif [ -e "$INSTALLER_PREFIX/current" ]; then return 2
    fi
    if [ -e "$SERVICE_UNIT" ] || [ -L "$SERVICE_UNIT" ]; then
        [ -n "$SERVICE_OLD" ] || return 2
        installer_service_definition "$INSTALLER_PREFIX/$SERVICE_OLD/bin/$SERVICE_APP" || return 2
        SERVICE_HAD_UNIT=1
    fi
}

installer_service_alias() {
    # All user-controlled path traversal happens after dropping privilege.
    # Values are argv data, never interpolated into the fixed shell program.
    set -- /bin/sh -c 'set -eu
umask 077
directory=$1; application=$2; target=$3
command_path="$directory/$application"
if [ -e "$command_path" ] || [ -L "$command_path" ]; then
    [ -L "$command_path" ] && [ "$(readlink "$command_path")" = "$target" ] || exit 2
fi
mkdir -p "$directory"
candidate="$directory/.$application.$$"
trap '\''rm -f "$candidate"'\'' EXIT
ln -s "$target" "$candidate"
mv -f "$candidate" "$command_path"
' installer-alias "${SERVICE_COMMAND%/*}" "$SERVICE_APP" "$INSTALLER_PREFIX/current/bin/$SERVICE_APP"
    if [ -n "$SERVICE_ALIAS_USER" ]; then
        installer_exec_native "$ZSETUP_BIN" run -- runuser -u "$SERVICE_ALIAS_USER" -- "$@"
    else
        installer_exec_native "$ZSETUP_BIN" run -- "$@"
    fi
}

installer_service_version() {
    case "$1" in ''|*[!0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz._+-]*|.*|-*|+*|_*) return 2 ;; esac
    [ "${#1}" -le 64 ]
}

installer_service_manager() {
    service_action=$1
    if [ "$SERVICE_BACKEND" = systemd ]; then
        case "$service_action" in start|restart)
            if command -v "${SERVICE_APP}_service_before_start" >/dev/null 2>&1; then
                "${SERVICE_APP}_service_before_start" || return $?
            fi ;;
        esac
        case "$service_action" in
            is-active|is-enabled) installer_exec_native "$ZSETUP_BIN" run -- systemctl "$service_action" --quiet "$SERVICE_NAME" ;;
            reload) installer_exec_native "$ZSETUP_BIN" run -- systemctl daemon-reload ;;
            *) installer_exec_native "$ZSETUP_BIN" run -- systemctl "$service_action" "$SERVICE_NAME" ;;
        esac
    else
        case "$service_action" in
            reload|enable|disable) return 0 ;;
            is-active) service_action=status ;;
        esac
        installer_exec_native "$ZSETUP_BIN" run -- "$SERVICE_UNIT" "$service_action"
    fi
}

# Bounded files produced by the trusted native product only. Never source/eval
# a unit or execute configuration contents in the installer.
installer_service_definition() {
    installer_file_size "$SERVICE_UNIT" || return 2
    [ "$INSTALLER_FILE_SIZE" -le 16384 ] || return 11
    [ "$("$ZSETUP_BIN" storage "$SERVICE_UNIT" get system_protected)" = true ] || return 12
    service_expected=$1
    installer_service_escape_exec "$service_expected"
    service_expected_escaped=$service_escaped
    installer_service_escape_exec "${service_expected%/*}/.service-run"
    service_expected_wrapper=$service_escaped
    service_found=0
    while IFS= read -r service_line || [ -n "$service_line" ]; do
        case "$SERVICE_BACKEND:$service_line" in
            "systemd:ExecStart=$service_expected \"run\""|"systemd:ExecStart=\"$service_expected_escaped\" \"run\"") service_found=$((service_found + 1)) ;;
            "systemd:ExecStart=/bin/sh \"$service_expected_wrapper\"") service_found=$((service_found + 1)) ;;
            sysv:*"$service_expected"*) service_found=$((service_found + 1)) ;;
        esac
    done < "$SERVICE_UNIT"
    [ "$service_found" = 1 ]
}

# POSIX literal replacement, bounded by the normalized path limit. systemd
# command parsing is not shell parsing: escape quotes/backslashes/specifiers
# and literal dollar signs independently (systemd.service Command Lines).
installer_service_replace() {
    service_replaced=
    service_rest=$1; service_needle=$2; service_replacement=$3
    while :; do
        case "$service_rest" in
            *"$service_needle"*) service_replaced="$service_replaced${service_rest%%"$service_needle"*}$service_replacement"; service_rest=${service_rest#*"$service_needle"} ;;
            *) service_replaced="$service_replaced$service_rest"; break ;;
        esac
    done
}

installer_service_escape_exec() {
    service_escaped=$1
    installer_service_replace "$service_escaped" '\' '\\'; service_escaped=$service_replaced
    installer_service_replace "$service_escaped" '"' '\"'; service_escaped=$service_replaced
    installer_service_replace "$service_escaped" '%' '%%'; service_escaped=$service_replaced
    installer_service_replace "$service_escaped" '$' '$$'; service_escaped=$service_replaced
}

installer_service_quote_unit() {
    [ "$SERVICE_BACKEND" = systemd ] || return 0
    installer_service_escape_exec "${SERVICE_EXEC%/*}/.service-run"
    service_escaped_exec=$service_escaped
    # Conditions consume a raw path with unit specifier expansion, rather than
    # command-line unquoting; only '%' needs doubling here.
    installer_service_replace "$SERVICE_EXEC" '%' '%%'
    service_condition=$service_replaced
    service_exec_count=0
    while IFS= read -r service_line || [ -n "$service_line" ]; do
        case "$service_line" in
            ExecStart=*) printf 'ExecStart=/bin/sh "%s"\n' "$service_escaped_exec"; service_exec_count=$((service_exec_count + 1)) ;;
            ConditionFileIsExecutable=*) printf 'ConditionFileIsExecutable=%s\n' "$service_condition" ;;
            *) printf '%s\n' "$service_line" ;;
        esac
    done < "$SERVICE_UNIT" > "$transaction_dir/new-unit"
    [ "$service_exec_count" = 1 ] || return 11
    installer_exec_native "$ZSETUP_BIN" capture -o "$SERVICE_UNIT" --max-bytes 16384 --min-free-bytes "$INSTALLER_RESERVE" -- cat "$transaction_dir/new-unit"
}

installer_service_cached() {
    SERVICE_VERSION=$1; SERVICE_DIGEST=$2
    installer_service_version "$SERVICE_VERSION" || return 2
    SERVICE_VERSION_DIR="$INSTALLER_PREFIX/versions/$SERVICE_VERSION"
    SERVICE_EXEC="$SERVICE_VERSION_DIR/bin/$SERVICE_APP"
    SERVICE_CACHED=0
    [ ! -L "$SERVICE_VERSION_DIR" ] || return 2
    if [ -e "$SERVICE_VERSION_DIR" ]; then
        [ "$("$ZSETUP_BIN" storage "$SERVICE_VERSION_DIR/.arch" get system_protected)" = true ] || return 12
        installer_file_size "$SERVICE_VERSION_DIR/.arch" || return 2
        [ "$INSTALLER_FILE_SIZE" -le 32 ] || return 2
        IFS= read -r service_cached_arch < "$SERVICE_VERSION_DIR/.arch" || return 2
        [ "$service_cached_arch" = "$arch" ] || {
            printf '%s\n' 'Installer: cached payload architecture differs; use a new protected prefix or explicit migration.' >&2
            return 2
        }
        installer_file_size "$SERVICE_VERSION_DIR/.artifact-sha256" || return 2
        [ "$INSTALLER_FILE_SIZE" -le 160 ] || return 2
        IFS= read -r service_digest < "$SERVICE_VERSION_DIR/.artifact-sha256" || return 2
        [ "$service_digest" = "$SERVICE_DIGEST" ] || { printf 'Installer: immutable version has a different digest.\n' >&2; return 11; }
        [ -x "$SERVICE_EXEC" ] && [ ! -L "$SERVICE_EXEC" ] || return 11
        [ -x "$SERVICE_VERSION_DIR/bin/.service-run" ] && [ ! -L "$SERVICE_VERSION_DIR/bin/.service-run" ] || return 11
        for service_cached_file in "$SERVICE_EXEC" "$SERVICE_VERSION_DIR/.artifact-sha256"; do
            [ "$("$ZSETUP_BIN" storage "$service_cached_file" get system_protected)" = true ] || return 12
        done
        installer_file_size "$SERVICE_VERSION_DIR/.files" || return 11
        [ "$INSTALLER_FILE_SIZE" -le 16384 ] || return 11
        [ "$("$ZSETUP_BIN" storage "$SERVICE_VERSION_DIR/.files" get system_protected)" = true ] || return 12
        service_cached_count=0; service_cached_bytes=0
        while IFS= read -r service_cached_relative; do
            case "$service_cached_relative" in ''|/*|*[!0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz._+/-]*|../*|*/../*|*/..|./*|*/./*|*/.|*//* ) return 11 ;; esac
            service_cached_file="$SERVICE_VERSION_DIR/bin/$service_cached_relative"
            installer_file_size "$service_cached_file" || return 11
            service_cached_bytes=$((service_cached_bytes + INSTALLER_FILE_SIZE))
            service_cached_count=$((service_cached_count + 1))
            [ "$service_cached_count" -le "$INSTALLER_MAX_FILES" ] && [ "$service_cached_bytes" -le "$INSTALLER_MAX_EXPANDED" ] || return 11
            [ "$("$ZSETUP_BIN" storage "$service_cached_file" get system_protected)" = true ] || return 12
        done < "$SERVICE_VERSION_DIR/.files"
        [ "$service_cached_count" -gt 0 ] || return 11
        SERVICE_CACHED=1
        status '      Using verified cached installed version'
    fi
}

installer_service_copy() {
    service_relative=$1
    service_destination="$SERVICE_CANDIDATE/bin/$service_relative"
    mkdir -p "${service_destination%/*}" || return 12
    chmod 0755 "${service_destination%/*}"
    installer_exec_native "$ZSETUP_BIN" capture -o "$service_destination" --max-bytes "$INSTALLER_MAX_EXPANDED" --min-free-bytes "$INSTALLER_RESERVE" -- cat "$transaction_dir/products/$service_relative" || return $?
    chmod 0755 "$service_destination" || return 12
    printf '%s\n' "$service_relative" >> "$SERVICE_CANDIDATE/.files"
}

installer_service_stage() {
    SERVICE_CANDIDATE="$INSTALLER_PREFIX/versions/.candidate.$$"
    mkdir "$SERVICE_CANDIDATE" || return 12
    mkdir "$SERVICE_CANDIDATE/bin" || return 12
    chmod 0755 "$SERVICE_CANDIDATE" "$SERVICE_CANDIDATE/bin"
    : > "$SERVICE_CANDIDATE/.files"
    # systemd rejects quotes/backslashes in its executable word even when the
    # unit is correctly escaped. Its fixed executable is /bin/sh; this private,
    # root-owned wrapper performs a literal exec without evaluation of paths.
    installer_service_replace "$SERVICE_EXEC" "'" "'\\''"
    printf '#!/bin/sh\nexec '\''%s'\'' run\n' "$service_replaced" > "$SERVICE_CANDIDATE/bin/.service-run"
    chmod 0755 "$SERVICE_CANDIDATE/bin/.service-run"
    printf '%s\n' .service-run >> "$SERVICE_CANDIDATE/.files"
}

installer_service_commit_version() {
    printf '%s\n' "$SERVICE_DIGEST" > "$SERVICE_CANDIDATE/.artifact-sha256"
    printf '%s\n' "$arch" > "$SERVICE_CANDIDATE/.arch"
    chmod 0644 "$SERVICE_CANDIDATE/.artifact-sha256" "$SERVICE_CANDIDATE/.files" "$SERVICE_CANDIDATE/.arch" || return 12
    [ ! -e "$SERVICE_VERSION_DIR" ] && [ ! -L "$SERVICE_VERSION_DIR" ] || return 2
    mv "$SERVICE_CANDIDATE" "$SERVICE_VERSION_DIR" || return 12
    SERVICE_CANDIDATE=; SERVICE_NEW_VERSION=1
}

installer_service_activate() {
    installer_storage_check "$INSTALLER_PREFIX" "$INSTALLER_RESERVE" 1 1 || return $?
    [ "$("$ZSETUP_BIN" storage "$SERVICE_VERSION_DIR/bin" get system_protected)" = true ] || return 12
    if [ "$SERVICE_HAD_UNIT" = 1 ]; then installer_service_manager stop || return $?; fi
    SERVICE_CHANGED=1
    ln -s "versions/$SERVICE_VERSION" "$INSTALLER_PREFIX/.current.$$" || return 12
    mv -fT "$INSTALLER_PREFIX/.current.$$" "$INSTALLER_PREFIX/current" || return 12
    SERVICE_CONFIG_TOUCHED=1
    "${SERVICE_APP}_register" || return $?
    installer_service_definition "$SERVICE_EXEC" || { printf 'Installer: product returned success without the expected service definition.\n' >&2; return 11; }
    installer_service_quote_unit || return $?
    installer_service_manager reload || return $?
    installer_service_manager enable || return $?
    installer_service_manager start || return $?
    installer_service_manager is-active || return $?
    # Check once more after the immediate start return; an exiting daemon is
    # not accepted merely because its registration command returned zero.
    sleep 1
    installer_service_manager is-active || return $?
    # Optional business health runs inside the transaction, before aliases,
    # previous-pointer changes, the commit point, or old-version pruning.
    if command -v "${SERVICE_APP}_service_health" >/dev/null 2>&1; then
        "${SERVICE_APP}_service_health" || return $?
    fi
    installer_service_alias || return $?
    if [ -n "$SERVICE_OLD" ] && [ "$SERVICE_OLD" != "versions/$SERVICE_VERSION" ]; then
        ln -s "$SERVICE_OLD" "$INSTALLER_PREFIX/.previous.$$" || return 12
        mv -fT "$INSTALLER_PREFIX/.previous.$$" "$INSTALLER_PREFIX/previous" || return 12
    fi
    # Reach the commit point before pruning; current and previous are retained.
    SERVICE_GOOD=1; SERVICE_CHANGED=0; SERVICE_NEW_VERSION=0
    service_previous=$(readlink "$INSTALLER_PREFIX/previous" 2>/dev/null || true)
    for service_version_dir in "$INSTALLER_PREFIX"/versions/*; do
        [ -d "$service_version_dir" ] && [ ! -L "$service_version_dir" ] || continue
        service_target="versions/${service_version_dir##*/}"
        [ "$service_target" != "versions/$SERVICE_VERSION" ] && [ "$service_target" != "$service_previous" ] || continue
        [ -f "$service_version_dir/.artifact-sha256" ] && [ ! -L "$service_version_dir/.artifact-sha256" ] || continue
        rm -rf "$service_version_dir" || return 12
    done
    status "Installed $SERVICE_APP: $SERVICE_COMMAND (system service; $SERVICE_EXEC)"
}

installer_service_cleanup() {
    if [ "$SERVICE_CHANGED" = 1 ]; then
        printf 'Installer: restoring the previous installation and service.\n' >&2
        installer_service_manager stop || true
        if [ "$SERVICE_HAD_UNIT" = 1 ]; then
            cp -p "$transaction_dir/old-unit" "$SERVICE_UNIT" || return 1
        else
            installer_service_manager disable || return 1
            rm -f "$SERVICE_UNIT" || return 1
        fi
        if [ "$SERVICE_CONFIG_TOUCHED" = 1 ] && [ -n "$SERVICE_CONFIG" ]; then
            if [ "$SERVICE_HAD_CONFIG" = 1 ]; then cp -p "$transaction_dir/old-config" "$SERVICE_CONFIG" || return 1
            else rm -f "$SERVICE_CONFIG" || return 1; fi
        fi
        if [ -n "$SERVICE_OLD" ]; then
            ln -s "$SERVICE_OLD" "$INSTALLER_PREFIX/.restore.$$" || return 1
            mv -fT "$INSTALLER_PREFIX/.restore.$$" "$INSTALLER_PREFIX/current" || return 1
        else rm -f "$INSTALLER_PREFIX/current" || return 1; fi
        installer_service_manager reload || return 1
        if [ "$SERVICE_HAD_UNIT" = 1 ]; then
            if [ "$SERVICE_WAS_ENABLED" = 1 ]; then installer_service_manager enable || return 1
            else installer_service_manager disable || return 1; fi
        fi
        if [ "$SERVICE_WAS_ACTIVE" = 1 ]; then
            installer_service_manager start || return 1
            installer_service_manager is-active || return 1
        fi
        SERVICE_CHANGED=0
    fi
    [ -z "$SERVICE_CANDIDATE" ] || rm -rf "$SERVICE_CANDIDATE" || return 1
    if [ "$SERVICE_NEW_VERSION" = 1 ]; then rm -rf "$SERVICE_VERSION_DIR" || return 1; fi
    rm -f "$INSTALLER_PREFIX/.current.$$" "$INSTALLER_PREFIX/.previous.$$" "$INSTALLER_PREFIX/.restore.$$"
    if [ "$SERVICE_DEST_LOCK_HELD" = 1 ]; then
        rm -f "$INSTALLER_PREFIX/.service-lock/owner" || return 1
        rmdir "$INSTALLER_PREFIX/.service-lock" || return 1
        SERVICE_DEST_LOCK_HELD=0
    fi
}

# Metadata for DDNSTO only. Prefer native stat, but minimal OpenWrt firmware
# may omit both stat and its BusyBox applet. Never replace checks with success.
ddnsto_file_fields() (
    [ "$#" = 1 ] && [ ! -L "$1" ] || return 1
    if command -v stat >/dev/null 2>&1; then
        # BSD stat L contains only rwx; M is required for sticky/set-ID bits.
        if [ "$(uname -s)" = Darwin ]; then stat -f '%u %Mp%Lp %l' "$1"
        else stat -c '%u %a %h' "$1"; fi
        return $?
    fi
    # Only unambiguous paths and regular files/directories. Reject ACL markers,
    # unexpected listing formats and symlinks rather than guessing permissions.
    case "$1" in /*) ;; *) return 1 ;; esac
    case "$1" in *[!a-zA-Z0-9_./-]*) return 1 ;; esac
    expected_path=$1
    listing=$(LC_ALL=C TIME_STYLE=locale ls -dn "$1") || return 1
    set -f
    IFS=$(printf ' \t\n_')
    IFS=${IFS%_}
    set -- $listing
    [ "$#" = 9 ] && [ "$9" = "$expected_path" ] || return 1
    permissions=$1 links=$2 owner=$3
    case "$owner:$links" in *[!0-9:]*) return 1 ;; esac
    [ -n "$owner" ] && [ -n "$links" ] && [ "$links" -gt 0 ] || return 1
    case "$permissions" in
        [-d][r-][w-][xsS-][r-][w-][xsS-][r-][w-][xtT-]) ;;
        *) return 1 ;;
    esac
    bits=${permissions#?} mode=0 special=0 position=0
    while [ -n "$bits" ]; do
        character=${bits%"${bits#?}"}; bits=${bits#?}
        position=$((position + 1))
        case "$character" in -|S|T) bit=0 ;; *) bit=1 ;; esac
        mode=$((mode * 2 + bit))
        case "$position:$character" in
            3:s|3:S) special=$((special + 2048)) ;;
            6:s|6:S) special=$((special + 1024)) ;;
            9:t|9:T) special=$((special + 512)) ;;
        esac
    done
    printf '%s %o %s\n' "$owner" "$((mode + special))" "$links"
)

# Restricted interface used by Linux/OpenWrt protection checks. This is not a
# replacement stat executable and is never installed into the system PATH.
ddnsto_stat() (
    [ "$#" = 3 ] && [ "$1" = -c ] || return 1
    format=$2
    fields=$(ddnsto_file_fields "$3") || return 1
    set -- $fields
    [ "$#" = 3 ] || return 1
    case "$format" in
        %u) printf '%s\n' "$1" ;;
        %a) printf '%s\n' "$2" ;;
        %h) printf '%s\n' "$3" ;;
        *) return 1 ;;
    esac
)

# Validate storage ancestors before privileged DDNSTO adapters create or
# replace files.  These are filesystem-safety primitives, not zsetup version
# policy, so they live with the portable metadata implementation.
ddnsto_bootstrap_safe_ancestors() (
    case "$1" in /*) ;; *) return 1 ;; esac
    case "$1/" in *//*|*/./*|*/../*) [ "$1" = / ] || return 1 ;; esac
    directory=$1
    while :; do
        [ -d "$directory" ] && [ ! -L "$directory" ] || return 1
        owner=$(ddnsto_stat -c %u "$directory") || return 1
        mode=$(ddnsto_stat -c %a "$directory") || return 1
        [ "$owner" = 0 ] || [ "$owner" = "$(id -u)" ] || return 1
        if [ "$((0$mode & 0022))" -ne 0 ]; then
            [ "$owner" = 0 ] && [ "$((0$mode & 01000))" -ne 0 ] || return 1
        fi
        [ "$directory" != / ] || break
        directory=${directory%/*}
        [ -n "$directory" ] || directory=/
    done
)

ddnsto_bootstrap_private_dir() (
    [ ! -L "$1" ] || return 1
    if [ ! -e "$1" ]; then
        (umask 077; mkdir "$1") || return 1
    fi
    [ -d "$1" ] && [ "$(ddnsto_stat -c %u "$1")" = "$(id -u)" ] &&
        [ "$(ddnsto_stat -c %a "$1")" = 700 ]
)

# Generated from templates/managed-cli.sh.in and platform-releases.json; edit those sources, then run scripts/build-entrypoints.py.
ddnsto_usage() {
    printf '%s\n' 'Usage: ddnsto-install.sh [--plan] [--action doctor|ensure|install|update|status|start|stop|restart|repair|configure|uninstall|download] [--platform auto|linux|openwrt|macos|windows|synology|asus|qnap|unraid] [--method auto|native|docker] [--token TOKEN | --token-file FILE] [--force-version lite|standard] [--verify-status]' \
        '默认 ensure：必须提供 Token，自动安装/升级/启用启动，不降级，不切换账号；仅验证本地稳定运行，不判断设备在线。' \
        '群晖 DSM 7 支持自动安装/升级/启动，需管理员 sudo；其他 NAS/Docker 暂不支持默认自动安装。以下选项用于高级操作。' \
        '华硕软件中心自动识别 rogsoft/armsoft/mtksoft/ipq32soft/ipq64soft/qcasoft；安装后在软件中心管理。' \
        '--action doctor: aggregate read-only checks; may download tools; no service/config changes or Token required.' \
        '--plan: read-only local preflight; no downloads, token, or service changes.' \
        '--env production|test: client business environment (default production); --switch-environment explicitly authorizes a known-environment change.' \
        'Platform is a constraint, not an override. QNAP/Unraid are unavailable; Windows requires install.ps1.' \
        'Synology: DSM 7 default ensure installs/starts a verified SPK; DS220j / DSM 7.1 tested, ARM64 limited to DS220j. DSM 6 and explicit download/install use manual handoff.' \
        'Docker: explicit selection only; no automatic native/container migration.' \
        'Linux: systemd service when available; otherwise a background process as the current user (x86_64/aarch64).' \
        'Process fallback: ~/.local/share/ddnsto; no autostart, supervision or persistence guarantee. Re-run after reboot/recreation. configure/uninstall are not supported.' \
        'OpenWrt: package install/update and offline procd lifecycle; update preserves UCI identity and enabled state.' \
        'Shared options precede business options: --installer-prefix PATH --installer-work-dir PATH --installer-scope system.' \
        'Explicit install on OpenWrt: token optional; automatic Lite selection below 900 MB.' \
        'Linux x86_64/aarch64: --token required without an interactive terminal.'
}

ddnsto_parse_args() {
    TOKEN=
    TOKEN_FILE=
    FORCE_VERSION=
    VERIFY_STATUS=0
    REQUESTED_PLATFORM=auto
    REQUESTED_METHOD=auto
    PLAN_ONLY=0
    ACTION=ensure
    BUSINESS_ENV=production
    SWITCH_ENVIRONMENT=0
    BUSINESS_ENV_FAILURE=
    OUTPUT_DIR=
    DEVICE_NAME=
    NETWORK=
    while [ "$#" -gt 0 ]; do
        case "$1" in
            --token|--token-file|--force-version|--platform|--method|--action|--output-dir|--device-name|--network|--env)
                [ "$#" -ge 2 ] && [ -n "$2" ] || { ddnsto_error "$1 requires a value"; return 2; }
                case "$1" in
                    --token) TOKEN=$2 ;; --token-file) TOKEN_FILE=$2 ;;
                    --platform) REQUESTED_PLATFORM=$2 ;; --method) REQUESTED_METHOD=$2 ;;
                    --action) ACTION=$2 ;;
                    --env) BUSINESS_ENV=$2 ;;
                    --output-dir) OUTPUT_DIR=$2 ;;
                    --device-name) DEVICE_NAME=$2 ;; --network) NETWORK=$2 ;;
                    *) FORCE_VERSION=$2 ;;
                esac
                shift 2 ;;
            --token=*) TOKEN=${1#--token=}; [ -n "$TOKEN" ] || return 2; shift ;;
            --env=*) BUSINESS_ENV=${1#--env=}; shift ;;
            --switch-environment) SWITCH_ENVIRONMENT=1; shift ;;
            --force-version=*) FORCE_VERSION=${1#--force-version=}; shift ;;
            --verify-status) VERIFY_STATUS=1; shift ;;
            --plan) PLAN_ONLY=1; shift ;;
            *) ddnsto_error 'unknown argument (use --help)'; return 2 ;;
        esac
    done
    case "$BUSINESS_ENV" in production|test) ;; *) ddnsto_error '--env must be production or test'; return 2 ;; esac
    if [ "$SWITCH_ENVIRONMENT" = 1 ]; then
        case "$ACTION" in ensure|install|update) ;; *) ddnsto_error '环境切换仅支持 ensure/install/update；服务维护动作不会隐式切换'; return 2 ;; esac
    fi
    case "$REQUESTED_PLATFORM" in auto|linux|openwrt|macos|windows|synology|asus|qnap|unraid) ;; *) ddnsto_error 'unknown platform'; return 2 ;; esac
    case "$REQUESTED_METHOD" in auto|native|docker) ;; *) ddnsto_error 'unknown installation method'; return 2 ;; esac
    [ "$REQUESTED_METHOD" = docker ] || [ -z "$DEVICE_NAME$NETWORK" ] || { ddnsto_error 'device-name/network require explicit Docker'; return 2; }
    case "$NETWORK" in ''|bridge|host) ;; *) ddnsto_error 'network must be bridge or host'; return 2 ;; esac
    if [ -n "$OUTPUT_DIR" ]; then
        case "$ACTION" in install|download) ;; *) ddnsto_error 'output-dir only applies to Synology downloads'; return 2 ;; esac
    fi
    case "$FORCE_VERSION" in ''|lite|standard) ;; *) ddnsto_error 'version must be lite or standard'; return 2 ;; esac
    case "$ACTION" in
        ensure|install|update) ;;
        download)
            [ -z "$TOKEN$TOKEN_FILE$FORCE_VERSION" ] && [ "$VERIFY_STATUS" = 0 ] || {
                ddnsto_error 'download does not accept credentials or installation options'; return 2;
            } ;;
        doctor|status|start|stop|restart|repair|uninstall)
            [ -z "$TOKEN$TOKEN_FILE$FORCE_VERSION" ] && [ "$PLAN_ONLY$VERIFY_STATUS" = 00 ] || {
                ddnsto_error 'service actions do not accept credentials, plan, or installation options'; return 2;
            } ;;
        configure)
            [ -z "$FORCE_VERSION" ] && [ "$PLAN_ONLY$VERIFY_STATUS" = 00 ] || {
                ddnsto_error 'configure does not accept plan or installation options'; return 2;
            } ;;
        *) ddnsto_error 'unknown action'; return 2 ;;
    esac
    if [ "$ACTION" = update ]; then
        [ -z "$TOKEN$TOKEN_FILE" ] || { ddnsto_error 'update preserves existing Token; do not supply credentials'; return 2; }
        [ "$PLAN_ONLY" = 0 ] || { ddnsto_error '--plan cannot be combined with update'; return 2; }
    fi
    if [ "$PLAN_ONLY" = 1 ]; then
        [ -z "$TOKEN$TOKEN_FILE" ] || { ddnsto_error '--plan does not accept credentials'; return 2; }
        return 0
    fi
    if [ -n "$TOKEN_FILE" ]; then
        [ -z "$TOKEN" ] || { ddnsto_error 'choose token or token-file'; return 2; }
        [ -f "$TOKEN_FILE" ] && [ ! -L "$TOKEN_FILE" ] && [ -r "$TOKEN_FILE" ] || { ddnsto_error 'token file must be readable and regular'; return 2; }
        token_bytes=$(wc -c < "$TOKEN_FILE") || return 2
        [ "$token_bytes" -le 16384 ] || { ddnsto_error 'token file exceeds 16 KiB'; return 2; }
        TOKEN=$(cat "$TOKEN_FILE"; printf '.')
        TOKEN=${TOKEN%.}
        TOKEN=${TOKEN%"
"}
        [ -n "$TOKEN" ] || { ddnsto_error 'empty token file'; return 2; }
    fi
    case "$TOKEN" in *"
"*|*"$(printf '\r')"*) ddnsto_error 'token must be one line'; return 2 ;; esac
}

# The client applies this existing assignment override after encrypted boot
# state. Do not replace identity files or guess a server from the console URL.
ddnsto_business_assignment() {
    case "$1" in
        production) printf '%s\n' '{"serverDomain":"kooldns.cn","legacyControlAddr":"tunnel.kooldns.cn:4445"}' ;;
        test) printf '%s\n' '{"serverDomain":"toany.net","legacyControlAddr":"tunnel.toany.net:4445","controlWssURLs":["wss://web.toany.net:9445/ws/control"],"publicWssURLs":["wss://web.toany.net:9445/__ws/public"]}' ;;
        *) return 2 ;;
    esac
}

ddnsto_business_error() {
    BUSINESS_ENV_FAILURE=$1
    if command -v ddnsto_flow_error >/dev/null 2>&1; then
        ddnsto_flow_error "$1" "$2" '未更改业务配置；请核对已有服务环境后重试'
    else
        ddnsto_error "$1：$2"; return 2
    fi
}

ddnsto_business_match() {
    case "$1" in production|test) ;; *) ddnsto_business_error E_ENV_UNKNOWN '历史配置或服务参数的业务环境无法确认；未更改设备'; return 2 ;; esac
    [ "$1" = "${BUSINESS_ENV:-production}" ] && return 0
    [ "${SWITCH_ENVIRONMENT:-0}" = 1 ] || {
        ddnsto_business_error E_ENV_SWITCH '业务环境不同；确认后使用 --switch-environment；未更改设备'; return 2;
    }
}

ddnsto_business_environment_preflight() {
    case "$detected_platform" in
        openwrt) ddnsto_business_service_file "${DDNSTO_SERVICE_PATH:-/etc/init.d/ddnsto}" || return $? ;;
        synology) ddnsto_business_service_file /var/packages/ddnsto/scripts/start-stop-status || return $? ;;
        asus)
            ddnsto_business_asus_service_file /koolshare/scripts/ddnsto_config.sh || return $?
            ddnsto_business_asus_service_file /koolshare/init.d/S70ddnsto.sh || return $? ;;
    esac
    [ "${BUSINESS_ENV:-production}" = test ] || return 0
    if [ "${REQUESTED_METHOD:-native}" = docker ]; then
        ddnsto_error 'E_ENV_UNSUPPORTED：现有 Docker 入口未验证 assignment 持久化；未修改容器'; return 2
    fi
    case "$detected_platform" in
        linux)
            case "${DDNSTO_VERSION:-}" in ''|4.2.8|4.2.9) ;; *)
                ddnsto_error 'E_ENV_VERSION：测试业务环境仅验证 4.2.8/4.2.9 assignment 协议；未修改设备'; return 2 ;;
            esac
            command -v jq >/dev/null 2>&1 || { ddnsto_error 'E_ENV_DEPENDENCY：测试业务环境需要 jq，请先安装系统 jq；未修改设备'; return 2; }
            return 0 ;;
        openwrt) env_reason='已发布 procd 模板仅传入 Token/index，未提供服务器 assignment 配置入口' ;;
        synology) env_reason='已发布 SPK 启动器未提供服务器 assignment 环境配置入口' ;;
        asus) env_reason='各软件中心渠道启动脚本未提供已验证的统一服务器 assignment 配置入口' ;;
        *) env_reason='平台尚未提供可验证的测试业务环境服务配置' ;;
    esac
    ddnsto_error "E_ENV_UNSUPPORTED：$env_reason；未修改设备，不会回退到正式环境"
    return 2
}

ddnsto_business_asus_service_file() (
    [ -e "$1" ] || [ -L "$1" ] || exit 0
    service_file=$1
    if [ -L "$service_file" ]; then
        service_link=$(readlink "$service_file") || exit 2
        case "$service_file:$service_link" in
            /koolshare/init.d/S70ddnsto.sh:/koolshare/scripts/ddnsto_config.sh)
                [ -f /koolshare/scripts/ddnsto_config.sh ] || { ddnsto_business_match unknown; exit 2; }
                ddnsto_business_asus_service_file /koolshare/scripts/ddnsto_config.sh
                exit $? ;;
            /koolshare/scripts/ddnsto_config.sh:/jffs/.ddnsto-installer/current/ddnsto_config.sh|/koolshare/init.d/S70ddnsto.sh:/jffs/.ddnsto-installer/current/S70ddnsto.sh)
                service_file=$(readlink -f "$service_file") || exit 2
                ddnsto_asus_safe_file "$service_file" || { ddnsto_business_match unknown; exit 2; } ;;
            *) ddnsto_business_match unknown; exit 2 ;;
        esac
    fi
    # Only read vendor scripts; never source or execute them. Firmware's
    # writable software-center directories remain an inherited trust boundary.
    service_fields=$(_ddnsto_asus_metadata "$service_file") || { ddnsto_business_match unknown; exit 2; }
    set -- $service_fields
    [ "$1" = 0 ] && [ "$4" = - ] || { ddnsto_business_match unknown; exit 2; }
    case "$2" in [4567][0145][0145]) ;; *) ddnsto_business_match unknown; exit 2 ;; esac
    ddnsto_business_service_file "$service_file"
)

ddnsto_business_service_file() {
    [ -e "$1" ] || return 0
    [ -f "$1" ] && [ ! -L "$1" ] && [ -r "$1" ] || { ddnsto_business_match unknown; return 2; }
    # Conservative negative check, additional to the platform's ownership and
    # package checks. Never rewrite vendor launchers to force a business server.
    env_scan=0
    grep -E -i -q 'DDNSTO_.*(SERVER|WSS)|[[:space:]]-r([[:space:]]|=)|remote_?addr|server_?addr|serverAssignment' "$1" || env_scan=$?
    [ "$env_scan" = 1 ] || { ddnsto_business_match unknown; return 2; }
}

# Inspect marker existence only. Never source vendor configuration as shell code.
ddnsto_appliance_platform() {
    appliance_root=${1:-}
    if [ -f "$appliance_root/etc/synoinfo.conf" ] || [ -d "$appliance_root/usr/syno" ]; then
        printf '%s\n' synology
    elif [ -f "$appliance_root/etc/config/uLinux.conf" ]; then
        printf '%s\n' qnap
    elif [ -f "$appliance_root/etc/unraid-version" ]; then
        printf '%s\n' unraid
    elif [ -x "$appliance_root/bin/nvram" ] && { [ -d "$appliance_root/koolshare" ] || [ -f "$appliance_root/www/Advanced_System_Content.asp" ]; }; then
        printf '%s\n' asus
    fi
}

ddnsto_detect_platform() {
    detected_platform=$(ddnsto_appliance_platform)
    if [ -z "$detected_platform" ]; then
        # Some released zsetup versions report appliances in os, others may
        # report device. Missing device is tolerated; it is not a new dependency.
        for platform_fact in "$os" "${device:-}"; do
            case "$platform_fact" in
                synology|dsm) detected_platform=synology; break ;;
                qnap|qts) detected_platform=qnap; break ;;
                unraid) detected_platform=unraid; break ;;
            esac
        done
    fi
    if [ -z "$detected_platform" ]; then
        case "$os:$package_manager" in
            openwrt:opkg|openwrt:apk) detected_platform=openwrt ;;
            ubuntu:*|debian:*|centos:*|rhel:*|linux:*) detected_platform=linux ;;
            *) ddnsto_error "unsupported platform: $os/$package_manager"; return 2 ;;
        esac
    fi
    if [ "$REQUESTED_PLATFORM" != auto ] && [ "$REQUESTED_PLATFORM" != "$detected_platform" ]; then
        ddnsto_error "platform mismatch: requested $REQUESTED_PLATFORM, detected $detected_platform; use the matching device command"
        return 2
    fi
}

ddnsto_validate_action_options() {
    case "$ACTION" in
        ensure|install|update|download) return 0 ;;
        *) [ -z "$FORCE_VERSION${OUTPUT_DIR:-}" ] && [ "$VERIFY_STATUS" = 0 ] || {
            ddnsto_error 'selected service action does not accept installation options'; return 2;
        } ;;
    esac
}

ddnsto_validate_platform_options() {
    ddnsto_validate_action_options || return $?
    if [ "$detected_platform" != synology ]; then
        [ -z "${OUTPUT_DIR:-}" ] && [ "$ACTION" != download ] || { ddnsto_error 'download and output-dir require Synology'; return 2; }
    fi
    if [ "$detected_platform" = linux ]; then
        [ "$VERIFY_STATUS" = 0 ] || { ddnsto_error '--verify-status is only supported on OpenWrt'; return 2; }
    fi
}

ddnsto_local_platform() {
    [ "$(uname -s)" = Linux ] || { ddnsto_error 'unsupported platform'; return 2; }
    os=linux package_manager=unknown device=
    if [ -f /etc/openwrt_release ]; then
        os=openwrt
        if command -v opkg >/dev/null 2>&1; then package_manager=opkg
        elif command -v apk >/dev/null 2>&1; then package_manager=apk; fi
    fi
    ddnsto_detect_platform || return $?
}

ddnsto_plan() {
    # No bootstrap in preview mode. Actual installation uses zsetup context;
    # local preflight is deliberately labelled, not an installation guarantee.
    ddnsto_local_platform || return $?
    if [ "$detected_platform" = synology ]; then ddnsto_synology_download; return $?; fi
    if [ "$detected_platform" = asus ]; then
        ddnsto_asus_facts || return $?
        printf '%s\n' 'facts_source=local-preflight' 'platform=asus' "channel=$ASUS_CHANNEL" "arch=$ASUS_ARCH" "client_version=$(ddnsto_asus_version "$ASUS_CHANNEL")" 'native_status=requires-plugin-preflight' 'installation_performed=false'
        return 0
    fi
    [ -z "${OUTPUT_DIR:-}" ] && [ "$ACTION" != download ] || { ddnsto_error 'download and output-dir require Synology'; return 2; }
    case "$(uname -m)" in
        x86_64|amd64) arch=x86_64 ;;
        aarch64|arm64) arch=aarch64 ;;
        armv7l|armv7) arch=armv7 ;;
        mipsel|mipsle) arch=mipsel ;;
        *) ddnsto_error 'unsupported architecture'; return 2 ;;
    esac
    native_status=executor-unavailable client_version=unavailable
    case "$detected_platform:$arch" in
        linux:x86_64|linux:aarch64)
            [ "${DDNSTO_VERSION:-4.2.9}" = 4.2.9 ] || { ddnsto_error 'no pinned artifact for requested version'; return 2; }
            [ "$VERIFY_STATUS" = 0 ] || { ddnsto_error '--verify-status is only supported on OpenWrt'; return 2; }
            native_status=requires-service-preflight
            client_version=${DDNSTO_VERSION:-4.2.9}
            if [ "$FORCE_VERSION" = lite ]; then
                ddnsto_process_product_metadata zig || return $?
                client_version=$PROCESS_VERSION
            fi ;;
        openwrt:*)
            native_status=requires-package-preflight
            client_version=standard-4.2.8-or-lite-4.2.8 ;;
    esac
    printf '%s\n' 'facts_source=local-preflight' "platform=$detected_platform" "arch=$arch" \
        "requested_method=$REQUESTED_METHOD" "native_status=$native_status" "client_version=$client_version" \
        "docker_probe=$(ddnsto_probe_docker)" 'docker_installable=false' 'installation_performed=false'
    [ "$REQUESTED_METHOD" != docker ] && [ "$native_status" != executor-unavailable ] || return 2
}

ddnsto_prompt_token() (
    exec 3<>/dev/tty
    terminal_state=$(stty -g <&3)
    trap 'stty "$terminal_state" <&3; printf "\n" >&3' EXIT
    trap 'exit 129' HUP
    trap 'exit 130' INT
    trap 'exit 143' TERM
    stty echo <&3
    printf 'DDNSTO token: ' >&3
    IFS= read -r entered_token <&3
    printf '%s' "$entered_token"
)

# DDNSTO actions use the shared protected service coordinator, never flat paths.
ddnsto_zsetup_version_compatible() (
    managed_version=${1#zsetup }
    old_ifs=$IFS
    IFS=.
    set -- $managed_version
    IFS=$old_ifs
    [ "$#" = 3 ] || return 1
    for managed_part in "$@"; do
        [ -n "$managed_part" ] || return 1
        case "$managed_part" in *[!0-9]*) return 1 ;; esac
    done
    [ "$1" -gt 0 ] || { [ "$1" = 0 ] && [ "$2" -ge 5 ]; }
)

ddnsto_managed_native() {
    # Standalone actions bootstrap the platform stable before entering this
    # function. Installer mode receives the already verified current zsetup.
    [ -n "${ZSETUP_BIN:-}" ] && [ -x "$ZSETUP_BIN" ] || {
        ddnsto_error 'managed action requires the verified zsetup selected by the shared bootstrap'
        return 2
    }
    managed_version=$("$ZSETUP_BIN" --version 2>/dev/null) || managed_version=
    ddnsto_zsetup_version_compatible "$managed_version" && return 0
    ddnsto_error 'managed action requires zsetup >= 0.5.0'
    return 2
}

ddnsto_linux_environment() {
    # Legacy installations without an environment record use production.
    # A boot identity file alone is not an explicit environment selection.
    BUSINESS_CURRENT_ENV=production
    business_environment_line=
    if [ -f "$SERVICE_CONFIG" ] && grep -E -i -q '"(remoteAddr|serverAddr|serverAssignment|serverDomain|bootConfigPath)"[[:space:]]*:' "$SERVICE_CONFIG"; then
        ddnsto_business_match unknown; return 2
    fi
    if [ ! -f "$SERVICE_UNIT" ]; then
        ddnsto_business_match "$BUSINESS_CURRENT_ENV"; return $?
    fi
    [ ! -L "$SERVICE_UNIT" ] || return 2
    while IFS= read -r business_line || [ -n "$business_line" ]; do
        case "$business_line" in
            Environment=*)
                [ -z "$business_environment_line" ] || { ddnsto_business_match unknown; return 2; }
                business_environment_line=$business_line ;;
        esac
    done < "$SERVICE_UNIT"
    if [ -n "$business_environment_line" ]; then
        BUSINESS_CURRENT_ENV=unknown
        for business_candidate in production test; do
            if [ "$business_environment_line" = "Environment='DDNSTO_TEST_SERVER_ASSIGNMENT_JSON=$(ddnsto_business_assignment "$business_candidate")'" ]; then
                BUSINESS_CURRENT_ENV=$business_candidate
            fi
        done
    fi
    ddnsto_business_match "$BUSINESS_CURRENT_ENV"
}

ddnsto_linux_environment_capability() {
    [ "${BUSINESS_ENV:-production}" = test ] || [ "${SWITCH_ENVIRONMENT:-0}" = 1 ] || return 0
    # Packed reviewed clients do not retain a searchable plaintext marker.
    # Use zsetup's checksum and the compiled product identity without executing
    # the client. Keep the historical marker check for previously supported bytes.
    if command -v ddnsto_linux_assignment_sha >/dev/null 2>&1; then
        business_expected_sha=$(ddnsto_linux_assignment_sha) || business_expected_sha=
        if [ -n "$business_expected_sha" ] && [ -n "${ZSETUP_BIN:-}" ]; then
            business_actual_sha=$("$ZSETUP_BIN" checksum "$1" 2>/dev/null) || business_actual_sha=
            [ "$business_actual_sha" != "$business_expected_sha" ] || return 0
        fi
    fi
    # This is only a fail-closed negative capability check on already verified
    # product bytes, not a substitute for the pinned digest/source review.
    # Do not run a client to test network selection: even a probe could bind it.
    LC_ALL=C grep -a -F -q 'DDNSTO_TEST_SERVER_ASSIGNMENT_JSON' "$1" || {
        ddnsto_business_error E_ENV_CAPABILITY '已校验客户端未包含审核的 assignment 能力；未启动或切换服务'; return 2;
    }
}

ddnsto_linux_register_environment() {
    business_assignment=$(ddnsto_business_assignment "${BUSINESS_ENV:-production}") || return 2
    # The complete previous unit is already in the service transaction backup.
    # Rewrite only our closed-vocabulary assignment, never execute config data.
    while IFS= read -r business_line || [ -n "$business_line" ]; do
        case "$business_line" in
            Environment=*) ;;
            '[Service]') printf '%s\n' "$business_line" "Environment='DDNSTO_TEST_SERVER_ASSIGNMENT_JSON=$business_assignment'" ;;
            *) printf '%s\n' "$business_line" ;;
        esac
    done < "$SERVICE_UNIT" > "$transaction_dir/business-unit" || return 12
    installer_exec_native "$ZSETUP_BIN" capture -o "$SERVICE_UNIT" --max-bytes 16384 --min-free-bytes "$INSTALLER_RESERVE" -- cat "$transaction_dir/business-unit"
}

ddnsto_privilege_args() {
    case "${ACTION:-install}" in ensure|install|update) ;; *) return 2 ;; esac
    DDNSTO_ROOT_ACTION=${ACTION:-install}
    DDNSTO_ROOT_TOKEN=$TOKEN
    DDNSTO_ROOT_ENV=${BUSINESS_ENV:-production}
    DDNSTO_ROOT_SWITCH_ENVIRONMENT=${SWITCH_ENVIRONMENT:-0}
    case "$DDNSTO_ROOT_ENV:$DDNSTO_ROOT_SWITCH_ENVIRONMENT" in production:0|production:1|test:0|test:1) ;; *) return 2 ;; esac
    [ "$DDNSTO_ROOT_ACTION" != update ] || [ -z "$TOKEN" ]
}

# Update only the verified managed ExecStart/condition, preserving unit options
# and every configuration byte. No product -u invocation during an update.
ddnsto_managed_rewrite_unit() {
    [ "$SERVICE_HAD_UNIT" = 1 ] || { ddnsto_error 'update requires an owned service'; return 2; }
    installer_service_quote_unit
}

# The reviewed 4.2.8 and 4.2.9 clients define this local health protocol. Historical
# explicit version overrides retain the upstream systemd health checks.
ddnsto_service_health() {
    if command -v ddnsto_linux_current_variant >/dev/null 2>&1 &&
        [ "$(ddnsto_linux_current_variant)" = zig ]; then
        ddnsto_ensure_linux_running
        return $?
    fi
    if [ "${DDNSTO_ENSURE_ACTIVE:-0}" = 1 ]; then
        ddnsto_ensure_linux_running || return 13
    fi
    case "${version_num:-}" in 4.2.8|4.2.9) ;; *) return 0 ;; esac
    managed_health_attempt=0
    while [ "$managed_health_attempt" -lt 5 ]; do
        if ddnsto_managed_health_probe; then return 0; fi
        managed_health_attempt=$((managed_health_attempt + 1))
        sleep 1
    done
    ddnsto_error 'local client health failed; rolling back (cloud status unverified)'
    return 13
}

ddnsto_managed_health_probe() (
    managed_info=${SERVICE_CONFIG%/*}/.ddnsto_http_addr.json
    [ -f "$managed_info" ] && [ ! -L "$managed_info" ] || exit 13
    [ "$("$ZSETUP_BIN" storage "$managed_info" get system_protected)" = true ] || exit 13
    installer_file_size "$managed_info" || exit 13
    [ "$INSTALLER_FILE_SIZE" -le 1024 ] || exit 13
    info=$(cat "$managed_info") || exit 13
    case "$info" in '{"addr":"127.0.0.1:'*'","pid":'*',"startedAt":"'*'"}') ;; *) exit 13 ;; esac
    port=${info#*127.0.0.1:}; port=${port%%\"*}
    pid=${info#*\"pid\":}; pid=${pid%%,*}
    case "$port:$pid" in *[!0-9:]*|:*|*:) exit 13 ;; esac
    [ "${#port}" -le 5 ] && [ "$port" -gt 0 ] && [ "$port" -le 65535 ] || exit 13
    [ "${#pid}" -le 10 ] && [ "$pid" -gt 0 ] || exit 13
    [ "$(readlink "/proc/$pid/exe")" = "$SERVICE_EXEC" ] || exit 13
    unset http_proxy https_proxy HTTP_PROXY HTTPS_PROXY ALL_PROXY all_proxy
    no_proxy='*'; NO_PROXY='*'; export no_proxy NO_PROXY
    if command -v curl >/dev/null 2>&1; then
        set -- curl -q --noproxy '*' -fsS --connect-timeout 1 --max-time 2 "http://127.0.0.1:$port/healthz"
    elif command -v wget >/dev/null 2>&1; then
        WGETRC=/dev/null; export WGETRC
        set -- wget -q -T 2 -O - "http://127.0.0.1:$port/healthz"
    else exit 13; fi
    installer_exec_native "$ZSETUP_BIN" capture -o "$transaction_dir/client-health" --max-bytes 16 --timeout 3s -- "$@" >/dev/null 2>&1 || exit 13
    [ "$(cat "$transaction_dir/client-health")" = ok ] || exit 13
)

# Read-only ownership proof; no mkdir, lock, package query or configuration read.
# The service adapter rechecks under its destination lock before any mutation.
ddnsto_managed_owned() {
    installer_layout ddnsto system || return $?
    [ "$INSTALLER_SCOPE" = system ] || return 2
    SERVICE_APP=ddnsto
    SERVICE_NAME=com.linkease.ddnstoshell.service
    SERVICE_UNIT=/etc/systemd/system/$SERVICE_NAME
    SERVICE_BACKEND=systemd
    SERVICE_CONFIG=/etc/ddnsto/ddnsto-config.json
    for managed_path in "$INSTALLER_PREFIX" "$INSTALLER_PREFIX/.managed" "$SERVICE_UNIT"; do
        [ "$("$ZSETUP_BIN" storage "$managed_path" get system_protected)" = true ] || return 12
    done
    [ -f "$INSTALLER_PREFIX/.managed" ] && [ ! -L "$INSTALLER_PREFIX/.managed" ] || {
        ddnsto_error 'managed installation required; legacy migration is not automatic'; return 2;
    }
    installer_file_size "$INSTALLER_PREFIX/.managed" || return 2
    [ "$INSTALLER_FILE_SIZE" = 7 ] || return 2
    IFS= read -r managed_owner < "$INSTALLER_PREFIX/.managed" || return 2
    [ "$managed_owner" = ddnsto ] || return 2
    if [ "${1:-}" = locked ]; then
        [ "${SERVICE_DEST_LOCK_HELD:-0}" = 1 ] || return 2
        ddnsto_managed_lock_owner "$INSTALLER_PREFIX/.service-lock" || return 2
    else
        [ ! -e "$INSTALLER_PREFIX/.service-lock" ] && [ ! -L "$INSTALLER_PREFIX/.service-lock" ] || {
            ddnsto_error 'active or interrupted service transaction requires recovery'; return 2;
        }
    fi
    installer_service_read_current || return $?
    [ -n "$SERVICE_OLD" ] || return 2
    [ "$SERVICE_HAD_UNIT" = 1 ] || [ "${ACTION:-}" = repair ] || return 2
    ddnsto_managed_receipt "$SERVICE_OLD" || return $?
    SERVICE_EXEC="$INSTALLER_PREFIX/$SERVICE_OLD/bin/ddnsto"
    version_num=${SERVICE_OLD#versions/}
    ddnsto_linux_environment || return $?
    ddnsto_linux_environment_capability "$SERVICE_EXEC" || return $?
}

# Called by the shared service coordinator for install/update as well as local
# writes. Same non-stealable machine lease as native packages and Docker.
ddnsto_service_lock() {
    DDNSTO_ZIG_NEW_RUNTIME=0
    DDNSTO_GLOBAL_HELD=0; DDNSTO_UNINSTALL_BACKUP=; DDNSTO_UNINSTALL_MOVED=0
    INSTALLER_CLEANUP_HOOK=ddnsto_managed_cleanup
    DDNSTO_GLOBAL_LOCK=/etc/zsetup/install-locks/ddnsto
    [ "$("$ZSETUP_BIN" storage "$DDNSTO_GLOBAL_LOCK" get system_protected)" = true ] || return 12
    umask 022
    mkdir -p /etc/zsetup/install-locks || return 12
    [ "$("$ZSETUP_BIN" storage /etc/zsetup/install-locks get system_protected)" = true ] || return 12
    umask 077
    mkdir "$DDNSTO_GLOBAL_LOCK" 2>/dev/null || {
        ddnsto_error 'active or interrupted machine-wide DDNSTO transaction requires recovery'; return 2;
    }
    DDNSTO_GLOBAL_HELD=1
    printf '%s\n' "$$" > "$DDNSTO_GLOBAL_LOCK/owner" || return 12
    # Recheck method conflict under the same lock used by Docker writers.
    [ ! -e /etc/ddnsto-docker ] && [ ! -L /etc/ddnsto-docker ] || {
        ddnsto_error 'Docker state conflicts with native installation'; return 2;
    }
    # Install/update already performed a preliminary read. Authenticate an
    # existing installation again under the global lease, before snapshots.
    if [ -n "${SERVICE_OLD:-}" ]; then
        ddnsto_managed_owned || return $?
        ddnsto_managed_effective || {
            ddnsto_error 'effective systemd service is not exclusively owned'; return 2;
        }
    fi
    if command -v ddnsto_ensure_linux_locked >/dev/null 2>&1; then
        ddnsto_ensure_linux_locked || return $?
    fi
}

ddnsto_managed_lock_owner() {
    [ -d "$1" ] && [ ! -L "$1" ] || return 2
    [ "$("$ZSETUP_BIN" storage "$1/owner" get system_protected)" = true ] || return 12
    installer_file_size "$1/owner" || return 2
    [ "$INSTALLER_FILE_SIZE" -le 16 ] || return 2
    [ "$(cat "$1/owner")" = "$$" ]
}

# Receipt trust is the same protected-file trust as install-service cached
# versions, with a closed inventory for DDNSTO's single binary and wrapper.
ddnsto_managed_receipt() (
    case "$1" in versions/*) ;; *) exit 2 ;; esac
    v=${1#versions/}; installer_service_version "$v" || exit 2
    dir="$INSTALLER_PREFIX/$1"
    for f in "$dir" "$dir/bin" "$dir/.files" "$dir/.arch" "$dir/.artifact-sha256" "$dir/bin/ddnsto" "$dir/bin/.service-run"; do
        [ "$("$ZSETUP_BIN" storage "$f" get system_protected)" = true ] || exit 12
        [ ! -L "$f" ] || exit 2
    done
    [ -d "$dir" ] && [ -d "$dir/bin" ] || exit 2
    for f in "$dir"/* "$dir"/.[!.]* "$dir"/..?*; do
        [ -e "$f" ] || [ -L "$f" ] || continue
        case "${f##*/}" in bin|.files|.arch|.artifact-sha256) ;; *) exit 2 ;; esac
    done
    for f in "$dir/bin"/* "$dir/bin"/.[!.]* "$dir/bin"/..?*; do
        [ -e "$f" ] || [ -L "$f" ] || continue
        case "${f##*/}" in ddnsto|.service-run) ;; *) exit 2 ;; esac
    done
    for f in .files .arch .artifact-sha256; do
        installer_file_size "$dir/$f" || exit 2
        [ "$INSTALLER_FILE_SIZE" -le 160 ] || exit 2
    done
    [ "$(cat "$dir/.files")" = "$(printf '.service-run\nddnsto')" ] || exit 2
    case "$(cat "$dir/.arch")" in x86_64|aarch64|armv7) ;; *) exit 2 ;; esac
    sha=$(cat "$dir/.artifact-sha256")
    [ "${#sha}" = 64 ] || exit 2
    case "$sha" in *[!a-f0-9]*) exit 2 ;; esac
    for f in ddnsto .service-run; do
        installer_file_size "$dir/bin/$f" || exit 2
        [ "$INSTALLER_FILE_SIZE" -gt 0 ] && [ "$INSTALLER_FILE_SIZE" -le 67108864 ] && [ -x "$dir/bin/$f" ] || exit 2
    done
    installer_file_size "$dir/bin/.service-run" || exit 2
    [ "$INSTALLER_FILE_SIZE" -le 4096 ] || exit 2
    installer_service_replace "$dir/bin/ddnsto" "'" "'\\''"
    if [ "$(cat "$dir/bin/.service-run")" = "$(printf '#!/bin/sh\nexec '\''%s'\'' run\n' "$service_replaced")" ]; then exit 0; fi
    if command -v ddnsto_layout_wrapper >/dev/null 2>&1 &&
        [ "$(cat "$dir/bin/.service-run")" = "$(ddnsto_layout_wrapper)" ]; then exit 0; fi
    # The alternate wrapper is accepted only with the reviewed Zig product
    # receipt. A wrapper-shaped arbitrary installation is not a migration.
    arch=$(cat "$dir/.arch")
    ddnsto_process_product_metadata zig || exit 2
    [ "$v" = "$PROCESS_VERSION" ] && [ "$sha" = "$PROCESS_DIGEST" ] || exit 2
    [ "$(cat "$dir/bin/.service-run")" = "$(ddnsto_zig_service_wrapper "$dir/bin/ddnsto" "${SERVICE_CONFIG%/*}/.ddnsto-zig.yaml")" ] || exit 2
)

ddnsto_managed_property() {
    installer_exec_native "$ZSETUP_BIN" run -- systemctl show "--property=$1" --value "$SERVICE_NAME"
}

# Prove loaded state as well as the file: matching one ExecStart line alone
# cannot authorize hooks, drop-ins, a stale loaded unit, or a foreign fragment.
ddnsto_managed_effective() {
    managed_fragment=$(ddnsto_managed_property FragmentPath) || return 2
    managed_load=$(ddnsto_managed_property LoadState) || return 2
    managed_reload=$(ddnsto_managed_property NeedDaemonReload) || return 2
    [ "$managed_reload" = no ] || return 2
    for managed_property in DropInPaths ExecCondition ExecStartPre ExecStartPost ExecStop ExecStopPost ExecReload RootDirectory RootImage User Group WorkingDirectory BindPaths BindReadOnlyPaths; do
        managed_value=$(ddnsto_managed_property "$managed_property") || return 2
        [ -z "$managed_value" ] || return 2
    done
    managed_value=$(ddnsto_managed_property Environment) || return 2
    if [ -n "$managed_value" ]; then
        managed_assignment="DDNSTO_TEST_SERVER_ASSIGNMENT_JSON=$(ddnsto_business_assignment "$BUSINESS_CURRENT_ENV")" || return 2
        # systemd renders embedded double quotes escaped on some releases.
        installer_service_replace "$managed_assignment" '"' '\"'
        case "$managed_value" in "$managed_assignment"|"$service_replaced"|"\"$service_replaced\"") ;; *) return 2 ;; esac
    else
        [ -z "${business_environment_line:-}" ] || return 2
    fi
    managed_env=$(ddnsto_managed_property EnvironmentFiles) || return 2
    if [ -n "$managed_env" ]; then
        managed_optional=/etc/sysconfig/com.linkease.ddnstoshell
        [ "$managed_env" = "$managed_optional (ignore_errors=yes)" ] || return 2
        [ "$("$ZSETUP_BIN" storage "$managed_optional" get system_protected)" = true ] || return 12
        [ ! -e "$managed_optional" ] && [ ! -L "$managed_optional" ] || return 2
    fi
    managed_exec=$(ddnsto_managed_property ExecStart) || return 2
    if [ "$SERVICE_HAD_UNIT" = 0 ]; then
        [ "$ACTION" = repair ] && [ "$managed_load" = not-found ] && [ -z "$managed_fragment" ] && [ -z "$managed_exec" ] || return 2
        [ ! -e "$SERVICE_UNIT" ] && [ ! -L "$SERVICE_UNIT" ] || return 2
    else
        [ "$managed_load" = loaded ] && [ "$managed_fragment" = "$SERVICE_UNIT" ] || return 2
        case "$managed_exec" in
            "{ path=/bin/sh ; argv[]=/bin/sh ${SERVICE_EXEC%/*}/.service-run ; ignore_errors=no ; "*' }') ;;
            *) return 2 ;;
        esac
        [ -z "${managed_exec#*\}}" ] || return 2
    fi
    managed_state=$(ddnsto_managed_property ActiveState) || return 2
    case "$managed_state" in active) [ "$SERVICE_HAD_UNIT" = 1 ] || return 2 ;; inactive|failed) ;; *) return 2 ;; esac
    managed_enabled=$(ddnsto_managed_property UnitFileState) || return 2
    case "$managed_enabled" in enabled|disabled) ;; '') [ "$SERVICE_HAD_UNIT" = 0 ] || return 2 ;; *) return 2 ;; esac
}

ddnsto_managed_cleanup() {
    # A failed stop is not permission to rewrite a running service's files.
    if [ "$SERVICE_CHANGED" = 1 ]; then
        installer_service_manager stop || return 1
        managed_stopped=$(ddnsto_managed_property ActiveState) || return 1
        case "$managed_stopped" in inactive|failed) ;; *) return 1 ;; esac
    fi
    if [ "${DDNSTO_UNINSTALL_MOVED:-0}" = 1 ]; then
        for managed_entry in versions current previous .managed; do
            if [ -e "$DDNSTO_UNINSTALL_BACKUP/$managed_entry" ] || [ -L "$DDNSTO_UNINSTALL_BACKUP/$managed_entry" ]; then
                [ ! -e "$INSTALLER_PREFIX/$managed_entry" ] && [ ! -L "$INSTALLER_PREFIX/$managed_entry" ] || return 1
                mv "$DDNSTO_UNINSTALL_BACKUP/$managed_entry" "$INSTALLER_PREFIX/$managed_entry" || return 1
            fi
        done
        DDNSTO_UNINSTALL_MOVED=0
    fi
    if command -v ddnsto_layout_restore >/dev/null 2>&1; then ddnsto_layout_restore || return 1; fi
    installer_service_cleanup || return 1
    if [ "${DDNSTO_ZIG_NEW_RUNTIME:-0}" = 1 ] && [ "${SERVICE_GOOD:-0}" != 1 ]; then
        managed_runtime="${SERVICE_CONFIG%/*}/.ddnsto-zig.yaml"
        [ ! -L "$managed_runtime" ] || return 1
        [ "$("$ZSETUP_BIN" storage "$managed_runtime" get system_protected)" = true ] || return 1
        rm -f "$managed_runtime" || return 1
        # Registration was fresh, and rollback above has removed its unit,
        # configuration and version. Do not leave an empty ownership marker
        # that makes the same command look like a damaged existing install.
        [ -z "$SERVICE_OLD" ] && [ "$SERVICE_HAD_CONFIG" = 0 ] && [ "$SERVICE_HAD_UNIT" = 0 ] || return 1
        [ ! -e "$SERVICE_CONFIG" ] && [ ! -e "$SERVICE_UNIT" ] || return 1
        [ ! -e "$INSTALLER_PREFIX/current" ] && [ ! -L "$INSTALLER_PREFIX/current" ] || return 1
        [ "$("$ZSETUP_BIN" storage "$INSTALLER_PREFIX/.managed" get system_protected)" = true ] || return 1
        [ ! -L "$INSTALLER_PREFIX/.managed" ] && [ "$(cat "$INSTALLER_PREFIX/.managed")" = ddnsto ] || return 1
        installer_transaction_release_files || return 1
        rmdir "$INSTALLER_PREFIX/versions" || return 1
        rm -f "$INSTALLER_PREFIX/.managed" || return 1
        if [ "$INSTALLER_WORK_ROOT" = "$INSTALLER_PREFIX/.staging" ]; then
            rmdir "$INSTALLER_WORK_ROOT" || return 1
        fi
        rmdir "$INSTALLER_PREFIX" || return 1
        DDNSTO_ZIG_NEW_RUNTIME=0
    fi
    if [ "${DDNSTO_GLOBAL_HELD:-0}" = 1 ]; then
        ddnsto_managed_lock_owner "$DDNSTO_GLOBAL_LOCK" || return 1
        rm -f "$DDNSTO_GLOBAL_LOCK/owner" || return 1
        rmdir "$DDNSTO_GLOBAL_LOCK" || return 1
        DDNSTO_GLOBAL_HELD=0
    fi
}

ddnsto_managed_uninstall_inventory() {
    for managed_entry in "$INSTALLER_PREFIX"/* "$INSTALLER_PREFIX"/.[!.]* "$INSTALLER_PREFIX"/..?*; do
        [ -e "$managed_entry" ] || [ -L "$managed_entry" ] || continue
        case "${managed_entry##*/}" in versions|current|previous|.managed|.staging|.service-lock) ;; *) return 2 ;; esac
    done
    [ -d "$INSTALLER_PREFIX/versions" ] && [ ! -L "$INSTALLER_PREFIX/versions" ] || return 2
    for managed_entry in "$INSTALLER_PREFIX/versions"/* "$INSTALLER_PREFIX/versions"/.[!.]* "$INSTALLER_PREFIX/versions"/..?*; do
        [ -e "$managed_entry" ] || [ -L "$managed_entry" ] || continue
        ddnsto_managed_receipt "versions/${managed_entry##*/}" || return 2
    done
    if [ -e "$INSTALLER_PREFIX/previous" ] || [ -L "$INSTALLER_PREFIX/previous" ]; then
        [ -L "$INSTALLER_PREFIX/previous" ] || return 2
        ddnsto_managed_receipt "$(readlink "$INSTALLER_PREFIX/previous")" || return 2
    fi
}

ddnsto_managed_write() (
    # This subshell owns traps and flags. Caller/environment flags never grant
    # permission to bypass another coordinator's locks.
    SERVICE_CHANGED=0; SERVICE_NEW_VERSION=0; SERVICE_CANDIDATE=; SERVICE_GOOD=0
    SERVICE_DEST_LOCK_HELD=0; SERVICE_CONFIG_TOUCHED=0; SERVICE_HAD_CONFIG=0
    SERVICE_WAS_ACTIVE=0; SERVICE_WAS_ENABLED=0; DDNSTO_GLOBAL_HELD=0
    LAYOUT_READY=0; LAYOUT_CHANGED=0
    INSTALLER_CLEANUP_HOOK=
    [ "$("$ZSETUP_BIN" storage / get effective_uid)" = 0 ] || {
        ddnsto_error 'local writes require a root shell: run sudo -i, then rerun the installer in that shell'; exit 2;
    }
    ddnsto_managed_owned || exit $?
    INSTALLER_WORK_ROOT="$INSTALLER_PREFIX/.staging"
    INSTALLER_RESERVE=8388608
    if command -v ddnsto_linux_current_variant >/dev/null 2>&1 &&
        [ "$(ddnsto_linux_current_variant)" = zig ]; then INSTALLER_RESERVE=1048576; fi
    [ "$("$ZSETUP_BIN" storage "$INSTALLER_WORK_ROOT" get system_protected)" = true ] || exit 12
    installer_transaction_begin || exit $?
    INSTALLER_CLEANUP_HOOK=ddnsto_managed_cleanup
    ddnsto_service_lock || exit $?
    mkdir "$INSTALLER_PREFIX/.service-lock" 2>/dev/null || exit 2
    SERVICE_DEST_LOCK_HELD=1
    printf '%s\n' "$$" > "$INSTALLER_PREFIX/.service-lock/owner" || exit 12
    ddnsto_managed_owned locked || exit $?
    ddnsto_managed_effective || { ddnsto_error 'effective systemd service is not exclusively owned'; exit 2; }
    [ "$managed_state" != active ] || SERVICE_WAS_ACTIVE=1
    [ "$managed_enabled" != enabled ] || SERVICE_WAS_ENABLED=1
    [ "$SERVICE_HAD_UNIT" != 1 ] || cp -p "$SERVICE_UNIT" "$transaction_dir/old-unit" || exit 12
    [ "$("$ZSETUP_BIN" storage "$SERVICE_CONFIG" get system_protected)" = true ] || exit 12
    installer_file_size "$SERVICE_CONFIG" || exit 2
    [ "$INSTALLER_FILE_SIZE" -le 16384 ] || exit 11
    cp -p "$SERVICE_CONFIG" "$transaction_dir/old-config" || exit 12
    SERVICE_HAD_CONFIG=1
    LAYOUT_READY=0; LAYOUT_CHANGED=0
    if command -v ddnsto_layout_enabled >/dev/null 2>&1 && ddnsto_layout_enabled; then
        ddnsto_layout_prepare || exit $?
    fi
    if [ "$ACTION" = configure ]; then
        [ -n "${TOKEN:-}" ] && command -v jq >/dev/null 2>&1 || { ddnsto_error 'configure requires a nonempty Token and jq'; exit 2; }
        installer_exec_native "$ZSETUP_BIN" capture -o "$transaction_dir/new-config" --max-bytes 16384 --min-free-bytes "$INSTALLER_RESERVE" -- jq -e -s --arg token "$TOKEN" 'if length == 1 and (.[0] | type == "object" and (.token | type == "string")) then .[0] | .token = $token else error("unsupported configuration") end' "$SERVICE_CONFIG" >/dev/null 2>&1 || { ddnsto_error 'configuration must contain one JSON object with a token string'; exit 2; }
        chmod 0600 "$transaction_dir/new-config" || exit 12
    fi
    if [ "$ACTION" = uninstall ]; then
        ddnsto_managed_uninstall_inventory || { ddnsto_error 'unknown uninstall inventory; no changes made'; exit 2; }
        DDNSTO_UNINSTALL_BACKUP=$(mktemp -d "$INSTALLER_PREFIX/.uninstalled.XXXXXX") || exit 12
        cp -p "$transaction_dir/old-unit" "$DDNSTO_UNINSTALL_BACKUP/unit" || exit 12
        cp -p "$transaction_dir/old-config" "$DDNSTO_UNINSTALL_BACKUP/config" || exit 12
        printf 'active=%s\nenabled=%s\n' "$SERVICE_WAS_ACTIVE" "$SERVICE_WAS_ENABLED" > "$DDNSTO_UNINSTALL_BACKUP/state" || exit 12
    fi
    ddnsto_managed_effective || exit 2
    SERVICE_CHANGED=1
    # All actions may cause the client to persist config while stopping. Restore
    # its original bytes on failure, even when this operation is not configure.
    SERVICE_CONFIG_TOUCHED=1
    if [ "$SERVICE_HAD_UNIT" = 1 ] && [ "$ACTION" != start ]; then
        installer_service_manager stop || exit $?
        managed_stopped=$(ddnsto_managed_property ActiveState) || exit 2
        case "$managed_stopped" in inactive|failed) ;; *) exit 13 ;; esac
    fi
    case "$ACTION" in
        stop) installer_service_manager disable || exit $? ;;
        uninstall)
            if [ "${LAYOUT_READY:-0}" = 1 ]; then ddnsto_layout_uninstall || exit $?; fi
            installer_service_manager disable || exit $?
            rm -f "$SERVICE_UNIT" || exit 12
            installer_service_manager reload || exit $?
            [ "$(ddnsto_managed_property LoadState)" = not-found ] || exit 13
            [ -z "$(ddnsto_managed_property FragmentPath)" ] || exit 13
            DDNSTO_UNINSTALL_MOVED=1
            for managed_entry in versions current previous .managed; do
                [ -e "$INSTALLER_PREFIX/$managed_entry" ] || [ -L "$INSTALLER_PREFIX/$managed_entry" ] || continue
                mv "$INSTALLER_PREFIX/$managed_entry" "$DDNSTO_UNINSTALL_BACKUP/$managed_entry" || exit 12
            done
            cp -p "$transaction_dir/old-config" "$SERVICE_CONFIG" || exit 12
            ;;
        *)
            if [ "$ACTION" = configure ]; then
                installer_exec_native "$ZSETUP_BIN" capture -o "$SERVICE_CONFIG" --max-bytes 16384 --min-free-bytes "$INSTALLER_RESERVE" -- cat "$transaction_dir/new-config" || exit $?
                chmod 0600 "$SERVICE_CONFIG" || exit 12
            fi
            if [ "${LAYOUT_READY:-0}" = 1 ]; then ddnsto_layout_activate || exit $?; fi
            if [ "$SERVICE_HAD_UNIT" = 0 ]; then
                installer_service_escape_exec "${SERVICE_EXEC%/*}/.service-run"
                printf '[Unit]\nDescription=DdnstoShell Service\nAfter=network.target\n[Service]\nType=simple\nExecStart=/bin/sh "%s"\nRestart=always\nRestartSec=5\nLimitNOFILE=1048576\n[Install]\nWantedBy=multi-user.target\n' "$service_escaped" > "$transaction_dir/new-unit" || exit 12
                installer_exec_native "$ZSETUP_BIN" capture -o "$SERVICE_UNIT" --max-bytes 16384 --min-free-bytes "$INSTALLER_RESERVE" -- cat "$transaction_dir/new-unit" || exit $?
                chmod 0644 "$SERVICE_UNIT" || exit 12
                installer_service_manager reload || exit $?
            fi
            installer_service_manager enable || exit $?
            installer_service_manager start || exit $?
            installer_service_manager is-active || exit $?
            ddnsto_service_health || exit $?
            ;;
    esac
    SERVICE_CHANGED=0; SERVICE_GOOD=1; DDNSTO_UNINSTALL_MOVED=0
    if [ "$ACTION" = uninstall ] && [ "${LAYOUT_READY:-0}" = 1 ]; then
        # After commit only: the private transaction owns disposal, so neither
        # obsolete executables nor an extra uninstall tree survive reinstall.
        mv "$DDNSTO_UNINSTALL_BACKUP" "$transaction_dir/retired-installation" || exit 12
        DDNSTO_UNINSTALL_BACKUP=none
    fi
    installer_transaction_finish || exit $?
    printf 'operation=%s cloud_status=unverified\n' "$ACTION"
    [ "$ACTION" != uninstall ] || printf 'config=retained backup=%s user_aliases=retained\n' "$DDNSTO_UNINSTALL_BACKUP"
)

ddnsto_managed_action() {
    [ "$detected_platform" = linux ] || { ddnsto_error 'protected OpenWrt local lifecycle is not yet ported'; return 2; }
    case "$ACTION" in
        status) ;;
        start|stop|restart|repair|configure|uninstall) ddnsto_managed_write; return $? ;;
        *) return 2 ;;
    esac
    installer_layout ddnsto system || return $?
    [ "$INSTALLER_SCOPE" = system ] || return 2
    if [ ! -e "$INSTALLER_PREFIX" ] && [ ! -L "$INSTALLER_PREFIX" ]; then
        printf '%s\n' 'local_service=not-installed cloud_status=unverified'
        return 0
    fi
    ddnsto_managed_owned || return $?
    ddnsto_managed_effective || return $?
    case "$managed_state" in active) managed_state=running ;; inactive) managed_state=stopped ;; failed|activating|deactivating|reloading) ;; *) return 2 ;; esac
    printf 'local_service=%s cloud_status=unverified\n' "$managed_state"
}

# Generated from templates/business.sh.in and platform-releases.json; edit those sources, then run scripts/build-entrypoints.py.
# Included at build time; only ddnsto-install.sh is a public installer.
ddnsto_error() { printf 'DDNSTO: %s\n' "$*" >&2; }

# CLI/platform helpers are composed from managed-cli.sh in both entry programs.

ddnsto_download() { installer_download "$@"; }

# Markers are written only after zsetup has verified and committed an artifact.
ddnsto_verified_download() {
    verified_relative=$1
    verified_output=$2
    verified_sha=$3
    verified_marker="$verified_output.verified"
    installer_package_immutable "$verified_marker" "$verified_sha" || return $?
    ddnsto_download "$verified_relative" "$verified_output" "$verified_sha" || return $?
    verified_size=$(wc -c < "$verified_output" | tr -d '[:space:]')
    printf '%s:%s\n' "$verified_sha" "$verified_size" > "$transaction_dir/verified"
    mv -f "$transaction_dir/verified" "$verified_marker"
}

ddnsto_checksum() {
    "$ZSETUP_BIN" metadata sha256 "$1" "$2" || {
        ddnsto_error "invalid, missing or duplicate SHA256 for $2"; return 11;
    }
}

ddnsto_package_restore() {
    if [ "${deprecated_config:-0}" = 1 ] && [ -f "$transaction_dir/deprecated-config" ]; then
        [ "$("$ZSETUP_BIN" storage "$config_path" get system_protected)" = true ] || return 1
        installer_exec_native "$ZSETUP_BIN" run -- cp -p "$transaction_dir/deprecated-config" "$config_path" || return 1
    fi
}

ddnsto_register() {
    if [ "${DDNSTO_LEGACY_MIGRATION:-0}" = 1 ]; then ddnsto_legacy_register; return $?; fi
    if [ "${LINUX_VARIANT:-standard}" = zig ]; then ddnsto_zig_register; return $?; fi
    if [ "${ACTION:-install}" = update ]; then
        SERVICE_CONFIG_TOUCHED=0
        ddnsto_managed_rewrite_unit || return $?
        ddnsto_linux_register_environment || return $?
        if [ "${LAYOUT_READY:-0}" = 1 ]; then ddnsto_layout_activate || return $?; fi
        return 0
    fi
    # Rebinding requires explicit configure, never a repeated install.
    if [ "$SERVICE_HAD_UNIT" = 1 ]; then
        ddnsto_error 'already installed; use update to preserve identity or configure to change Token'
        return 2
    fi
    business_assignment=$(ddnsto_business_assignment "${BUSINESS_ENV:-production}") || return 2
    if [ "${BUSINESS_ENV:-production}" = production ]; then
        # Preserve legacy registration without adding jq to production installs.
        # Pin the launch assignment rather than inheriting the caller's test value.
        installer_exec_native "$ZSETUP_BIN" run -- env "DDNSTO_TEST_SERVER_ASSIGNMENT_JSON=$business_assignment" "$SERVICE_EXEC" -u "$TOKEN" -daemon || return $?
        ddnsto_linux_register_environment
        return $?
    fi
    # Test registration must not start before its systemd environment is written.
    command -v jq >/dev/null 2>&1 || { ddnsto_error '测试环境首次安装需要 jq；未启动服务'; return 2; }
    installer_exec_native "$ZSETUP_BIN" run -- env "DDNSTO_TEST_SERVER_ASSIGNMENT_JSON=$business_assignment" "$SERVICE_EXEC" install -u "$TOKEN" || return $?
    mkdir -p "${SERVICE_CONFIG%/*}" || return 12
    installer_exec_native "$ZSETUP_BIN" capture -o "$SERVICE_CONFIG" --max-bytes 16384 --min-free-bytes "$INSTALLER_RESERVE" -- jq -n --arg token "$TOKEN" '{token:$token, routeridx:0, supplierCode:""}' || return $?
    chmod 0600 "$SERVICE_CONFIG" || return 12
    ddnsto_linux_register_environment
}

ddnsto_openwrt() {
    # Selection and the matching budget were fixed before acquiring the package
    # transaction. Do not reselect by memory and undo the low-space fallback.
    [ -n "${OW_REQUIRED_BYTES:-}" ] || return 11
    status "[2/4] Checking DDNSTO $SELECTED_VERSION version ($package_manager/$arch)..."
    version_num=$(ddnsto_pinned_version "$SELECTED_VERSION") || return $?
    version_folder=$SELECTED_VERSION
    [ "$SELECTED_VERSION" != zig ] || version_folder=lite
    [ "$pkg_ext" != apk ] || version_folder="$version_folder-apk"
    relative_folder="openwrt/$version_folder/$version_num"
    status "      DDNSTO $version_num ($SELECTED_VERSION; memory and storage checked)"
    status '[3/4] Downloading and verifying DDNSTO packages...'
    ow_cache_variant=$version_folder
    [ "${LUCI_LEGACY:-0}" != 1 ] || ow_cache_variant="$version_folder-legacy-luci"
    installer_package_cache "$version_num-$ow_cache_variant" "$arch" || return $?
    package_cache=$PACKAGE_CACHE
    main_package="ddnsto_$package_arch.$pkg_ext"
    ui_package="luci-app-ddnsto.$pkg_ext"
    language_package="luci-i18n-ddnsto-zh-cn.$pkg_ext"
    for package in "$main_package" "$ui_package" "$language_package"; do
        if [ "${OW_LOWSPACE:-0}" = 1 ] && [ "$package" != "$main_package" ]; then continue; fi
        [ "${LUCI_LEGACY:-0}:$package" != "1:$language_package" ] || continue
        case "$package" in ddnsto_*) product_path="$relative_folder/$package" ;; *) product_path="openwrt/$package" ;; esac
        if [ "${LUCI_LEGACY:-0}:$package" = "1:$ui_package" ]; then product_path=openwrt/backup/luci-app-ddnsto.ipk; fi
        digest=$(ddnsto_pinned_sha "$product_path") || return $?
        ddnsto_verified_download "$product_path" "$package_cache/$package" "$digest" || return $?
    done
    status '[4/4] Installing DDNSTO packages...'
    if [ "${OW_REINSTALL:-0}" = 1 ]; then
        ddnsto_reinstall_prepare || return $?
        ddnsto_reinstall_apply
    else
        ddnsto_openwrt_apply
    fi
}

# Package hooks run while the retained-config wrapper has disabled the service.
# Do not remove existing packages first: opkg upgrade preserves dependency state.
ddnsto_openwrt_apply_packages() {
    if [ "$package_manager" = opkg ]; then
        for package in "$main_package" "$ui_package" "$language_package"; do
        if [ "${OW_LOWSPACE:-0}" = 1 ] && [ "$package" != "$main_package" ]; then continue; fi
            [ "${LUCI_LEGACY:-0}:$package" != "1:$language_package" ] || continue
            if [ "$package" != "$main_package" ] && ! ddnsto_luci_dependencies_ready; then
                status 'DDNSTO：LuCI 系统依赖待人工处理，先完成客户端安装和启动。'; continue
            fi
            installer_package_command install install --force-reinstall "$package_cache/$package" || return $?
        done
    else
        for package in "$main_package" "$ui_package" "$language_package"; do
        if [ "${OW_LOWSPACE:-0}" = 1 ] && [ "$package" != "$main_package" ]; then continue; fi
            if [ "$package" != "$main_package" ] && ! ddnsto_luci_dependencies_ready; then
                status 'DDNSTO：LuCI 系统依赖待人工处理，先完成客户端安装和启动。'; continue
            fi
            installer_package_command add add --allow-untrusted "$package_cache/$package" || return $?
        done
    fi

    installer_exec_native "$ZSETUP_BIN" run -- "${DDNSTO_OPENWRT_BIN_PATH:-/usr/sbin/ddnstod}" -v || return $?
}

ddnsto_linux_metadata() {
    if [ "${BUSINESS_ENV:-production}" = test ] && [ "${ACTION:-install}" != update ]; then
        command -v jq >/dev/null 2>&1 || { ddnsto_error '测试环境首次安装需要 jq，请先通过系统包管理器安装；未修改服务'; return 2; }
    fi
    case "$arch" in x86_64|aarch64) ;; *) ddnsto_error "unsupported Linux architecture: $arch"; return 2 ;; esac
    [ "$VERIFY_STATUS" = 0 ] || { ddnsto_error '--verify-status is for OpenWrt'; return 2; }
    if [ -z "$TOKEN" ] && [ "${ACTION:-install}" != update ]; then
        if [ -t 0 ]; then
            printf 'DDNSTO token: ' >&2
            IFS= read -r TOKEN
        else
            ddnsto_error 'Linux needs --token TOKEN for noninteractive installation'; return 2
        fi
    fi
    [ -n "$TOKEN" ] || [ "${ACTION:-install}" = update ] || { ddnsto_error 'empty token'; return 2; }
    if [ "${LINUX_VARIANT:-standard}" = zig ]; then
        ddnsto_process_product_metadata zig || return $?
        version_num=$PROCESS_VERSION; digest=$PROCESS_DIGEST
        archive_name=${PROCESS_PRODUCT_PATH##*/}
        return 0
    fi
    version_num=${DDNSTO_VERSION:-4.2.9}
    case "$version_num" in ''|*[!0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz._+-]*) ddnsto_error 'invalid DDNSTO_VERSION'; return 2 ;; esac
    status "[2/4] Checking DDNSTO standard $version_num ($arch)..."
    archive_name="ddnsto-standard-$version_num.tar.gz"
    if [ "$version_num" = 4.2.9 ]; then
        digest=$(ddnsto_pinned_sha "linux-binary/$archive_name") || return $?
        return 0
    fi
    # Explicit historical DDNSTO_VERSION keeps the upstream metadata contract.
    ddnsto_download linux-binary/SHA256SUMS "$transaction_dir/sums" '' 1 || return $?
    digest=$(ddnsto_checksum "$transaction_dir/sums" "$archive_name") || return $?
}

ddnsto_linux() {
    ddnsto_linux_metadata || return $?
    installer_service_cached "$version_num" "$digest" || return $?
    if [ "${LINUX_VARIANT:-standard}" = zig ]; then ddnsto_zig_install; return $?; fi
    if [ "$SERVICE_CACHED" = 0 ]; then
        archive_path="$transaction_dir/product.tar.gz"
        status '[3/4] Downloading DDNSTO with bounded staging...'
        ddnsto_download "linux-binary/$archive_name" "$archive_path" "$digest" || return $?
        mkdir -p "$transaction_dir/products"
        installer_extract_member "$transaction_dir/products/ddnsto" tar -xOzf "$archive_path" "ddnsto-standard-$version_num/ddnsto.$arch" || return $?
        chmod 0755 "$transaction_dir/products/ddnsto"
        ddnsto_linux_environment_capability "$transaction_dir/products/ddnsto" || return $?
        installer_exec_native "$ZSETUP_BIN" run -- "$transaction_dir/products/ddnsto" -v || return $?
        installer_service_stage || return $?
        installer_service_copy ddnsto || return $?
        installer_service_commit_version || return $?
    else
        ddnsto_linux_environment_capability "$SERVICE_EXEC" || return $?
        installer_exec_native "$ZSETUP_BIN" run -- "$SERVICE_EXEC" -v || return $?
    fi
    status '[4/4] Installing and checking the DDNSTO system service...'
    if [ "${DDNSTO_LEGACY_MIGRATION:-0}" = 1 ]; then ddnsto_legacy_before_activate || return $?; fi
    installer_service_activate || return $?
    status 'DDNSTO installation completed'
}

ddnsto_install() {
    DDNSTO_LEGACY_MIGRATION=0
    LAYOUT_READY=0; LAYOUT_CHANGED=0
    ddnsto_parse_args "$@" || return $?
    if [ "$PLAN_ONLY" = 1 ]; then ddnsto_plan; return $?; fi
    : "${ZSETUP_BIN:?zsetup is required}"
    os=${ZSETUP_OS:-$("$ZSETUP_BIN" context get os)}
    package_manager=${ZSETUP_PACKAGE_MANAGER:-$("$ZSETUP_BIN" context get package_manager)}
    arch=${ZSETUP_ARCH:-$("$ZSETUP_BIN" context get arch)}
    ddnsto_detect_platform || return $?
    ddnsto_validate_platform_options || return $?
    ddnsto_business_environment_preflight || return $?
    [ "$REQUESTED_METHOD" != docker ] || { ddnsto_error 'Docker requires the public entry'; return 2; }
    case "$detected_platform" in linux|openwrt) business_platform=$detected_platform ;; *) ddnsto_error 'native installation unavailable for this device'; return 2 ;; esac
    if [ "$business_platform" = linux ] && command -v ddnsto_process_needed >/dev/null 2>&1 && ddnsto_process_needed; then
        ddnsto_process_entry "$@"
        return $?
    fi
    case "$ACTION" in
        status|start|stop|restart|repair|configure|uninstall) ddnsto_managed_action; return $? ;;
    esac
    : "${ZSETUP_SOURCE_BASES:?source group is required}"
    INSTALLER_REMOTE_APP=ddnsto
    if [ "$ACTION" = ensure ]; then
        ddnsto_ensure_preflight || return $?
        DDNSTO_ENSURE_ACTIVE=1
        ENSURE_TOKEN=$TOKEN
        ip_uid=$("$ZSETUP_BIN" storage / get effective_uid) || return 12
        if [ "$ip_uid" != 0 ]; then
            if [ "$business_platform" = linux ]; then
                ddnsto_ensure_authorize || return $?
                installer_privilege_install ddnsto "$@" || return $?
                # The protected root program returns zero only after its own
                # local stability check; it never writes our user-owned log.
                ddnsto_flow_note installed
                ddnsto_flow_note started
                return 0
            fi
            ddnsto_flow_error E_PERMISSION '管理路由器服务需要 root 权限' '请以 root 登录设备后粘贴同一条命令'; return 2
        fi
        if [ "$business_platform" = linux ]; then ddnsto_ensure_linux
        else ddnsto_ensure_openwrt; fi
        return $?
    fi
    if [ "$business_platform" = linux ]; then
        [ -z "${DDNSTO_BIN_PATH:-}" ] || { ddnsto_error 'DDNSTO_BIN_PATH is retired; use --installer-prefix for the protected installation root'; return 2; }
        [ ! -e "${DDNSTO_DOCKER_STATE_DIR:-/etc/ddnsto-docker}" ] && [ ! -L "${DDNSTO_DOCKER_STATE_DIR:-/etc/ddnsto-docker}" ] || { ddnsto_error 'Docker state conflicts with native installation'; return 2; }
        if [ "$ACTION" = update ]; then ddnsto_managed_owned || return $?; fi
        ip_uid=$("$ZSETUP_BIN" storage / get effective_uid) || return 12
        if [ "$ip_uid" != 0 ]; then installer_privilege_install ddnsto "$@"; return $?; fi
        installer_layout ddnsto system || return $?
        ddnsto_linux_product_select root || return $?
        installer_service_prepare ddnsto || return $?
        if ddnsto_layout_enabled; then ddnsto_layout_prepare || return $?; fi
        if [ "$ACTION" = install ] && { [ -n "$SERVICE_OLD" ] || [ "$SERVICE_HAD_UNIT" = 1 ]; }; then
            ddnsto_error 'already installed; use update to preserve identity or configure to change Token'
            return 2
        fi
        if [ "$ACTION" = update ]; then
            [ -n "$SERVICE_OLD" ] && [ "$SERVICE_HAD_UNIT" = 1 ] && [ "$SERVICE_HAD_CONFIG" = 1 ] || { ddnsto_error 'update requires a complete managed installation'; return 2; }
        fi
        ddnsto_linux || return $?
        installer_transaction_finish
        return $?
    fi
    case "$ACTION" in install|update) ;; *) return 2 ;; esac
    ddnsto_openwrt_preflight || return $?
    ddnsto_openwrt_prepare || return $?
    # Recheck installed/config state under the machine lease before downloads.
    ddnsto_openwrt_preflight || return $?
    INSTALLER_PACKAGE_CLEANUP=ddnsto_package_restore
    ddnsto_openwrt || return $?
    PACKAGE_PHASE=complete
    installer_transaction_finish
}

# Generated from templates/product-pins.sh.in and platform-releases.json; edit those sources, then run scripts/build-entrypoints.py.
# Maintained product metadata; embedded in install.sh, never fetched at runtime.
# HTTPS bytes verified 2026-11-03; see docs/ddnsto-artifacts-2026-11-03.json.
# lite is the lightweight channel; 4.2.8 temporarily contains Micro binaries.
# Size metadata is audited per artifact, never inferred from the channel name.

ddnsto_process_product_metadata() {
    PROCESS_VARIANT=$1
    case "$1:$arch" in
        standard:x86_64|standard:aarch64)
            PROCESS_VERSION=$(ddnsto_pinned_version standard linux) || return 11
            PROCESS_PRODUCT_PATH="linux-binary/ddnsto-standard-$PROCESS_VERSION.tar.gz"
            PROCESS_DIGEST=$(ddnsto_pinned_sha "$PROCESS_PRODUCT_PATH") || return 11
            PROCESS_DOWNLOAD_BYTES=16589123
            case "$arch" in
                x86_64) PROCESS_EXPANDED_BYTES=4373324 ;;
                aarch64) PROCESS_EXPANDED_BYTES=11141304 ;;
            esac ;;
        zig:x86_64|zig:aarch64)
            PROCESS_VERSION=4.2.1
            case "$arch" in
                x86_64)
                    PROCESS_PRODUCT_PATH=ddnsto-zig/ddnsto.x86_64
                    PROCESS_DIGEST=76e21cb89b623ae57ac928380d2fce3c51b502c04a4b58f36bb59ab5cdd3ca5d
                    PROCESS_DOWNLOAD_BYTES=752664 ;;
                aarch64)
                    PROCESS_PRODUCT_PATH=ddnsto-zig/ddnsto.arm64
                    PROCESS_DIGEST=032e14eae082515f355b2199518b68f506fe7579eb22e58238f48a0bc6fab520
                    PROCESS_DOWNLOAD_BYTES=1483696 ;;
            esac
            PROCESS_EXPANDED_BYTES=0 ;;
        *) return 11 ;;
    esac
}

ddnsto_pinned_package_sizes() {
    case "$1" in
        openwrt/lite/4.2.9/ddnsto_aarch64.ipk) printf '%s %s\n' 908047 1720320 ;;
        openwrt/lite-apk/4.2.9/ddnsto_aarch64.apk) printf '%s %s\n' 905932 1720320 ;;
        openwrt/lite/4.2.9/ddnsto_arm.ipk) printf '%s %s\n' 837127 901120 ;;
        openwrt/lite-apk/4.2.9/ddnsto_arm.apk) printf '%s %s\n' 837296 901120 ;;
        openwrt/lite/4.2.9/ddnsto_mipsel.ipk) printf '%s %s\n' 934663 1007616 ;;
        openwrt/lite-apk/4.2.9/ddnsto_mipsel.apk) printf '%s %s\n' 935546 1007616 ;;
        openwrt/lite/4.2.9/ddnsto_x86_64.ipk) printf '%s %s\n' 832013 892928 ;;
        openwrt/lite-apk/4.2.9/ddnsto_x86_64.apk) printf '%s %s\n' 832284 892928 ;;
        openwrt/backup/luci-app-ddnsto.ipk) printf '%s %s\n' 68577 327680 ;;
        openwrt/standard/4.2.8/ddnsto_aarch64.ipk) printf '%s %s\n' 4453031 11124736 ;;
        openwrt/standard/4.2.8/ddnsto_arm.ipk) printf '%s %s\n' 3912257 4038656 ;;
        openwrt/standard/4.2.8/ddnsto_mipsel.ipk) printf '%s %s\n' 3914674 4050944 ;;
        openwrt/standard/4.2.8/ddnsto_x86_64.ipk) printf '%s %s\n' 4475362 4595712 ;;
        openwrt/standard-apk/4.2.8/ddnsto_aarch64.apk) printf '%s %s\n' 4434096 11149312 ;;
        openwrt/standard-apk/4.2.8/ddnsto_arm.apk) printf '%s %s\n' 3915642 4063232 ;;
        openwrt/standard-apk/4.2.8/ddnsto_mipsel.apk) printf '%s %s\n' 3917513 4075520 ;;
        openwrt/standard-apk/4.2.8/ddnsto_x86_64.apk) printf '%s %s\n' 4477392 4620288 ;;
        openwrt/lite/4.2.8/ddnsto_aarch64.ipk) printf '%s %s\n' 4665736 10338304 ;;
        openwrt/lite/4.2.8/ddnsto_arm.ipk) printf '%s %s\n' 3419706 3543040 ;;
        openwrt/lite/4.2.8/ddnsto_mipsel.ipk) printf '%s %s\n' 4242847 4440064 ;;
        openwrt/lite/4.2.8/ddnsto_x86_64.ipk) printf '%s %s\n' 4264876 4370432 ;;
        openwrt/lite-apk/4.2.8/ddnsto_aarch64.apk) printf '%s %s\n' 4661994 10362880 ;;
        openwrt/lite-apk/4.2.8/ddnsto_arm.apk) printf '%s %s\n' 3422086 3567616 ;;
        openwrt/lite-apk/4.2.8/ddnsto_mipsel.apk) printf '%s %s\n' 4246808 4464640 ;;
        openwrt/lite-apk/4.2.8/ddnsto_x86_64.apk) printf '%s %s\n' 4266424 4395008 ;;
        openwrt/luci-app-ddnsto.ipk) printf '%s %s\n' 75675 327680 ;;
        openwrt/luci-i18n-ddnsto-zh-cn.ipk) printf '%s %s\n' 1484 40960 ;;
        openwrt/luci-app-ddnsto.apk) printf '%s %s\n' 75277 327680 ;;
        openwrt/luci-i18n-ddnsto-zh-cn.apk) printf '%s %s\n' 1294 40960 ;;
        *) return 11 ;;
    esac
}
ddnsto_recommended_version() {
    case "$1" in
        linux) printf '%s\n' 4.2.9 ;;
        openwrt) printf '%s\n' 4.2.8 ;;
        synology) printf '%s\n' 4.2.9 ;;
        asus)
            [ -n "${ASUS_CHANNEL:-}" ] || ddnsto_asus_facts || return $?
            ddnsto_asus_version "$ASUS_CHANNEL" ;;
        *) return 11 ;;
    esac
}

ddnsto_pinned_version() {
    case "${2:-openwrt}:$1" in
        linux:standard) printf '%s\n' 4.2.9 ;;
        openwrt:zig) printf '%s\n' 4.2.9 ;;
        openwrt:standard|openwrt:lite) printf '%s\n' 4.2.8 ;;
        *) printf '%s\n' 'DDNSTO: unknown pinned variant' >&2; return 11 ;;
    esac
}

ddnsto_pinned_sha() {
    case "$1" in
        openwrt/lite/4.2.9/ddnsto_aarch64.ipk) printf '%s\n' 417ce6cf2a87f6a13c3ac7dfd432f1b05bf0160c85fd60d880da89d4cecf53b4 ;;
        openwrt/lite-apk/4.2.9/ddnsto_aarch64.apk) printf '%s\n' 1c325ab3d1b77f7916df711db63b16bbf1850a4562cdaa60bcaad771a85213e2 ;;
        openwrt/lite/4.2.9/ddnsto_arm.ipk) printf '%s\n' 9a5c58c62a94abc9c3434a3da1b12d3a3aa5d99cdece3c599ae9797a9b644101 ;;
        openwrt/lite-apk/4.2.9/ddnsto_arm.apk) printf '%s\n' 9f879c75e6adfa37c662be39066ec21f141aedc95167a1d964f744a89a78d5c8 ;;
        openwrt/lite/4.2.9/ddnsto_mipsel.ipk) printf '%s\n' e2a48dadba932acb1ac5517dc24bc80bf88826ed14ba49e4b4570e509631bfcc ;;
        openwrt/lite-apk/4.2.9/ddnsto_mipsel.apk) printf '%s\n' 2e8f12de10e17edc1f6e6f8170acbf0b2ff353e85eafa04a2b1bd5891c3b9f89 ;;
        openwrt/lite/4.2.9/ddnsto_x86_64.ipk) printf '%s\n' b5743f9071200befea2b96f19a6ca68f2ad61866fdf65a3f7159cf18c1d2e6aa ;;
        openwrt/lite-apk/4.2.9/ddnsto_x86_64.apk) printf '%s\n' 3d566fa41bed8e96373b0c9dcddaaf2ae5e497713c4214a1d362820b837d21f8 ;;
        openwrt/backup/luci-app-ddnsto.ipk) printf '%s\n' 2fb3a2a437ca5df57afada872158d38e82efac55e75c10d8c83872b430469375 ;;
        linux-binary/ddnsto-standard-4.2.9.tar.gz) printf '%s\n' fccde60849f3eb78d51dce2716ae3d886088a057bee5abef9176fd59fc159a95 ;;
        openwrt/lite-apk/4.2.8/ddnsto_aarch64.apk) printf '%s\n' aaf16937cad6373849ad1d1f15d64b9a085a55d4f44778c2458997fb2af0b65d ;;
        openwrt/lite-apk/4.2.8/ddnsto_arm.apk) printf '%s\n' 2834dfe9fe683d6dfffed8b73a71a7d84867789fbd8537fe3e21f8ea7e4e8c6b ;;
        openwrt/lite-apk/4.2.8/ddnsto_mipsel.apk) printf '%s\n' 91cfe44983494d3efea407fe5bd4ee5c76e227e821cd5729684ef92f46d3043e ;;
        openwrt/lite-apk/4.2.8/ddnsto_x86_64.apk) printf '%s\n' b725dab7fd7387527c03015f37cfa1e5424e13d550cc0d2fba3a7067627cef96 ;;
        openwrt/lite/4.2.8/ddnsto_aarch64.ipk) printf '%s\n' f400d53e82b4ad83da42e05b8561e3a92afbaca21f228fb994d2a5ed659474a7 ;;
        openwrt/lite/4.2.8/ddnsto_arm.ipk) printf '%s\n' c9ab02d44f753eb1129570687ec1fd31246f654444fc77dc219a7dd91fb7417e ;;
        openwrt/lite/4.2.8/ddnsto_mipsel.ipk) printf '%s\n' 3e331d2f59f891f33b2f3c00a8cecd429a266c5a52810966f78051aef267c1fb ;;
        openwrt/lite/4.2.8/ddnsto_x86_64.ipk) printf '%s\n' ed4bd946f54840a61312e4121cc6887e874baea00506711c2ce3e69f4f8411ac ;;
        openwrt/luci-app-ddnsto.apk) printf '%s\n' 102c719da95edb67eaa7a49755c38fb9b27aad787c5b97082955643c5d6104db ;;
        openwrt/luci-app-ddnsto.ipk) printf '%s\n' 9cb763583fbd51f08fd170b503ce19f1154d2e3ba9771661532be193536c8a14 ;;
        openwrt/luci-i18n-ddnsto-zh-cn.apk) printf '%s\n' 39ef34c34e20e21a7ae1b92f87f706e6cc2c4c7ac0bd6bfa9435820be5319903 ;;
        openwrt/luci-i18n-ddnsto-zh-cn.ipk) printf '%s\n' 1d2ae00afce28d0299bd927302e6db01fc6bc722840be07b0097d1704c449572 ;;
        openwrt/standard-apk/4.2.8/ddnsto_aarch64.apk) printf '%s\n' 67e3e784a38a05aa8d3c8693caa8fd20d8316ca950268b956f688df6a1f11d8f ;;
        openwrt/standard-apk/4.2.8/ddnsto_arm.apk) printf '%s\n' 4d5c656af9560ba2a039f7305968ad086788204dcc678e8bc6bbbe345a481bf9 ;;
        openwrt/standard-apk/4.2.8/ddnsto_mipsel.apk) printf '%s\n' 8ef767b45b7546e2b4e979ac0fc426d663e34988c816e465a6c0b8b54a62d9b8 ;;
        openwrt/standard-apk/4.2.8/ddnsto_x86_64.apk) printf '%s\n' 6740fea1fbc6f58de41d5024af0d4c6d523599947c50b70889c15646f0a482c0 ;;
        openwrt/standard/4.2.8/ddnsto_aarch64.ipk) printf '%s\n' 5f291b4c28daefe4298f33d8dae9860945091bdb4af357d58b1c4553e41828cf ;;
        openwrt/standard/4.2.8/ddnsto_arm.ipk) printf '%s\n' acc8df1f81049cde0695357347aeeeecec1f99046e5e91fed1cfdde5cbedc3c6 ;;
        openwrt/standard/4.2.8/ddnsto_mipsel.ipk) printf '%s\n' 0afd87b8a17db1616b73e64625badd7eae714cf1bcdb963cc46038b8288a0553 ;;
        openwrt/standard/4.2.8/ddnsto_x86_64.ipk) printf '%s\n' d2965019064df274cea7a04433aabeb767a4b49502f724d61aa26adf641eda63 ;;
        *) printf '%s\n' "DDNSTO: no pinned artifact for $1; use a reviewed newer installer" >&2; return 11 ;;
    esac
}

# Exact reviewed product identities also cover packed binaries without readable
# assignment markers. This is capability evidence, not a version-string bypass.
ddnsto_linux_assignment_sha() {
    case "${arch:-}" in
        x86_64) printf '%s\n' f37bbf799eb5bb07278468ee95cb0afa7a45cf579d7c8dbbd236a804e36c3cf2 ;;
        aarch64) printf '%s\n' 5ef11827a5837c3141dee288cfcc32c2456210558ba76f5c8b5a849e91fe4df0 ;;
        *) return 11 ;;
    esac
}

# Exact reviewed Zig binaries, independent of package-manager version labels.
ddnsto_openwrt_zig_sha() {
    case "$1" in
        aarch64) printf '%s\n' d51d2a8be4281914e9f9dee14f9aa8e43c1bee499b239c996ffd9ac399af4f17 ;;
        arm|armv7) printf '%s\n' 825379acaa9dd80c297137f603a97098a0891324a4d816d6d7d7d73e3cdd711d ;;
        mipsel) printf '%s\n' e05b51e0e64a6ec4b93bcf50bf46ff8bf3f6231ba24dd5e67cb745bd19ecee22 ;;
        x86_64) printf '%s\n' fb27ff4068ef11f23011cfff8d0d4e24e7723cf717dcee03a9934f81d844751d ;;
        *) return 11 ;;
    esac
}

# Previously shipped 4.2.2 binaries: recognition only, never installation targets.
ddnsto_openwrt_legacy_zig_sha() {
    case "$1" in
        aarch64) printf '%s\n' f03976ccff955042beadbfe4e839474854bad714e9eb6dc5d54268d29855f055 ;;
        arm|armv7) printf '%s\n' 7adffae9dae7d6b88329fdd64943fadd2f8835f0ac5027249a8c9e7e51462343 ;;
        mipsel) printf '%s\n' 91910159171ce6dd52f65aa60911ee8ea85f22490040607b511ade11b502a2a4 ;;
        x86_64) printf '%s\n' cc85bdf8c8338d9340c3e1ff7ae47bd8425170fe6a9172c40baa9746c87f2c6e ;;
        *) return 11 ;;
    esac
}

# Recovery input only: ARM64 APK Zig 4.2.2 previously shipped by this installer.
ddnsto_openwrt_recovery_sha() { printf '%s\n' fa8715e298357b1f194fd303b7bc53fe97fc2d62847099c8942fb1d833c44bba; }

# Reviewed product sizes for the systemd service transaction.
# Keep product selection in a subshell: service policy must not change the
# process-mode selector's state. Historical explicit versions use old ceilings.
ddnsto_linux_storage_policy() {
    dl_sizes=$(ddnsto_process_product_metadata "${LINUX_VARIANT:-standard}" &&
        printf '%s %s\n' "$PROCESS_DOWNLOAD_BYTES" "$PROCESS_EXPANDED_BYTES") || return 11
    set -- $dl_sizes
    [ "$#" = 2 ] || return 11
    INSTALLER_MAX_DOWNLOAD=$1
    INSTALLER_RESERVE=8388608
    if [ "${LINUX_VARIANT:-standard}" = zig ]; then
        INSTALLER_RESERVE=1048576
        set -- "$1" "$1"
    fi
    # Block rounding and 256 KiB for wrapper/config/receipts. Count extraction
    # and candidate separately; old committed binaries are retained, not copied.
    INSTALLER_MAX_EXPANDED=$(( (($2 + 4095) / 4096) * 4096 + 262144 ))
    INSTALLER_MAX_FILES=16
    installer_space_budget "$INSTALLER_MAX_DOWNLOAD" "$INSTALLER_MAX_EXPANDED" "$INSTALLER_MAX_EXPANDED" 0
    [ "${LINUX_VARIANT:-standard}" != zig ] || INSTALLER_REQUIRED_BYTES=$((INSTALLER_REQUIRED_BYTES - 8388608 + INSTALLER_RESERVE))
}

# Product selection precedes both user preparation and root service staging.
# No cross-implementation identity migration is implied by available space.
ddnsto_linux_current_variant() (
    [ -L "$INSTALLER_PREFIX/current" ] || { printf 'standard\n'; return; }
    target=$(readlink "$INSTALLER_PREFIX/current") || return 2
    case "$target" in versions/*) ;; *) return 2 ;; esac
    installer_service_version "${target#versions/}" || return 2
    executable="$INSTALLER_PREFIX/$target/bin/ddnsto"
    wrapper="${executable%/*}/.service-run"
    [ -f "$wrapper" ] && [ ! -L "$wrapper" ] || return 2
    installer_file_size "$wrapper" || return 2
    [ "$INSTALLER_FILE_SIZE" -le 4096 ] || return 2
    # Compare against the derived YAML path, not the management JSON.
    config=${SERVICE_CONFIG:-/etc/ddnsto/ddnsto-config.json}
    expected=$(ddnsto_zig_service_wrapper "$executable" "${config%/*}/.ddnsto-zig.yaml") || return 2
    if [ "$(cat "$wrapper")" = "$expected" ]; then printf 'zig\n'; else printf 'standard\n'; fi
)

ddnsto_linux_product_budget() {
    installer_policy ddnsto || return $?
    if [ "$DL_MODE" = bridge ]; then
        installer_space_budget "$INSTALLER_MAX_DOWNLOAD" "$INSTALLER_MAX_EXPANDED" "$INSTALLER_MAX_EXPANDED" "$INSTALLER_MAX_DOWNLOAD"
        [ "$LINUX_VARIANT" != zig ] || INSTALLER_REQUIRED_BYTES=$((INSTALLER_REQUIRED_BYTES - 8388608 + INSTALLER_RESERVE))
    fi
}

ddnsto_privilege_policy() { ddnsto_linux_product_select bridge; }

ddnsto_privilege_download() {
    dl_relative="linux-binary/$archive_name"
    [ "$LINUX_VARIANT" != zig ] || dl_relative=$PROCESS_PRODUCT_PATH
    installer_download "$dl_relative" "$transaction_dir/${dl_relative##*/}" "$digest"
}

# User preparation cannot read the private unit/config. Authenticate the
# readable protected receipt only; root revalidates the entire installation.
ddnsto_linux_prepared_current() {
    SERVICE_CONFIG=/etc/ddnsto/ddnsto-config.json
    [ "$("$ZSETUP_BIN" storage "$INSTALLER_PREFIX/.managed" get system_protected)" = true ] || return 12
    installer_file_size "$INSTALLER_PREFIX/.managed" || return 2
    [ "$INSTALLER_FILE_SIZE" = 7 ] && [ "$(cat "$INSTALLER_PREFIX/.managed")" = ddnsto ] || return 2
    [ -L "$INSTALLER_PREFIX/current" ] || return 2
    SERVICE_OLD=$(readlink "$INSTALLER_PREFIX/current") || return 2
    ddnsto_managed_receipt "$SERVICE_OLD" || return $?
}

ddnsto_linux_product_select() {
    DL_MODE=$1; LINUX_VARIANT=standard; DL_OLD=
    if [ -e "$INSTALLER_PREFIX/.managed" ] || [ -L "$INSTALLER_PREFIX/.managed" ]; then
        if [ "$DL_MODE" = bridge ]; then ddnsto_linux_prepared_current || return $?
        else ddnsto_managed_owned || return $?; fi
        DL_OLD=$SERVICE_OLD
        LINUX_VARIANT=$(ddnsto_linux_current_variant) || return $?
    fi
    if [ -n "${DDNSTO_VERSION:-}" ] && [ "$DDNSTO_VERSION" != "$(ddnsto_pinned_version standard linux)" ]; then
        [ "$LINUX_VARIANT" = standard ] && [ "${FORCE_VERSION:-}" != lite ] || {
            ddnsto_error 'E_VERSION: explicit historical versions cannot select Zig'; return 2;
        }
        ddnsto_linux_product_budget
        return $?
    fi
    if [ "$LINUX_VARIANT" = zig ] && [ "${FORCE_VERSION:-}" = standard ]; then
        ddnsto_error 'E_PRODUCT: Zig to standard identity migration has not been verified; current installation retained'; return 2
    fi
    ddnsto_linux_product_budget || return $?
    dl_work=${installer_work_dir:-${ZSETUP_WORK_DIR:-$INSTALLER_PREFIX/.staging}}
    [ "$DL_MODE" != bridge ] || dl_work=${installer_work_dir:-${ZSETUP_WORK_DIR:-$HOME/.local/state/linkease/ddnsto/.staging}}
    dl_available=
    for dl_path in "$INSTALLER_PREFIX" "$dl_work"; do
        dl_free=$("$ZSETUP_BIN" storage "$dl_path" get available_bytes) || return 12
        case "$dl_free" in ''|*[!0-9]*) ddnsto_error 'E_STORAGE: cannot determine available bytes'; return 12 ;; esac
        if [ -z "$dl_available" ] || [ "$dl_free" -lt "$dl_available" ]; then dl_available=$dl_free; fi
    done
    if [ "${FORCE_VERSION:-}" = lite ] || [ "$dl_available" -lt "$INSTALLER_REQUIRED_BYTES" ]; then
        if [ "$LINUX_VARIANT" != zig ]; then
            [ -z "$DL_OLD" ] && [ "${FORCE_VERSION:-}" != standard ] || {
                ddnsto_error 'E_SPACE: standard does not fit; existing clients are not automatically migrated or downgraded'; return 12;
            }
            LINUX_VARIANT=zig
            ddnsto_linux_product_budget || return $?
        fi
    fi
    if [ "$LINUX_VARIANT" = zig ]; then
        [ "${BUSINESS_ENV:-production}" = production ] && [ "${SWITCH_ENVIRONMENT:-0}" = 0 ] || {
            ddnsto_error 'E_SPACE: Zig test-environment switching is not verified; client unchanged'; return 12;
        }
        command -v jq >/dev/null 2>&1 || {
            ddnsto_error 'E_DEPENDENCY: low-space Zig system service requires existing jq; no packages were installed'; return 2;
        }
    fi
    [ "$dl_available" -ge "$INSTALLER_REQUIRED_BYTES" ] || {
        ddnsto_error "E_SPACE: $LINUX_VARIANT requires $INSTALLER_REQUIRED_BYTES bytes; available $dl_available"; return 12;
    }
    printf 'DDNSTO: selected %s; service budget %s bytes.\n' "$LINUX_VARIANT" "$INSTALLER_REQUIRED_BYTES" >&2
}

# Systemd Zig protocol renderers. These only emit data; callers validate
# ownership and commit via bounded capture. Automatic product selection remains
# disabled until fresh installation and privilege preparation are integrated.
ddnsto_zig_config_render() (
    config=$1; state=$2
    case "$state" in
        /*) ;;
        *) return 2 ;;
    esac
    case "$state" in /|*/../*|*/..|*/./*|*/.|*'
'*|*"$(printf '\r')"*) return 2 ;; esac
    [ -f "$config" ] && [ ! -L "$config" ] || return 2
    size=$(wc -c < "$config") || return 2
    [ "$size" -le 16384 ] || return 2
    command -v jq >/dev/null 2>&1 || return 2
    # JSON quoted scalars are YAML scalars too. Do not interpolate input into
    # jq source or shell code. Reject unknown settings instead of losing them.
    jq -ers --arg state "$state" '
      def reject: error("unsupported service configuration");
      if length != 1 then reject else .[0] end |
      if type != "object" then reject else . end |
      if (keys - ["token", "routeridx", "supplierCode"] | length) != 0 then reject else . end |
      if (.token | type != "string" or length == 0) then reject else . end |
      (if has("routeridx") then .routeridx else 0 end) as $raw |
      (if ($raw | type) == "string" then
         if ($raw | test("^[0-9]+$")) then ($raw | tonumber) else reject end
       else $raw end) as $idx |
      if ($idx | type) != "number" then reject
      elif $idx < 0 or $idx > 2147483647 or ($idx | floor) != $idx then reject else . end |
      (if has("supplierCode") then .supplierCode else "" end) as $supplier |
      if ($supplier | type) != "string" then reject else . end |
      "userToken: " + (.token | tojson),
      "routerIdx: " + ($idx | tostring),
      "supplierCode: " + ($supplier | tojson),
      "bootConfigPath: " + ($state + "/.ddnsto_boot.cfg" | tojson),
      "logPath: " + ($state + "/logs" | tojson),
      "httpAddr: \"127.0.0.1:0\"",
      "webdav:", "  enabled: false"
    ' "$config" 2>/dev/null
)

ddnsto_zig_service_wrapper() (
    # Use the common POSIX quote encoder; no token is embedded in the wrapper
    # or process argv. Configuration must be a separately protected file.
    for path in "$1" "$2"; do
        case "$path" in /*) ;; *) return 2 ;; esac
        case "$path" in *'
'*|*"$(printf '\r')"*) return 2 ;; esac
    done
    printf '#!/bin/sh\nexec '
    for path in "$1" --config "$2" run; do
        installer_service_replace "$path" "'" "'\\''"
        printf "'%s' " "$service_replaced"
    done
    printf '\n'
)

# JSON remains authoritative. Regenerate derived YAML before coordinator starts,
# including rollback restarts, while the existing service lease is held.
ddnsto_service_before_start() (
    if command -v ddnsto_layout_enabled >/dev/null 2>&1 && ddnsto_layout_enabled; then
        ddnsto_layout_refresh
        return $?
    fi
    [ -L "$INSTALLER_PREFIX/current" ] || return 0
    current=$(readlink "$INSTALLER_PREFIX/current") || return 2
    case "$current" in versions/*) ;; *) return 2 ;; esac
    installer_service_version "${current#versions/}" || return 2
    executable="$INSTALLER_PREFIX/$current/bin/ddnsto"
    wrapper="${executable%/*}/.service-run"
    [ -f "$wrapper" ] && [ ! -L "$wrapper" ] || return 2
    wrapper_size=$(wc -c < "$wrapper") || return 2
    [ "$wrapper_size" -le 4096 ] || return 2
    state=${SERVICE_CONFIG%/*}
    runtime="$state/.ddnsto-zig.yaml"
    expected=$(ddnsto_zig_service_wrapper "$executable" "$runtime") || return 2
    # Only the exact generated wrapper opts in, never caller environment flags.
    [ "$(cat "$wrapper")" = "$expected" ] || return 0
    for protected in "$state" "$SERVICE_CONFIG" "$wrapper" "$runtime"; do
        [ ! -L "$protected" ] || return 12
        [ "$("$ZSETUP_BIN" storage "$protected" get system_protected)" = true ] || return 12
    done
    [ ! -e "$runtime" ] || [ -f "$runtime" ] || return 12
    umask 077
    candidate=$(mktemp "$state/.zig-config.XXXXXX") || return 12
    trap 'rm -f "$candidate"' EXIT
    if ! ddnsto_zig_config_render "$SERVICE_CONFIG" "$state" > "$candidate"; then
        printf '%s\n' 'DDNSTO: Zig service configuration is invalid; service was not started.' >&2
        return 2
    fi
    # Native capture commits atomically, preserving old output on failure.
    installer_exec_native "$ZSETUP_BIN" capture -o "$runtime" --max-bytes 32768 \
        --min-free-bytes "$INSTALLER_RESERVE" -- cat "$candidate" || return $?
    chmod 0600 "$runtime" || return 12
)

# Uses the ordinary protected service transaction, not an independent installer.
ddnsto_zig_install() {
    if [ -n "$SERVICE_OLD" ]; then
        [ "$(ddnsto_linux_current_variant)" = zig ] && [ "${SERVICE_OLD#versions/}" = "$version_num" ] || {
            ddnsto_error 'E_VERSION: cross-client migration or downgrade is not permitted'; return 2;
        }
    fi
    if [ "$SERVICE_CACHED" = 0 ]; then
        mkdir -p "$transaction_dir/products" || return 12
        installer_download "$PROCESS_PRODUCT_PATH" "$transaction_dir/products/ddnsto" "$digest" 0 "$PROCESS_DOWNLOAD_BYTES" || return $?
        chmod 0755 "$transaction_dir/products/ddnsto" || return 12
        installer_exec_native "$ZSETUP_BIN" capture -o "$transaction_dir/client-version" --max-bytes 128 \
            --min-free-bytes "$INSTALLER_RESERVE" -- "$transaction_dir/products/ddnsto" -v || return $?
        [ "$(cat "$transaction_dir/client-version")" = "$version_num" ] || {
            ddnsto_error 'E_VERSION: raw Zig version differs from reviewed product metadata'; return 11;
        }
        installer_service_stage || return $?
        ddnsto_zig_service_wrapper "$SERVICE_EXEC" "${SERVICE_CONFIG%/*}/.ddnsto-zig.yaml" > "$SERVICE_CANDIDATE/bin/.service-run" || return 12
        installer_service_copy ddnsto || return $?
        installer_service_commit_version || return $?
    fi
    installer_service_activate
}

ddnsto_zig_register() {
    [ "${BUSINESS_ENV:-production}" = production ] || return 2
    DDNSTO_ZIG_NEW_RUNTIME=0
    zig_state=${SERVICE_CONFIG%/*}
    if [ "${ACTION:-install}" = update ]; then
        SERVICE_CONFIG_TOUCHED=0
        ddnsto_managed_rewrite_unit || return $?
        ddnsto_linux_register_environment
        return $?
    fi
    [ "$SERVICE_HAD_CONFIG" = 0 ] && [ "$SERVICE_HAD_UNIT" = 0 ] || {
        ddnsto_error 'E_OWNERSHIP: existing configuration must not be overwritten'; return 2;
    }
    # Unknown runtime data is not an invitation to take over an old identity.
    for zig_existing in "$zig_state/.ddnsto-zig.yaml" "$zig_state/.ddnsto_boot.cfg"; do
        [ ! -e "$zig_existing" ] && [ ! -L "$zig_existing" ] || {
            ddnsto_error 'E_OWNERSHIP: existing Zig state requires explicit migration'; return 2;
        }
    done
    mkdir -p "$zig_state/logs" || return 12
    [ "$("$ZSETUP_BIN" storage "$zig_state/logs" get system_protected)" = true ] || return 12
    installer_exec_native "$ZSETUP_BIN" capture -o "$SERVICE_CONFIG" --max-bytes 16384 \
        --min-free-bytes "$INSTALLER_RESERVE" -- jq -n --arg token "$TOKEN" \
        '{token:$token,routeridx:0,supplierCode:""}' || return $?
    chmod 0600 "$SERVICE_CONFIG" || return 12
    installer_service_escape_exec "${SERVICE_EXEC%/*}/.service-run"
    printf '[Unit]\nDescription=DDNSTO Zig\nAfter=network.target\n[Service]\nType=simple\nExecStart=/bin/sh "%s"\nRestart=always\nRestartSec=5\n[Install]\nWantedBy=multi-user.target\n' \
        "$service_escaped" > "$transaction_dir/zig-unit" || return 12
    installer_exec_native "$ZSETUP_BIN" capture -o "$SERVICE_UNIT" --max-bytes 16384 \
        --min-free-bytes "$INSTALLER_RESERVE" -- cat "$transaction_dir/zig-unit" || return $?
    chmod 0644 "$SERVICE_UNIT" || return 12
    DDNSTO_ZIG_NEW_RUNTIME=1
    ddnsto_linux_register_environment
}

# Read-only, bounded Docker discovery; never changes context or starts an engine.
# A reachable engine is NOT proof of a supported DDNSTO container installation.
ddnsto_probe_docker() (
    command -v docker >/dev/null 2>&1 || { echo cli-unavailable; return; }
    command -v timeout >/dev/null 2>&1 || { echo probe-timeout-unavailable; return; }
    if [ -n "${DOCKER_CONTEXT:-}" ]; then
        endpoint=$(timeout 5 docker context inspect "$DOCKER_CONTEXT" --format '{{.Endpoints.docker.Host}}' 2>/dev/null) || { echo context-unavailable; return; }
    elif [ -n "${DOCKER_HOST:-}" ]; then
        endpoint=$DOCKER_HOST
    else
        endpoint=$(timeout 5 docker context inspect --format '{{.Endpoints.docker.Host}}' 2>/dev/null) || { echo context-unavailable; return; }
    fi
    case "$endpoint" in
        unix:///*) socket_path=${endpoint#unix://} ;;
        '') echo context-unavailable; return ;;
        *) echo remote-endpoint; return ;;
    esac
    [ -S "$socket_path" ] || { echo socket-unavailable; return; }
    # Explicit endpoint prevents a context change from redirecting this probe.
    # Clear DOCKER_CONTEXT, which otherwise conflicts with an explicit host.
    unset DOCKER_CONTEXT
    engine=$(timeout 5 docker --host "$endpoint" info --format '{{.OSType}}|{{.Architecture}}|{{.OperatingSystem}}' 2>/dev/null) || { echo engine-unreachable; return; }
    case "$engine" in
        *'Docker Desktop'*) echo desktop-engine-unverified ;;
        linux\|*\|*) echo local-linux-engine ;;
        *) echo unsupported-engine ;;
    esac
)

# Restricted engineering candidate, not a native-device acceptance claim.
# main must embed this source, parse inputs, and hold the shared machine lock
# around ddnsto_docker_lifecycle for every mutating action. No bootstrap needed.
# Inputs: REQUESTED_METHOD=docker, detected_platform=linux, ACTION (default
# install), TOKEN (supplied or prompted only for conflict-free fresh install), DEVICE_NAME, NETWORK (or
# DDNSTO_DOCKER_NETWORK). main resolves TOKEN_FILE into TOKEN; this executor
# never reads TOKEN_FILE. Existing-container operations reject both inputs.
# DDNSTO_DOCKER_STATE_DIR is an engineering override, not a multi-instance API.
# Fresh install only. Same-pin update is a no-op; recreation/upgrade is blocked
# until the published binary's identity persistence has been verified.
# Uninstall retains ALL private state for future validated reinstallation.
# No claim that /ddnsto-config contains every identity input used by this image.

ddnsto_docker_error() { printf 'DDNSTO Docker: %s\n' "$*" >&2; }

ddnsto_docker_cli() (
    unset DOCKER_CONTEXT DOCKER_HOST DOCKER_TLS_VERIFY DOCKER_CERT_PATH
    timeout 120 docker --host "$ddocker_endpoint" "$@"
)

ddnsto_docker_discover() {
    [ "${REQUESTED_METHOD:-}" = docker ] && [ "${detected_platform:-}" = linux ] || {
        ddnsto_docker_error 'explicit Docker on generic Linux is required'; return 2;
    }
    [ "$(uname -s)" = Linux ] && [ "$(uname -m)" = x86_64 ] || return 2
    for ddocker_nas in /etc/synoinfo.conf /usr/syno /etc/config/uLinux.conf /etc/unraid-version /etc/openwrt_release; do
        [ ! -e "$ddocker_nas" ] || { ddnsto_docker_error 'NAS/OpenWrt networking is not accepted'; return 2; }
    done
    command -v docker >/dev/null 2>&1 && command -v timeout >/dev/null 2>&1 || return 2
    if [ -n "${DOCKER_CONTEXT:-}" ]; then
        ddocker_endpoint=$(timeout 5 docker context inspect "$DOCKER_CONTEXT" --format '{{.Endpoints.docker.Host}}' 2>/dev/null) || return 2
    elif [ -n "${DOCKER_HOST:-}" ]; then
        ddocker_endpoint=$DOCKER_HOST
    else
        ddocker_endpoint=$(timeout 5 docker context inspect --format '{{.Endpoints.docker.Host}}' 2>/dev/null) || return 2
    fi
    case "$ddocker_endpoint" in unix:///*) ;; *) ddnsto_docker_error 'local Unix endpoint required'; return 2 ;; esac
    case "$ddocker_endpoint" in *[!a-zA-Z0-9_./:-]*) return 2 ;; esac
    [ -S "${ddocker_endpoint#unix://}" ] || return 2
    ddocker_engine=$(
        unset DOCKER_CONTEXT DOCKER_HOST DOCKER_TLS_VERIFY DOCKER_CERT_PATH
        timeout 5 docker --host "$ddocker_endpoint" info --format '{{.OSType}}|{{.Architecture}}|{{.OperatingSystem}}|{{json .SecurityOptions}}' 2>/dev/null
    ) || return 2
    case "$ddocker_engine" in *Desktop*|*rootless*) ddnsto_docker_error 'Desktop/rootless engine is not accepted'; return 2 ;; esac
    case "$ddocker_engine" in linux\|x86_64\|*\|*|linux\|amd64\|*\|*) ;; *) ddnsto_docker_error 'Linux amd64 engine required'; return 2 ;; esac
    case "${ddocker_engine##*|}" in \[*\]) ;; *) ddnsto_docker_error 'engine security information unavailable'; return 2 ;; esac
    ddocker_image=linkease/ddnsto@sha256:f70d2afbb0da6b21ff8865a4f3d9869775360bfbec1fff03474e5478a702ad30
    ddocker_dir=${DDNSTO_DOCKER_STATE_DIR:-/etc/ddnsto-docker}
    case "$ddocker_dir" in /*) ;; *) return 2 ;; esac
    case "$ddocker_dir" in /|*/|*//*|*/../*|*/./*|*/..|*/.|*[!a-zA-Z0-9_./-]*) return 2 ;; esac
    # Inspect every component without following symlinks, even for fresh state.
    ddocker_component=$ddocker_dir
    while [ "$ddocker_component" != / ]; do
        [ ! -L "$ddocker_component" ] || { ddnsto_docker_error 'symlink state path rejected'; return 2; }
        ddocker_component=${ddocker_component%/*}
        ddocker_component=${ddocker_component:-/}
    done
}

ddnsto_docker_plan() (
    ddnsto_docker_discover || exit $?
    printf '%s\n' 'method=docker candidate=engineering' 'docker_installable=false' \
        'candidate_executor=available production_acceptance=unverified' \
        'network_required=bridge-or-host device_name_required=true' \
        'identity_persistence=unverified installation_performed=false'
)

ddnsto_docker_safe_value() {
    case "$1" in ''|*[!a-zA-Z0-9_-]*|-*) return 2 ;; esac
    [ "${#1}" -le 128 ]
}

ddnsto_docker_prompt_field() (
    exec 3<>/dev/tty
    printf '%s' "$1" >&3
    IFS= read -r ddocker_answer <&3 || exit 2
    printf '%s' "$ddocker_answer"
)

ddnsto_docker_fresh_inputs() {
    if [ -n "${NETWORK:-}" ] && [ -n "${DDNSTO_DOCKER_NETWORK:-}" ] && [ "$NETWORK" != "$DDNSTO_DOCKER_NETWORK" ]; then return 2; fi
    ddocker_network=${NETWORK:-${DDNSTO_DOCKER_NETWORK:-}}
    ddocker_token=${TOKEN:-}; ddocker_name=${DEVICE_NAME:-}
    # Reject invalid supplied fields before collecting any missing input.
    case "$ddocker_network" in ''|bridge|host) ;; *) ddnsto_docker_error 'network must be bridge or host'; return 2 ;; esac
    for ddocker_value in "$ddocker_token" "$ddocker_name"; do
        [ -z "$ddocker_value" ] || ddnsto_docker_safe_value "$ddocker_value" || {
            ddnsto_docker_error 'unsafe Token or device name'; return 2;
        }
    done
    if [ -z "$ddocker_token" ] && [ -n "${TOKEN_FILE:-}" ]; then
        ddnsto_docker_error 'Token file must be resolved by the entrypoint'; return 2
    fi
    if [ -z "$ddocker_token" ] || [ -z "$ddocker_name" ] || [ -z "$ddocker_network" ]; then
        [ -t 0 ] || {
            ddnsto_docker_error 'noninteractive fresh install requires Token, device name and explicit bridge or host network'; return 2;
        }
    fi
    if [ -z "$ddocker_token" ]; then
        ddocker_token=$(ddnsto_prompt_token) || { ddnsto_docker_error 'could not read Token'; return 2; }
    fi
    ddnsto_docker_safe_value "$ddocker_token" || { ddnsto_docker_error 'empty or unsafe Token'; return 2; }
    if [ -z "$ddocker_name" ]; then
        ddocker_name=$(ddnsto_docker_prompt_field 'Docker device name: ') || return 2
    fi
    ddnsto_docker_safe_value "$ddocker_name" || { ddnsto_docker_error 'empty or unsafe device name'; return 2; }
    if [ -z "$ddocker_network" ]; then
        ddocker_network=$(ddnsto_docker_prompt_field 'Docker network [bridge/host]: ') || return 2
    fi
    case "$ddocker_network" in bridge|host) ;; *) ddnsto_docker_error 'network must be bridge or host'; return 2 ;; esac
}

ddnsto_docker_private_file() {
    [ -f "$1" ] && [ ! -L "$1" ] && [ "$(stat -c '%u:%a:%h' "$1")" = "$(id -u):600:1" ]
}

ddnsto_docker_load() {
    [ -d "$ddocker_dir" ] && [ "$(stat -c '%u:%a' "$ddocker_dir")" = "$(id -u):700" ] || return 2
    for ddocker_file in container.env endpoint network image-id container-id; do
        ddnsto_docker_private_file "$ddocker_dir/$ddocker_file" || return 2
    done
    [ -d "$ddocker_dir/identity" ] && [ ! -L "$ddocker_dir/identity" ] || return 2
    [ "$(stat -c '%u:%a' "$ddocker_dir/identity")" = "$(id -u):700" ] || return 2
    [ "$(cat "$ddocker_dir/endpoint")" = "$ddocker_endpoint" ] || return 2
    ddocker_network=$(cat "$ddocker_dir/network")
    case "$ddocker_network" in bridge|host) ;; *) return 2 ;; esac
    ddocker_image_id=$(cat "$ddocker_dir/image-id")
    case "$ddocker_image_id" in sha256:*) ;; *) return 2 ;; esac
    [ "${#ddocker_image_id}" = 71 ] || return 2
    case "${ddocker_image_id#sha256:}" in *[!a-f0-9]*) return 2 ;; esac
    # Parse data, never source the env file. Reject extra keys and line changes.
    ddocker_token= ddocker_name=
    while IFS= read -r ddocker_line; do
        case "$ddocker_line" in
            TOKEN=*) [ -z "$ddocker_token" ] || return 2; ddocker_token=${ddocker_line#TOKEN=} ;;
            DEVICE_NAME=*) [ -z "$ddocker_name" ] || return 2; ddocker_name=${ddocker_line#DEVICE_NAME=} ;;
            *) return 2 ;;
        esac
    done < "$ddocker_dir/container.env"
    ddnsto_docker_safe_value "$ddocker_token" && ddnsto_docker_safe_value "$ddocker_name" || return 2
    printf 'TOKEN=%s\nDEVICE_NAME=%s\n' "$ddocker_token" "$ddocker_name" | cmp -s - "$ddocker_dir/container.env" || return 2
    ddocker_recorded_id=$(cat "$ddocker_dir/container-id")
    [ "$ddocker_recorded_id" = "$ddocker_id" ] || return 2
}

ddnsto_docker_expected() {
    printf '%s\n' "image=$ddocker_image" "imageid=$ddocker_image_id" \
        'name=/ddnsto-managed' "network=$ddocker_network" "attached_network=$ddocker_network" 'restart=unless-stopped' \
        'user=' 'privileged=false' 'cmd=["/usr/bin/ddnsto-monitor.sh"]' 'entrypoint=null' \
        'readonly=false' 'pid=' 'ipc=private' 'caps=0|0' 'security=0' 'devices=0' 'ports=0' \
        'groups=0' 'volumesfrom=0' 'device_requests=0' 'network_links=0' \
        "mount=bind|$ddocker_dir/identity|/ddnsto-config|true|rprivate" \
        'env=PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin' \
        'env=TZ=Asia/Shanghai' 'env=LOG_LEVEL=2' "env=TOKEN=$ddocker_token" \
        "env=DEVICE_NAME=$ddocker_name" 'label=io.ddnsto.installer=docker-candidate-v1' \
        "label=io.ddnsto.state=$ddocker_dir" 'label=maintainer=Janson <janson@linkease.com>'
}

ddnsto_docker_owned() {
    # Compare the complete allowlisted env/labels/mounts and execution settings.
    # Never echo inspect output: it contains credentials.
    ddocker_actual=$(ddnsto_docker_cli inspect --format 'image={{.Config.Image}}
imageid={{.Image}}
name={{.Name}}
network={{.HostConfig.NetworkMode}}
{{range $k,$v := .NetworkSettings.Networks}}attached_network={{$k}}
{{end}}restart={{.HostConfig.RestartPolicy.Name}}
user={{.Config.User}}
privileged={{.HostConfig.Privileged}}
cmd={{json .Config.Cmd}}
entrypoint={{json .Config.Entrypoint}}
readonly={{.HostConfig.ReadonlyRootfs}}
pid={{.HostConfig.PidMode}}
ipc={{.HostConfig.IpcMode}}
caps={{len .HostConfig.CapAdd}}|{{len .HostConfig.CapDrop}}
security={{len .HostConfig.SecurityOpt}}
devices={{len .HostConfig.Devices}}
ports={{len .HostConfig.PortBindings}}
groups={{len .HostConfig.GroupAdd}}
volumesfrom={{len .HostConfig.VolumesFrom}}
device_requests={{len .HostConfig.DeviceRequests}}
network_links={{len .HostConfig.Links}}
{{range .Mounts}}mount={{.Type}}|{{.Source}}|{{.Destination}}|{{.RW}}|{{.Propagation}}
{{end}}{{range .Config.Env}}env={{.}}
{{end}}{{range $k,$v := .Config.Labels}}label={{$k}}={{$v}}
{{end}}' "$ddocker_id" 2>/dev/null) || return 2
    ddocker_actual=$(printf '%s\n' "$ddocker_actual" | LC_ALL=C sort)
    ddocker_expected=$(ddnsto_docker_expected | LC_ALL=C sort)
    [ "$ddocker_actual" = "$ddocker_expected" ] || {
        ddnsto_docker_error 'container ownership/configuration mismatch; no changes made'; return 2;
    }
}

ddnsto_docker_report() {
    ddocker_running=$(ddnsto_docker_cli inspect --format '{{.State.Running}}' "$ddocker_id" 2>/dev/null) || return 2
    case "$ddocker_running" in true|false) ;; *) return 2 ;; esac
    printf 'operation=%s container_running=%s client_process=unverified cloud_status=unverified identity_persistence=unverified\n' "$1" "$ddocker_running"
}

ddnsto_docker_lifecycle() (
    # Disable tracing before reading private state or resolving Token arguments.
    set +x
    umask 077
    ACTION=${ACTION:-install}
    case "$ACTION" in install|update|status|start|stop|restart|uninstall|repair) ;; *) ddnsto_docker_error 'unsupported Docker action'; exit 2 ;; esac
    if [ "$ACTION" != status ] && [ "$(id -u)" != 0 ]; then
        ddnsto_docker_error 'Docker write actions require a root shell: run sudo -i, then rerun the installer in that shell. Elevating only the operation lock is insufficient.'
        exit 2
    fi
    ddnsto_docker_discover || exit $?
    [ -z "${DEVICE_IDX:-}${PUID:-}${PGID:-}${SUPPLIER_CODE:-}${FORCE_VERSION:-}" ] && [ "${VERIFY_STATUS:-0}" = 0 ] || {
        ddnsto_docker_error 'unsupported Docker fields'; exit 2;
    }
    for ddocker_native in "${DDNSTO_BIN_PATH:-/usr/local/bin/ddnsto}" "${DDNSTO_LINUX_CONFIG_DIR:-/etc/ddnsto}"; do
        [ ! -e "$ddocker_native" ] && [ ! -L "$ddocker_native" ] || { ddnsto_docker_error 'native installation conflict'; exit 2; }
    done
    # Query success is mandatory: an inaccessible engine is never an empty host.
    ddocker_id=$(ddnsto_docker_cli ps -a --no-trunc --filter 'name=^/ddnsto-managed$' --format '{{.ID}}' 2>/dev/null) || exit 2
    ddocker_labeled=$(ddnsto_docker_cli ps -a --no-trunc --filter 'label=io.ddnsto.installer=docker-candidate-v1' --format '{{.ID}}' 2>/dev/null) || exit 2
    [ "$ddocker_labeled" = "$ddocker_id" ] || { ddnsto_docker_error 'conflicting or renamed managed container'; exit 2; }
    if [ -n "$ddocker_id" ]; then
        case "$ddocker_id" in *[!a-f0-9]*) exit 2 ;; esac
        [ "${#ddocker_id}" = 64 ] || exit 2
        [ -z "${TOKEN:-}${TOKEN_FILE:-}${DEVICE_NAME:-}${NETWORK:-}${DDNSTO_DOCKER_NETWORK:-}" ] || {
            ddnsto_docker_error 'existing installation preserves credentials and networking'; exit 2;
        }
        ddnsto_docker_load && ddnsto_docker_owned || exit 2
        case "$ACTION" in
            install|update)
                printf '%s\n' 'operation=none installation=existing version=4.2.6 cloud_status=unverified' \
                    'identity_persistence=unverified replacement_update=blocked'
                exit 0 ;;
            status) ddnsto_docker_report status; exit $? ;;
            uninstall)
                ddnsto_docker_cli stop "$ddocker_id" >/dev/null 2>&1 || exit 13
                ddocker_running=$(ddnsto_docker_cli inspect --format '{{.State.Running}}' "$ddocker_id" 2>/dev/null) || exit 13
                [ "$ddocker_running" = false ] || exit 13
                ddnsto_docker_cli rm "$ddocker_id" >/dev/null 2>&1 || exit 13
                printf '%s\n' 'operation=uninstall state=retained cloud_status=unverified reinstall=blocked-identity-unverified'
                exit 0 ;;
            repair) ddocker_command=start ;;
            *) ddocker_command=$ACTION ;;
        esac
        ddnsto_docker_cli "$ddocker_command" "$ddocker_id" >/dev/null 2>&1 || { ddnsto_docker_error 'container operation failed; retained state'; exit 13; }
        ddnsto_docker_report "$ACTION" || exit $?
        if [ "$ACTION" = stop ]; then [ "$ddocker_running" = false ] || exit 13
        else [ "$ddocker_running" = true ] || exit 13; fi
        exit 0
    fi
    [ ! -e "$ddocker_dir" ] || { ddnsto_docker_error 'retained/incomplete state: recreation blocked until identity persistence is verified'; exit 2; }
    [ "$ACTION" = install ] || { ddnsto_docker_error 'no managed container'; exit 2; }
    # Only this proven-fresh branch may collect interactive inputs.
    ddnsto_docker_fresh_inputs || exit $?
    ddnsto_docker_cli pull --platform linux/amd64 "$ddocker_image" >/dev/null 2>&1 || { ddnsto_docker_error 'pinned image pull failed'; exit 11; }
    ddocker_image_id=$(ddnsto_docker_cli image inspect --format '{{.Id}}' "$ddocker_image" 2>/dev/null) || exit 11
    case "$ddocker_image_id" in sha256:*) ;; *) exit 11 ;; esac
    [ "${#ddocker_image_id}" = 71 ] || exit 11
    case "${ddocker_image_id#sha256:}" in *[!a-f0-9]*) exit 11 ;; esac
    # Atomic exclusive directory creation. A partial transaction is deliberately
    # retained and refused on rerun; never guess whether engine creation succeeded.
    mkdir -m 700 "$ddocker_dir" || exit 2
    mkdir -m 700 "$ddocker_dir/identity" || exit 2
    printf 'TOKEN=%s\nDEVICE_NAME=%s\n' "$ddocker_token" "$ddocker_name" > "$ddocker_dir/container.env" || exit 2
    printf '%s\n' "$ddocker_endpoint" > "$ddocker_dir/endpoint" || exit 2
    printf '%s\n' "$ddocker_network" > "$ddocker_dir/network" || exit 2
    printf '%s\n' "$ddocker_image_id" > "$ddocker_dir/image-id" || exit 2
    ddocker_id=$(ddnsto_docker_cli create --name ddnsto-managed --platform linux/amd64 \
        --network "$ddocker_network" --restart unless-stopped \
        --label io.ddnsto.installer=docker-candidate-v1 --label "io.ddnsto.state=$ddocker_dir" \
        --env-file "$ddocker_dir/container.env" \
        --mount "type=bind,src=$ddocker_dir/identity,dst=/ddnsto-config" "$ddocker_image" 2>/dev/null) || {
        ddnsto_docker_error 'container creation failed; private state retained'; exit 13;
    }
    case "$ddocker_id" in ''|*[!a-f0-9]*) exit 13 ;; esac
    [ "${#ddocker_id}" = 64 ] || exit 13
    printf '%s\n' "$ddocker_id" > "$ddocker_dir/container-id" || exit 13
    ddnsto_docker_owned || exit 2
    ddnsto_docker_cli start "$ddocker_id" >/dev/null 2>&1 || { ddnsto_docker_error 'start failed; container/state retained for explicit repair'; exit 13; }
    ddnsto_docker_report install || exit $?
    [ "$ddocker_running" = true ] || exit 13
)

# Only offer Docker for a fresh generic Linux host and a verified local engine.
ddnsto_method_interactive() { [ -t 0 ]; }

ddnsto_choose_method() (
    exec 3<>/dev/tty || exit 2
    printf '%s\n' 'A local Linux amd64 Docker engine is available.' \
        '0) Native installation (default)' \
        '1) Experimental Docker: identity persistence and replacement upgrades are NOT accepted yet.' >&3
    printf 'Installation method [0]: ' >&3
    IFS= read -r method_choice <&3 || method_choice=
    case "$method_choice" in ''|0) printf native ;; 1) printf docker ;; *) exit 2 ;; esac
)

ddnsto_offer_install_method() {
    [ "$detected_platform" = linux ] || return 0
    [ "$REQUESTED_METHOD" != docker ] || return 0
    docker_state=${DDNSTO_DOCKER_STATE_DIR:-/etc/ddnsto-docker}
    if [ -e "$docker_state" ] || [ -L "$docker_state" ]; then
        ddnsto_error 'Docker state exists; use --method docker explicitly. Native/container migration is not supported.'
        return 2
    fi
    [ "$REQUESTED_METHOD" = auto ] && [ "$ACTION" = install ] || return 0
    ddnsto_method_interactive || return 0
    for native_path in "${DDNSTO_BIN_PATH:-/usr/local/bin/ddnsto}" "${DDNSTO_LINUX_CONFIG_DIR:-/etc/ddnsto}"; do
        [ ! -e "$native_path" ] && [ ! -L "$native_path" ] || return 0
    done
    (REQUESTED_METHOD=docker; ddnsto_docker_discover >/dev/null 2>&1) || return 0
    method_choice=$(ddnsto_choose_method) || { ddnsto_error 'invalid method selection'; return 2; }
    case "$method_choice" in native) ;; docker) REQUESTED_METHOD=docker ;; *) return 2 ;; esac
}

#!/bin/sh
# Generated from templates/synology-download.sh.in and platform-releases.json; edit those sources, then run scripts/build-entrypoints.py.
# Shared SPK selection; manual downloads and automatic DSM adapter use one pin.
ddnsto_synology_select() {
    synology_error() { printf 'DDNSTO: %s\n' "$1" >&2; }
    version_file=${DDNSTO_DSM_VERSION_FILE:-/etc.defaults/VERSION}
    [ -f "$version_file" ] && [ -r "$version_file" ] || {
        synology_error 'cannot read DSM VERSION'; return 2;
    }
    # Read data only. Do not source vendor VERSION or evaluate its contents.
    # Extract every occurrence so duplicate/ambiguous keys fail validation.
    # Count first: command substitution strips trailing empty lines.
    [ "$(grep -c '^[[:space:]]*majorversion[[:space:]]*=' "$version_file")" = 1 ] &&
        [ "$(grep -c '^[[:space:]]*buildnumber[[:space:]]*=' "$version_file")" = 1 ] || {
        synology_error 'DSM VERSION requires exactly one majorversion and buildnumber'; return 2;
    }
    major=$(sed -n '/^[[:space:]]*majorversion[[:space:]]*=/ {
        s/^[[:space:]]*majorversion[[:space:]]*=[[:space:]]*//
        s/[[:space:]]*$//
        s/^"\(.*\)"$/\1/
        p
    }' "$version_file") || return 2
    build=$(sed -n '/^[[:space:]]*buildnumber[[:space:]]*=/ {
        s/^[[:space:]]*buildnumber[[:space:]]*=[[:space:]]*//
        s/[[:space:]]*$//
        s/^"\(.*\)"$/\1/
        p
    }' "$version_file") || return 2
    case "$major" in 6|7) ;; *) synology_error 'unsupported or ambiguous DSM major version'; return 2 ;; esac
    case "$build" in ''|*[!0-9]*) synology_error 'invalid or ambiguous DSM build number'; return 2 ;; esac
    [ "${#build}" -le 9 ] || { synology_error 'invalid DSM build number'; return 2; }
    case "$major" in 6) minimum=5940 ;; 7) minimum=41890 ;; esac
    [ "$build" -ge "$minimum" ] || { synology_error 'DSM build is below the supported minimum'; return 2; }
    arch=$(uname -m) || return 2
    case "$arch" in
        x86_64) family=x86 ;;
        armv7|armv7l) family=arm ;;
        aarch64)
            # This model has a real ARM32 package canary; do not infer support
            # for every ARM64 DSM kernel from the SPK architecture list.
            model=$(cat "${DDNSTO_DSM_MODEL_FILE:-/proc/sys/kernel/syno_hw_version}" 2>/dev/null) || return 2
            [ "$major:$model" = 7:DS220j ] || { synology_error 'ARM64 model compatibility is unverified'; return 2; }
            family=arm ;;
        *) synology_error 'Synology SPK supports only x86_64 and armv7'; return 2 ;;
    esac
    case "$family:$major" in
        arm:6) digest=394600fead1a8a77fc6a90f402f185cb4a5dd6dc947c0c7ddfc7dbca5ac96e1c ;;
        arm:7) digest=95a4700e9b97392918ba191ebad1887559789aeb4f00936272aa9241aadd970d ;;
        x86:6) digest=7499c2ca7be79ee7d28e5d820b9594c8dea65a816d8598ac19beb0e145d17714 ;;
        x86:7) digest=40522b3df3a042ef694ae4710606a6bdd78cfae30cb411fd7a1967c0c3ea85f0 ;;
    esac
    filename="ddnsto_${family}-dsm${major}.spk"
    relative="synology/4.2.9-7/$filename"
}

# Source-only Synology SPK download/manual-handoff helper.
# Downloads and digest verification belong to the caller's ddnsto_download.
ddnsto_synology_download() (
    umask 077
    synology_error() { printf 'DDNSTO: %s\n' "$1" >&2; }
    case "${ACTION:-install}" in
        install|download) ;;
        *) synology_error 'Synology supports only download or manual install handoff'; exit 2 ;;
    esac
    if [ -n "${TOKEN:-}${TOKEN_FILE:-}${FORCE_VERSION:-}" ] ||
        [ "${VERIFY_STATUS:-0}" != 0 ]; then
        synology_error 'Synology download does not accept credentials or installation flags; configure the package in DSM'
        exit 2
    fi
    case "${REQUESTED_METHOD:-auto}" in
        auto|native) ;;
        *) synology_error 'Synology download supports only auto or native method'; exit 2 ;;
    esac
    case "${PLAN_ONLY:-0}" in 0|1) ;; *) synology_error 'invalid plan flag'; exit 2 ;; esac

    ddnsto_synology_select || exit $?
    handoff() {
        printf '%s\n' 'platform=synology' 'package_version=4.2.9-7' \
            "dsm_major=$major" "dsm_build=$build" "arch=$arch" \
            'installation_performed=false' 'installation_status=manual-required' \
            'Open DSM Package Center > Manual Install and import the downloaded SPK.' \
            'Identity migration: back up existing Token/configuration and device identity before upgrading or migrating; follow the package migration instructions and verify the device identity afterward. No identity migration is performed by this helper.'
    }
    if [ "${PLAN_ONLY:-0}" = 1 ]; then
        printf '%s\n' 'operation=plan' 'download_performed=false' "package_relative=$relative" "package_sha256=$digest"
        handoff
        exit 0
    fi
    OUTPUT_DIR=${OUTPUT_DIR:-$PWD/ddnsto-downloads}
    # Prefix relative paths to avoid interpreting a leading '-' as an option.
    case "$OUTPUT_DIR" in /*) output=$OUTPUT_DIR ;; *) output="./$OUTPUT_DIR" ;; esac
    [ ! -L "$output" ] || { synology_error 'output directory must not be a symlink'; exit 2; }
    mkdir -p "$output" || exit 2
    output=$(cd "$output" && pwd -P) || exit 2
    work=$(mktemp -d "$output/ddnsto-synology.XXXXXX") || exit 2
    keep=0
    cleanup_synology() {
        code=$?
        trap - EXIT HUP INT TERM
        if [ "$keep" = 0 ]; then
            # Only our private staging file; never remove an existing package
            # or recursively delete the caller's output directory.
            rm -f "$work/$filename.part"
            rmdir "$work" 2>/dev/null || true
        fi
        exit "$code"
    }
    trap cleanup_synology EXIT
    trap 'exit 129' HUP
    trap 'exit 130' INT
    trap 'exit 143' TERM
    ddnsto_download "$relative" "$work/$filename.part" "$digest" || exit "$?"
    [ -f "$work/$filename.part" ] && [ -s "$work/$filename.part" ] && [ ! -L "$work/$filename.part" ] || {
        synology_error 'verified download did not produce a regular nonempty SPK'; exit 11;
    }
    mv "$work/$filename.part" "$work/$filename" || exit 2
    keep=1
    printf '%s\n' 'operation=download' 'download_performed=true' "package_path=$work/$filename" "package_sha256=$digest"
    handoff
    [ "${ACTION:-install}" = download ] || exit 20
)

# Non-service adapters still use the published native downloader. They never
# enter the Linux system-service installer on a NAS or a Docker-selected path.
ddnsto_synology_entry() (
    if [ "${PLAN_ONLY:-0}" = 1 ]; then ddnsto_synology_download "$@"; exit $?; fi
    if [ "${ZSETUP_INSTALLER_MODE:-0}" != 1 ]; then
        ZSETUP_BIN=$(bootstrap_zsetup_path) || exit $?
    fi
    ZSETUP_SOURCE_BASES=${ZSETUP_SOURCE_BASES:-$DIRECT_PRIMARY_BASES}
    ZSETUP_SOURCE_FALLBACK=${ZSETUP_SOURCE_FALLBACK-$DIRECT_FALLBACK_BASE}
    ddnsto_download() (
        relative=$1; output=$2; digest=$3
        set -- "$ZSETUP_BIN" download -o "$output" --sha256 "$digest" \
            --max-bytes 33554432 --min-free-bytes 8388608
        [ -z "${ZSETUP_CA_FILE:-}" ] || set -- "$@" --ca-file "$ZSETUP_CA_FILE"
        for base in $ZSETUP_SOURCE_BASES; do set -- "$@" "${base%/}/ddnsto/$relative"; done
        [ -z "$ZSETUP_SOURCE_FALLBACK" ] || set -- "$@" --fallback-url "${ZSETUP_SOURCE_FALLBACK%/}/ddnsto/$relative"
        # The private download owner joins its child before caller cleanup.
        native_child=
        trap '[ -z "$native_child" ] || { kill -TERM "$native_child" 2>/dev/null || true; wait "$native_child" 2>/dev/null || true; }' EXIT
        trap 'exit 129' HUP
        trap 'exit 130' INT
        trap 'exit 143' TERM
        "$@" &
        native_child=$!
        result=0; wait "$native_child" || result=$?
        native_child=
        exit "$result"
    )
    ddnsto_synology_download "$@"
)

ddnsto_docker_locked() (
    ddnsto_machine_locked ddnsto_docker_lifecycle
)

ddnsto_machine_locked() (
    [ "$(id -u)" = 0 ] || { printf '%s\n' 'DDNSTO: changes require an explicit root shell' >&2; exit 2; }
    # The same root-owned lease is used by native package/service adapters.
    ddnsto_bootstrap_safe_ancestors /etc || exit 12
    for directory in /etc/zsetup /etc/zsetup/install-locks; do
        [ -e "$directory" ] || mkdir -m 755 "$directory" || exit 12
        ddnsto_bootstrap_safe_ancestors "$directory" || exit 12
    done
    docker_lock=/etc/zsetup/install-locks/ddnsto
    mkdir -m 700 "$docker_lock" 2>/dev/null || { printf '%s\n' 'DDNSTO: another installation or recovery lease exists' >&2; exit 16; }
    trap 'result=$?; trap - EXIT HUP INT TERM; rmdir "$docker_lock" || result=16; exit "$result"' EXIT
    trap 'exit 129' HUP
    trap 'exit 130' INT
    trap 'exit 143' TERM
    ( "$@" )
)

# Sourced/embedded by main. Caller validates platform/arguments, checks root and
# holds the shared machine lock. This function returns, never exits its caller.
# Inputs: ACTION, TOKEN, package_manager, binary, config, service_path.
# No downloader, package file synthesis, or implicit install/migration here.
# Returns 2 on preflight/config errors, 13 on service failure, 14 when recovery
# needs the retained backup, 15 on incomplete/unverifiable removal; package
# removal failures retain their exit code. Signal exits: 129/130/143.
# Public entries: ddnsto_openwrt_lifecycle and the retained-config wrapper below.
# No marker schema is assumed: lifecycle requires package metadata. Main must
# not treat retained config as an installed native client.
ddnsto_ow_error() { printf 'DDNSTO OpenWrt: %s\n' "$*" >&2; }

ddnsto_ow_safe_path() (
    case "$1" in /*) ;; *) return 1 ;; esac
    case "$1" in /|*/|*//*|*/../*|*/./*|*/..|*/.|*[!a-zA-Z0-9_./-]*) return 1 ;; esac
    ow_path=$1
    while [ "$ow_path" != / ] && [ -n "$ow_path" ]; do
        [ ! -L "$ow_path" ] || return 1
        ow_path=${ow_path%/*}
    done
)

# Read-only state check used by the OpenWrt existing-install policy. Marker
# binds platform/package manager AND all managed paths; it contains no token.
# Root-owned production config directory is the trust boundary, not a basename.
ddnsto_openwrt_retained_state_valid() (
    binary=${DDNSTO_OPENWRT_BIN_PATH:-/usr/sbin/ddnstod}
    config=${DDNSTO_CONFIG_PATH:-/etc/config/ddnsto}
    service_path=${DDNSTO_SERVICE_PATH:-/etc/init.d/ddnsto}
    ow_marker=${config%/*}/.uninstalled-openwrt-v1
    case "${package_manager:-}" in opkg|apk) ;; *) return 1 ;; esac
    for ow_file in "$binary" "$config" "$service_path" "$ow_marker"; do
        ddnsto_ow_safe_path "$ow_file" || return 1
    done
    [ -f "$config" ] && [ -f "$ow_marker" ] || return 1
    ow_expected=$(printf 'ddnsto-openwrt-retained-v1\n%s\n%s\n%s\n%s\n' "$package_manager" "$binary" "$config" "$service_path")
    ow_actual=$(cat "$ow_marker") || return 1
    [ "$ow_expected" = "$ow_actual" ]
)

# Metadata contracts, not basename guesses. opkg search uses fnmatch, hence
# safe_path excludes glob characters. print_pkg emits NAME - VERSION [- DESC].
# https://github.com/openwrt/opkg-lede/blob/master/libopkg/opkg_cmd.c
# APK quiet --who-owns emits exact dependency names (not name-version strings).
# https://github.com/alpinelinux/apk-tools/blob/v2.14.4/src/app_info.c
# https://github.com/alpinelinux/apk-tools/blob/v3.0.0/src/app_info.c
# Unknown CLI output/firmware variants fail closed; these are not integrity
# checks of installed bytes and do not certify third-party package hooks.
ddnsto_ow_owned() (
    if [ "$package_manager" = opkg ]; then
        ow_owner=$(opkg search "$1" 2>/dev/null) || return 1
        case "$ow_owner" in *'
'*) return 1 ;; esac
        case "$ow_owner" in
            'ddnsto - '?*) return 0 ;;
            '') ;; # Retained conffiles may be absent from opkg's file list.
            *) return 1 ;;
        esac
        [ "$1" = "${config:-/etc/config/ddnsto}" ] || return 1
        ow_status=$(opkg status ddnsto 2>/dev/null) || return 1
        printf '%s\n' "$ow_status" | LC_ALL=C awk -v target="$1" '
            /^Package:/ { packages++; if ($0 != "Package: ddnsto") bad=1 }
            /^Status:/ {
                statuses++
                if (NF!=4 || $4!="installed") bad=1
            }
            /^Conffiles:$/ { sections++; in_config=1; next }
            /^[^ \t]/ { in_config=0 }
            in_config && $1==target {
                matches++
                if (NF!=2 || $2 ~ /[^0-9a-f]/ || (length($2)!=32 && length($2)!=64)) bad=1
            }
            END { exit !(packages==1 && statuses==1 && sections==1 && matches==1 && !bad) }
        '
    else
        ow_owner=$(apk -q info --who-owns "$1" 2>/dev/null) || return 1
        [ "$ow_owner" = ddnsto ]
    fi
)

ddnsto_ow_packages() (
    if [ "$package_manager" = opkg ]; then
        ow_listing=$(opkg list-installed 2>/dev/null) || return 1
        printf '%s\n' "$ow_listing" | while read -r ow_name ow_dash ow_version ow_rest; do
            [ -n "$ow_name" ] || continue
            [ "$ow_dash" = - ] && [ -n "$ow_version" ] || exit 1
            case "$ow_name" in *[!a-zA-Z0-9+_.-]*) exit 1 ;; esac
            printf '%s\n' "$ow_name"
        done
    else
        ow_listing=$(apk info 2>/dev/null) || return 1
        printf '%s\n' "$ow_listing" | while IFS= read -r ow_name; do
            [ -n "$ow_name" ] || continue
            case "$ow_name" in *[!a-zA-Z0-9+_.-]*) exit 1 ;; esac
            printf '%s\n' "$ow_name"
        done
    fi
)

ddnsto_ow_has_package() {
    printf '%s\n' "$ow_packages" | grep -Fqx "$1"
}

ddnsto_ow_restore() {
    ddnsto_ow_safe_path "$config" &&
        { [ ! -e "$config" ] || [ -f "$config" ]; } || return 1
    cp -p "$ow_work/original" "$ow_work/restore" &&
        mv -f "$ow_work/restore" "$config"
}

ddnsto_ow_finish() {
    ow_rc=$?
    trap - 0 HUP INT TERM
    if [ "$ow_dirty" = 1 ]; then
        if ! ddnsto_ow_restore; then
            ddnsto_ow_error "configuration restore failed; backup retained at $ow_work/original"
            exit 14
        fi
        ddnsto_ow_error 'operation failed; configuration restored; service state requires inspection'
    elif [ "$ow_rc" != 0 ]; then
        ddnsto_ow_error 'operation failed; original configuration preserved'
    fi
    rm -f "$ow_work/original" "$ow_work/restore" "$ow_work/marker" "$ow_work/config/ddnsto" "$ow_work/delta/ddnsto"
    rmdir "$ow_work/config" "$ow_work/delta" "$ow_work" 2>/dev/null
    exit "$ow_rc"
}

# Main-only integration seam for reinstall of previously retained configuration.
# Caller holds the machine lock, has validated retained ownership/platform/root,
# and supplies its existing pinned-package install callback. Callback MUST NOT
# explicitly start services or overwrite this wrapper's private backup. Pinned
# package hooks may call start: all checked Standard/Lite IPK/APK init scripts
# gate procd startup on enabled=1, and shipped defaults have enabled=0. Disable
# UCI before hooks, stop the old service, restore only after all hooks complete.
# New product pins must revalidate this init/default-config contract. Runs in a
# subshell, so exports/variables/traps do not propagate back. Output is suppressed
# because package hooks can print credentials. No implicit downloads here.
# Restore completes before return, including callback failure. On return 0 main
# may invoke ACTION=repair with TOKEN empty to enable/start the restored config.
# Wrapper emits no operation-success record. Main owns the full reinstall result.
ddnsto_openwrt_with_retained_config() (
    set +x
    set +e
    umask 077
    [ "$#" -gt 0 ] || { ddnsto_ow_error 'package-only reinstall callback required'; return 2; }
    ddnsto_ow_safe_path "$config" && [ -f "$config" ] && [ "${config##*/}" = ddnsto ] || {
        ddnsto_ow_error 'safe retained UCI configuration required'; return 2
    }
    ow_pending=$(uci -c "${config%/*}" -q changes ddnsto 2>/dev/null) && [ -z "$ow_pending" ] || {
        ddnsto_ow_error 'pending UCI changes or unreadable configuration'; return 2
    }
    for ow_file in "$binary" "$service_path"; do
        ddnsto_ow_safe_path "$ow_file" || return 2
        if [ -e "$ow_file" ]; then
            [ -f "$ow_file" ] && [ -x "$ow_file" ] && ddnsto_ow_owned "$ow_file" || {
                ddnsto_ow_error 'existing program/service is not package owned'; return 2
            }
        fi
    done
    ow_work=$(mktemp -d "${config%/*}/.ddnsto-lifecycle.XXXXXX") || return 2
    ow_dirty=0
    trap ddnsto_ow_finish 0
    trap 'exit 129' HUP
    trap 'exit 130' INT
    trap 'exit 143' TERM
    mkdir "$ow_work/config" "$ow_work/delta" || return 2
    cp -p "$config" "$ow_work/original" || return 2
    cp -p "$config" "$ow_work/config/ddnsto" || return 2
    ow_section=$(uci -c "$ow_work/config" -t "$ow_work/delta" -q get 'ddnsto.@ddnsto[0]' 2>/dev/null)
    [ "$ow_section" = ddnsto ] && ! uci -c "$ow_work/config" -t "$ow_work/delta" -q get 'ddnsto.@ddnsto[1]' >/dev/null 2>&1 || {
        ddnsto_ow_error 'exactly one ddnsto UCI section required before package hooks'; return 2
    }
    uci -c "$ow_work/config" -t "$ow_work/delta" -q set 'ddnsto.@ddnsto[0].enabled=0' >/dev/null 2>&1 &&
        uci -c "$ow_work/config" -t "$ow_work/delta" -q commit ddnsto >/dev/null 2>&1 || return 2
    ow_dirty=1
    mv -f "$ow_work/config/ddnsto" "$config" || return 2
    if [ -f "$service_path" ]; then
        "$service_path" stop >/dev/null 2>&1 && ddnsto_ow_wait_service stopped || {
            ddnsto_ow_error 'could not stop existing client; package changes not attempted'; return 13
        }
    fi
    ow_callback_rc=0
    ( "$@" ) >/dev/null 2>&1 || ow_callback_rc=$?
    if ! ddnsto_ow_restore; then
        ddnsto_ow_error 'reinstall may be partial; configuration restore failed'; return 14
    fi
    ow_dirty=0
    if [ "$ow_callback_rc" != 0 ]; then
        ddnsto_ow_error 'reinstall callback failed; packages may be partial; configuration retained'
    fi
    return "$ow_callback_rc"
)

ddnsto_ow_wait_service() {
    ow_attempt=0
    while :; do
        ow_status=0
        "$service_path" status >/dev/null 2>&1 || ow_status=$?
        case "$1:$ow_status" in running:0|stopped:1|stopped:3) return 0 ;; esac
        case "$ow_status" in 0|1|3) ;; *) return 13 ;; esac
        ow_attempt=$((ow_attempt + 1))
        [ "$ow_attempt" -lt 10 ] || return 13
        sleep 1
    done
}

# Resume only after the original UCI bytes have been restored. Disabled installs
# stay disabled; this does not rewrite Token, enabled, index or identity fields.
ddnsto_openwrt_resume_config() (
    set +x
    set +e
    for ow_file in "$binary" "$config" "$service_path"; do
        ddnsto_ow_safe_path "$ow_file" && [ -f "$ow_file" ] && ddnsto_ow_owned "$ow_file" || {
            ddnsto_ow_error 'package installation incomplete; configuration retained'; return 15
        }
    done
    ow_enabled=$(uci -c "${config%/*}" -q get 'ddnsto.@ddnsto[0].enabled' 2>/dev/null) || ow_enabled=0
    case "$ow_enabled" in
        1|on|true|yes|enabled)
            "$service_path" enable >/dev/null 2>&1 && "$service_path" restart >/dev/null 2>&1 &&
                ddnsto_ow_wait_service running || { ddnsto_ow_error 'packages installed; service restart failed; configuration retained'; return 13; }
            ;;
        *)
            "$service_path" disable >/dev/null 2>&1 && "$service_path" stop >/dev/null 2>&1 &&
                ddnsto_ow_wait_service stopped || { ddnsto_ow_error 'packages installed; service stop failed; configuration retained'; return 13; }
            ;;
    esac
)

ddnsto_ow_uninstall() {
    # Client internal/identity/openwrt_uci.go stores index/router_id/mode/UUID
    # in /etc/config/ddnsto. Native /etc/ddnsto state is never deleted here.
    # Package Makefile declares this conffile. Its postinst runs uci-defaults;
    # OpenWrt lib/functions.sh default_prerm disables/stops package init files.
    # Read-only archive inspection (2026-10-21) matched product-pins.sh:
    # standard/4.2.6 x86_64 IPK a7d868da... and APK 470e4ea4... both invoke
    # default_prerm; Lite 4.2.2 and LuCI/language IPKs do likewise. APK's ADB
    # metadata also declares /etc/config/ddnsto. These hooks do not remove
    # additional identity files. This is not validation of every vendor build.
    # Snapshot BEFORE any service/package hooks, restore AFTER all hooks even
    # if removal fails. No --force, autoremove, purge or recursive file deletion.
    set --
    for ow_package in app-meta-ddnsto luci-i18n-ddnsto-zh-cn luci-app-ddnsto ddnsto; do
        if ddnsto_ow_has_package "$ow_package"; then set -- "$@" "$ow_package"; fi
    done
    ow_dirty=1
    if [ -f "$service_path" ]; then
        "$service_path" disable >/dev/null 2>&1 && "$service_path" stop >/dev/null 2>&1 || {
            ddnsto_ow_error 'service stop/disable failed; packages were not removed'; return 13
        }
    fi
    ow_remove_rc=0
    if [ "$package_manager" = opkg ]; then
        opkg remove "$@" >/dev/null 2>&1 || ow_remove_rc=$?
    else
        apk del "$@" >/dev/null 2>&1 || ow_remove_rc=$?
    fi
    if ! ddnsto_ow_restore; then
        ddnsto_ow_error 'uninstall may be partial; configuration restore failed'; return 14
    fi
    ow_dirty=0
    if [ "$ow_remove_rc" != 0 ]; then
        ddnsto_ow_error 'uninstall failed or partial; configuration retained; inspect package state before retry'
        return "$ow_remove_rc"
    fi
    ow_packages=$(ddnsto_ow_packages) || {
        ddnsto_ow_error 'uninstall may be partial; cannot verify remaining packages'; return 15
    }
    for ow_package do
        if ddnsto_ow_has_package "$ow_package"; then
            ddnsto_ow_error 'uninstall partial; requested package remains installed; configuration retained'; return 15
        fi
    done
    # Publish retained ownership only after verified removal and config restore.
    ddnsto_ow_safe_path "$ow_marker" && { [ ! -e "$ow_marker" ] || [ -f "$ow_marker" ]; } || {
        ddnsto_ow_error 'packages removed; configuration retained; marker destination became unsafe'; return 15
    }
    printf 'ddnsto-openwrt-retained-v1\n%s\n%s\n%s\n%s\n' "$package_manager" "$binary" "$config" "$service_path" > "$ow_work/marker" &&
        mv -f "$ow_work/marker" "$ow_marker" || {
        ddnsto_ow_error 'packages removed and configuration retained, but retained marker write failed'; return 15
    }
    printf 'operation=uninstall config=retained identity=retained cloud_status=unverified\n'
}

ddnsto_openwrt_lifecycle() (
    set +x
    set +e
    umask 077
    export LC_ALL=C
    case "${ACTION:-}" in start|stop|restart|configure|repair|uninstall) ;; *) ddnsto_ow_error 'unsupported lifecycle action'; return 2 ;; esac
    case "${package_manager:-}" in opkg|apk) ;; *) ddnsto_ow_error 'opkg or apk required'; return 2 ;; esac
    [ "${REQUESTED_METHOD:-auto}" != docker ] || { ddnsto_ow_error 'container migration is not supported'; return 2; }
    if [ "$ACTION" = configure ]; then
        case "${TOKEN:-}" in ''|*[!a-zA-Z0-9_-]*) ddnsto_ow_error 'invalid or missing token'; return 2 ;; esac
    elif [ -n "${TOKEN:-}" ]; then
        ddnsto_ow_error 'credentials are only accepted for configure'; return 2
    fi
    ow_marker=${config%/*}/.uninstalled-openwrt-v1
    if [ -e "$ow_marker" ] || [ -L "$ow_marker" ]; then
        ddnsto_openwrt_retained_state_valid || {
            ddnsto_ow_error 'unrecognized or unsafe retained marker'; return 2
        }
    fi
    for ow_file in "$binary" "$config" "$service_path"; do
        ddnsto_ow_safe_path "$ow_file" || {
            ddnsto_ow_error 'unsafe or symlink installation path'; return 2
        }
        if [ "$ACTION" = uninstall ] && [ "$ow_file" != "$config" ] && [ ! -e "$ow_file" ]; then
            continue
        fi
        [ -f "$ow_file" ] || {
            ddnsto_ow_error 'regular files and non-symlink paths required; use explicit update for missing package files'
            return 2
        }
    done
    [ "${config##*/}" = ddnsto ] || { ddnsto_ow_error 'UCI config filename must be ddnsto'; return 2; }
    if [ "$ACTION" != uninstall ]; then
        [ -x "$binary" ] && [ -x "$service_path" ] || {
            ddnsto_ow_error 'valid OpenWrt config and executable package files required'; return 2
        }
    elif [ -e "$service_path" ] && [ ! -x "$service_path" ]; then
        ddnsto_ow_error 'package init script is not executable'; return 2
    fi
    ow_packages=$(ddnsto_ow_packages) && ddnsto_ow_has_package ddnsto || {
        ddnsto_ow_error 'installed ddnsto package metadata unavailable'; return 2
    }
    for ow_file in "$binary" "$config" "$service_path"; do
        ddnsto_ow_owned "$ow_file" || {
            ddnsto_ow_error 'package ownership not verified; external/native/container migration refused'; return 2
        }
    done
    ow_pending=$(uci -c "${config%/*}" -q changes ddnsto 2>/dev/null) && [ -z "$ow_pending" ] || {
        ddnsto_ow_error 'pending UCI changes or unreadable UCI state; commit or revert them first'; return 2
    }
    ow_work=$(mktemp -d "${config%/*}/.ddnsto-lifecycle.XXXXXX") || return 2
    ow_dirty=0
    trap ddnsto_ow_finish 0
    trap 'exit 129' HUP
    trap 'exit 130' INT
    trap 'exit 143' TERM
    mkdir "$ow_work/config" "$ow_work/delta" || return 2
    cp -p "$config" "$ow_work/original" || return 2
    if [ "$ACTION" = uninstall ]; then
        ddnsto_ow_uninstall
        return $?
    fi
    cp -p "$config" "$ow_work/config/ddnsto" || return 2
    ow_section=$(uci -c "$ow_work/config" -t "$ow_work/delta" -q get 'ddnsto.@ddnsto[0]' 2>/dev/null)
    [ "$ow_section" = ddnsto ] && ! uci -c "$ow_work/config" -t "$ow_work/delta" -q get 'ddnsto.@ddnsto[1]' >/dev/null 2>&1 || {
        ddnsto_ow_error 'exactly one ddnsto UCI section required'; return 2
    }
    if [ "$ACTION" = configure ]; then
        uci -c "$ow_work/config" -t "$ow_work/delta" -q set "ddnsto.@ddnsto[0].token=$TOKEN" >/dev/null 2>&1 || return 2
    elif [ "$ACTION" != stop ]; then
        ow_token=$(uci -c "$ow_work/config" -t "$ow_work/delta" -q get 'ddnsto.@ddnsto[0].token' 2>/dev/null)
        [ -n "$ow_token" ] || { ddnsto_ow_error 'existing token required; use configure first'; return 2; }
        unset ow_token
    fi
    ow_enable=1
    [ "$ACTION" != stop ] || ow_enable=0
    uci -c "$ow_work/config" -t "$ow_work/delta" -q set "ddnsto.@ddnsto[0].enabled=$ow_enable" >/dev/null 2>&1 || return 2
    uci -c "$ow_work/config" -t "$ow_work/delta" -q commit ddnsto >/dev/null 2>&1 || return 2
    ow_dirty=1
    mv -f "$ow_work/config/ddnsto" "$config" || return 2
    if [ "$ACTION" = stop ]; then
        "$service_path" disable >/dev/null 2>&1 && "$service_path" stop >/dev/null 2>&1 &&
            ddnsto_ow_wait_service stopped || return 13
        ow_dirty=0
        printf 'operation=stop local_service=stopped cloud_status=unverified\n'
        return 0
    fi
    "$service_path" enable >/dev/null 2>&1 || return 13
    "$service_path" restart >/dev/null 2>&1 || return 13
    ow_attempt=0
    while ! "$service_path" status >/dev/null 2>&1; do
        ow_attempt=$((ow_attempt + 1))
        [ "$ow_attempt" -lt 10 ] || {
            ddnsto_ow_error 'service failed to reach running state'; return 13
        }
        sleep 1
    done
    ow_dirty=0
    printf 'operation=%s local_service=running cloud_status=unverified\n' "$ACTION"
)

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
                'luci-app-ddnsto:luci-app-ddnsto-4.2.8-r2 noarch '*' [installed]'|\
                'luci-i18n-ddnsto-zh-cn:luci-i18n-ddnsto-zh-cn-26.119.35588~d3ed445 noarch '*' [installed]') ;;
                *) return 2 ;;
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

# Companion UI is independent of the running client's version and identity.
ddnsto_luci_dependencies_ready() {
    ow_packages=$(ddnsto_ow_packages) || return 2
    [ "${LUCI_LEGACY:-0}" != 1 ] || ddnsto_ow_has_package block-mount || return 2
    [ "${LUCI_LEGACY:-0}" = 1 ] || ddnsto_ow_has_package luci-lua-runtime || return 2
    [ -s /usr/lib/lua/luci/cbi.lua ]
}

ddnsto_luci_dependency_help() {
    luci_dependencies='luci-lua-runtime'
    [ "${LUCI_LEGACY:-0}" != 1 ] || luci_dependencies='block-mount'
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
    OW_TMP_MODE=0; OW_LOWSPACE=0
    if [ -z "${installer_work_dir:-${ZSETUP_WORK_DIR:-}}" ] &&
        [ "$("$ZSETUP_BIN" storage /tmp get memory_backed 2>/dev/null)" = true ]; then OW_TMP_MODE=1; fi
    case "$package_manager" in opkg) pkg_ext=ipk ;; apk) pkg_ext=apk ;; *) return 2 ;; esac
    ddnsto_luci_select || return $?
    OW_DOWNLOAD_BYTES=0; OW_EXPANDED_BYTES=0
    for luci_budget_path in "$LUCI_APP_PATH" "$LUCI_LANGUAGE_PATH"; do
        [ -n "$luci_budget_path" ] || continue
        if [ "$luci_budget_path" = "$LUCI_APP_PATH" ]; then
            [ "${LUCI_APP_NEEDED:-1}" != 0 ] || continue
        else
            [ "${LUCI_LANGUAGE_NEEDED:-1}" != 0 ] || continue
        fi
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
        OW_DATABASE_BYTES=$(ddnsto_openwrt_database_bytes) || return 12
        OW_REQUIRED_BYTES=$((OW_EXPANDED_BYTES + OW_DATABASE_BYTES + 65536))
        OW_LOWSPACE=1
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
            luci_next='检查包管理器依赖和剩余空间；当前页面包需要可用的 LuCI Lua 运行库；不要卸载客户端'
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

# Default workflow. Platform executors keep their own locks and rollback.
# Logs contain bounded installer events, never raw child output or credentials.
ddnsto_flow_note() {
    [ -n "${DDNSTO_FLOW_DIR:-}" ] || return 0
    case "$1" in checking|installing|installed|starting|started) ;; *) return 2 ;; esac
    printf '%s\n' "$1" > "$DDNSTO_FLOW_DIR/state"
    printf 'stage=%s\n' "$1" >> "$DDNSTO_FLOW_DIR/events.log"
}

ddnsto_flow_error() {
    if [ -n "${DDNSTO_FLOW_DIR:-}" ]; then
        printf '%s\n' "$1" "$2" "$3" > "$DDNSTO_FLOW_DIR/reason"
        printf 'error=%s\n' "$1" >> "$DDNSTO_FLOW_DIR/events.log"
    fi
    if [ "${DDNSTO_FLOW_SUMMARY:-0}" != 1 ]; then
        printf 'DDNSTO [%s]：%s。%s\n' "$1" "$2" "$3" >&2
    fi
    return 2
}

# Strict numeric release triples. Unknown/prerelease versions require review,
# never lexical comparison or a silent downgrade. Bound arithmetic operands.
ddnsto_version_parts() (
    case "$1" in ''|*[!0-9.]*|.*|*.|*..*) exit 2 ;; esac
    IFS=.; set -- $1
    [ "$#" = 3 ] || exit 2
    for part do
        [ "${#part}" -le 6 ] || exit 2
        case "$part" in 0|[1-9]|[1-9][0-9]*) ;; *) exit 2 ;; esac
    done
    printf '%s %s %s\n' "$1" "$2" "$3"
)

ddnsto_version_order() (
    left=$(ddnsto_version_parts "$1") || exit 2
    right=$(ddnsto_version_parts "$2") || exit 2
    set -- $left $right
    while [ "$#" -gt 3 ]; do
        [ "$1" -le "$4" ] || { printf '1\n'; exit 0; }
        [ "$1" -ge "$4" ] || { printf '%s\n' -1; exit 0; }
        shift
    done
    printf '0\n'
)

ddnsto_ensure_decision() {
    ENSURE_ACTION=install
    [ -n "$1" ] || return 0
    ensure_order=$(ddnsto_version_order "$1" "$2") || {
        ddnsto_flow_error E_VERSION '无法安全判断已安装版本，未执行覆盖' '请检查现有安装来源'; return 2;
    }
    ENSURE_ACTION=start
    [ "$ensure_order" != -1 ] || ENSURE_ACTION=update
}

ddnsto_ensure_preflight() {
    case "$detected_platform" in linux|openwrt|synology|asus) ;; *)
        ddnsto_flow_error E_PLATFORM '此设备暂不支持自动安装' '请使用该设备的手动安装教程'; return 2 ;;
    esac
    [ -n "$TOKEN" ] && [ "${#TOKEN}" -le 16384 ] || {
        ddnsto_flow_error E_TOKEN '缺少有效的账号 Token' '请登录控制台重新复制完整命令'; return 2;
    }
    [ "$REQUESTED_METHOD" != docker ] || {
        ddnsto_flow_error E_METHOD 'Docker 自动安装尚未完成验收' '请使用已验收的原生平台；不会自动切换安装方式'; return 2;
    }
    { [ -z "$FORCE_VERSION" ] || [ "$detected_platform" = linux ]; } && [ "$VERIFY_STATUS" = 0 ] || {
        ddnsto_flow_error E_OPTIONS '默认流程不接受手选版本或云端检查选项' '请重新复制默认命令'; return 2;
    }
    [ -z "${DDNSTO_VERSION:-}" ] || [ "$DDNSTO_VERSION" = "$(ddnsto_recommended_version "$detected_platform")" ] || {
        ddnsto_flow_error E_VERSION '默认流程只使用该审核安装器固定的客户端版本' '请使用推荐版本入口'; return 2;
    }
}

ddnsto_flow_finish() {
    flow_rc=$1
    trap - EXIT
    # Once cancellation starts, repeated signals must not interrupt the join
    # or abandon the platform controller's rollback/lock cleanup.
    trap '' HUP INT TERM
    if [ -n "${flow_child:-}" ]; then
        kill -TERM "$flow_child" 2>/dev/null || true
        wait "$flow_child" 2>/dev/null || true
    fi
    flow_state=$(cat "$DDNSTO_FLOW_DIR/state")
    if [ "$flow_rc" = 0 ] && [ "$flow_state" != started ]; then flow_rc=13; fi
    if [ "$flow_rc" = 0 ]; then
        printf '%s\n' 'DDNSTO：安装成功，启动成功。' '仅验证本地运行；设备在线状态请查看客户端运行日志。'
        [ ! -f "$DDNSTO_FLOW_DIR/notice" ] || cat "$DDNSTO_FLOW_DIR/notice"
    else
        flow_code=E_EXECUTOR
        flow_reason="平台执行失败（退出码 $flow_rc），未能确认启动成功"
        flow_next='请检查安装状态和服务日志后重试；不要删除配置或强制重装'
        if [ -f "$DDNSTO_FLOW_DIR/reason" ]; then
            { IFS= read -r flow_code; IFS= read -r flow_reason; IFS= read -r flow_next; } < "$DDNSTO_FLOW_DIR/reason"
        fi
        printf '\n===== 安装结果 =====\nDDNSTO [%s]：%s\n' "$flow_code" "$flow_reason" >&2
        if [ "$flow_state" = checking ] && [ -f "$DDNSTO_FLOW_DIR/checks.txt" ]; then
            sed -n '/^\[.*\] blocked/p' "$DDNSTO_FLOW_DIR/checks.txt" >&2
        fi
        if [ -f "$DDNSTO_FLOW_DIR/protection" ]; then
            IFS= read -r flow_protection < "$DDNSTO_FLOW_DIR/protection" || flow_protection=
            printf '检查详情：%s\n' "$flow_protection" >&2
        fi
        case "$flow_state" in installed) printf '%s\n' '当前状态：安装成功，尚未确认启动；请检查上方原因，配置保留。' >&2 ;;
            started) printf '%s\n' '当前状态：客户端已安装并确认启动；后续附加步骤未完成，请查看上方原因。' >&2 ;;
            starting) printf '%s\n' '当前状态：安装成功，启动失败；配置保留，请检查服务日志。' >&2 ;;
            installing) printf '%s\n' '当前状态：安装未完成；恢复已由平台执行器尝试，需检查残留状态。' >&2 ;;
            *) printf '%s\n' '当前状态：未确认安装完成；未自动换绑或卸载。' >&2 ;; esac
        printf '\n===== 下一步 =====\n%s\n' "$flow_next" >&2
        if [ "$flow_state" = checking ] && [ -f "$DDNSTO_FLOW_DIR/checks.txt" ]; then
            # Only curated path diagnostics, never replay arbitrary check output.
            sed -n '/^只读检查命令：ls -ldn /p' "$DDNSTO_FLOW_DIR/checks.txt" >&2
        fi
        [ ! -f "$DDNSTO_FLOW_DIR/manual" ] || cat "$DDNSTO_FLOW_DIR/manual" >&2
    fi
    printf 'exit_code=%s\n' "$flow_rc" >> "$DDNSTO_FLOW_DIR/events.log"
    printf '脱敏诊断记录：%s/events.log\n' "$DDNSTO_FLOW_DIR" >&2
    [ ! -f "$DDNSTO_FLOW_DIR/checks.txt" ] || printf '详细自检记录：%s/checks.txt\n' "$DDNSTO_FLOW_DIR" >&2
    exit "$flow_rc"
}

# This terminal entry exits via ddnsto_flow_finish. Keep its traps in the public
# shell, not an implicit function subshell that SIGTERM to the public PID skips.
ddnsto_ensure_entry() {
    set +x
    umask 077
    DDNSTO_FLOW_SUMMARY=1
    # mktemp creates the private destination, never reuse an inherited path.
    if [ "${detected_platform:-}" = asus ]; then
        ddnsto_asus_storage || { ddnsto_flow_error E_STORAGE '华硕受保护存储不可用' '请检查 /jffs 挂载，不要放宽目录权限'; exit 12; }
        DDNSTO_FLOW_DIR=$(ddnsto_asus_mktemp "$ASUS_STATE") || exit 12
    else
        DDNSTO_FLOW_DIR=$(mktemp -d "${TMPDIR:-/tmp}/ddnsto-result.XXXXXX") || exit 12
    fi
    flow_child=
    trap 'ddnsto_flow_finish $?' EXIT
    trap 'exit 129' HUP
    trap 'exit 130' INT
    trap 'exit 143' TERM
    ddnsto_flow_note checking
    printf '%s\n' 'DDNSTO：正在检查并安装，请稍候…' >&2
    if type ddnsto_doctor_collect >/dev/null 2>&1; then
        DOCTOR_LOG=$DDNSTO_FLOW_DIR/checks.log
        printf '%s\n' 'DDNSTO：正在自检环境与历史安装问题…' >&2
        if ! ddnsto_doctor_collect > "$DDNSTO_FLOW_DIR/checks.txt" 2>&1; then
            if [ ! -f "$DDNSTO_FLOW_DIR/reason" ]; then
                ddnsto_flow_error E_PREFLIGHT '自检发现阻塞项，尚未执行修复或安装' '请按阻塞项指引处理；如有下方只读检查命令，请执行并提供输出' || :
            fi
            exit 2
        fi
        printf '%s\n' 'DDNSTO：检查通过后将按需修复本客户端服务，期间可能短暂停止 DDNSTO。'
    fi
    ( set -e; ddnsto_ensure_preflight; ddnsto_ensure_execute "$@" ) >/dev/null 2>&1 &
    flow_child=$!
    flow_rc=0; wait "$flow_child" || flow_rc=$?
    flow_child=
    exit "$flow_rc"
}

ddnsto_ensure_execute() {
    if [ "$detected_platform" = asus ]; then ddnsto_asus_ensure; return $?; fi
    if [ "$detected_platform" = synology ]; then ddnsto_synology_ensure; return $?; fi
    ZSETUP_INSTALL_SCOPE=${installer_scope:-system}
    ZSETUP_INSTALL_PREFIX=${installer_prefix:-}
    [ -z "${installer_work_dir:-}" ] || ZSETUP_WORK_DIR=$installer_work_dir
    if [ "${ZSETUP_INSTALLER_MODE:-0}" = 1 ]; then ddnsto_install "$@"
    else bootstrap_and_run "$@"; fi
}

# Linux default workflow: protected installation receipts + data-only identity.
ddnsto_ensure_tty_available() ( : <>/dev/tty ) 2>/dev/null

ddnsto_ensure_authorize() {
    if [ -x /usr/bin/sudo ]; then
        /usr/bin/sudo -n true 2>/dev/null && return 0
        # Only the operating system password prompt is interactive. The
        # existing verified-copy privilege bridge owns the actual root phase.
        if ddnsto_ensure_tty_available && /usr/bin/sudo -v </dev/tty >/dev/tty 2>&1; then return 0; fi
    fi
    ddnsto_flow_error E_PERMISSION '未取得系统服务所需的管理员权限' '请执行 sudo -i 后重新粘贴命令，或请管理员安装'
}

ddnsto_ensure_protected_config() {
    [ -f "$SERVICE_CONFIG" ] && [ ! -L "$SERVICE_CONFIG" ] || return 2
    [ "$("$ZSETUP_BIN" storage "$SERVICE_CONFIG" get system_protected)" = true ] || return 2
    ensure_config_size=$(wc -c < "$SERVICE_CONFIG") || return 2
    [ "$ensure_config_size" -le 16384 ]
}

ddnsto_ensure_linux_account() {
    ddnsto_ensure_protected_config &&
        DDNSTO_EXPECTED_ACCOUNT="$ENSURE_TOKEN" jq -e -s '
        length == 1 and (.[0] | type == "object" and
        (.token | type == "string" and length > 0) and
        .token == env.DDNSTO_EXPECTED_ACCOUNT)' "$SERVICE_CONFIG" >/dev/null 2>&1 || {
        ddnsto_flow_error E_ACCOUNT '现有安装不属于当前账号，或无法确认配置归属' '请使用原账号管理；不会自动换绑或覆盖配置'; return 2;
    }
}

ddnsto_ensure_jq() {
    command -v jq >/dev/null 2>&1 && return 0
    ddnsto_flow_error E_DEPENDENCY '缺少 jq；不会自动安装系统组件' '执行 --action doctor 获取当前系统的安装及验证命令'
    return 2
}

ddnsto_ensure_linux_running() {
    ensure_pid=$(ddnsto_managed_property MainPID) || return 13
    case "$ensure_pid" in ''|0|*[!0-9]*) return 13 ;; esac
    ensure_probe=0
    while [ "$ensure_probe" -lt 3 ]; do
        [ "$(ddnsto_managed_property ActiveState)" = active ] || return 13
        [ "$(ddnsto_managed_property MainPID)" = "$ensure_pid" ] || return 13
        ensure_probe=$((ensure_probe + 1))
        [ "$ensure_probe" = 3 ] || sleep 1
    done
}

ddnsto_ensure_linux() {
    case "$arch" in x86_64|aarch64) ;; *)
        ddnsto_flow_error E_ARCH '此 Linux CPU 架构尚未支持自动安装' '请使用对应平台的手动安装包'; return 2 ;; esac
    [ -d /run/systemd/system ] && command -v systemctl >/dev/null 2>&1 || {
        ddnsto_flow_error E_SERVICE_MANAGER '当前系统没有可用的 systemd 服务管理器' '请使用该平台手动安装方式；不会自动切换 Docker'; return 2;
    }
    installer_layout ddnsto system || return $?
    SERVICE_CONFIG=/etc/ddnsto/ddnsto-config.json
    ensure_current=
    if [ -e "$INSTALLER_PREFIX/.managed" ] || [ -L "$INSTALLER_PREFIX/.managed" ]; then
        ddnsto_managed_owned || {
            [ -z "${BUSINESS_ENV_FAILURE:-}" ] || return 2
            ddnsto_flow_error E_OWNERSHIP '现有安装不完整或不是可管理的安装' '请先检查安装来源和残留事务'; return 2;
        }
        ddnsto_ensure_jq || {
            ddnsto_flow_error E_DEPENDENCY '缺少 jq，不能安全确认账号' '请用系统包管理器安装 jq 后重试'; return 2;
        }
        ddnsto_ensure_linux_account || return $?
        ensure_current=${SERVICE_OLD#versions/}
    elif [ -e "$SERVICE_CONFIG" ] || [ -L "$SERVICE_CONFIG" ]; then
        ddnsto_ensure_jq || {
            ddnsto_flow_error E_DEPENDENCY '缺少 jq，不能安全迁移旧配置' '请用系统包管理器安装 jq 后重试'; return 2;
        }
        SERVICE_APP=ddnsto; SERVICE_NAME=com.linkease.ddnstoshell.service
        SERVICE_UNIT=/etc/systemd/system/$SERVICE_NAME; SERVICE_BACKEND=systemd
        DDNSTO_LEGACY_MIGRATION=1
        ddnsto_legacy_migrate
        return $?
    fi
    ensure_recommended=$(ddnsto_pinned_version standard linux) || return 2
    if [ -n "$ensure_current" ] && command -v ddnsto_linux_current_variant >/dev/null 2>&1 &&
        [ "$(ddnsto_linux_current_variant)" = zig ]; then
        ddnsto_process_product_metadata zig || return 2
        ensure_recommended=$PROCESS_VERSION
        [ "${FORCE_VERSION:-}" != standard ] || {
            ddnsto_error 'E_PRODUCT: Zig to standard migration is not verified'; return 2;
        }
    elif [ -n "$ensure_current" ] && [ "${FORCE_VERSION:-}" = lite ]; then
        ddnsto_error 'E_PRODUCT: standard to Zig migration or downgrade is not permitted'
        return 2
    fi
    ddnsto_ensure_decision "$ensure_current" "$ensure_recommended" || return $?
    if [ -n "$ensure_current" ] && [ "${BUSINESS_CURRENT_ENV:-production}" != "${BUSINESS_ENV:-production}" ]; then
        [ "$ensure_current" = "$(ddnsto_pinned_version standard linux)" ] || {
            ddnsto_flow_error E_ENV_VERSION '环境切换只支持审核版本，不能借切换降级或覆盖历史安装' '请先完成独立版本迁移'; return 2;
        }
        ENSURE_ACTION=update
    fi
    if [ "$ENSURE_ACTION" = start ]; then
        ddnsto_flow_note installed
        ddnsto_flow_note starting
        ( ACTION=start; TOKEN=; ddnsto_managed_write ) || return $?
    else
        ddnsto_flow_note installing
        set -- --env "${BUSINESS_ENV:-production}"
        [ -z "${FORCE_VERSION:-}" ] || set -- "$@" --force-version "$FORCE_VERSION"
        if [ "$ENSURE_ACTION" = install ]; then
            ddnsto_install --action install --token "$ENSURE_TOKEN" "$@" || return $?
        else
            if [ "${SWITCH_ENVIRONMENT:-0}" = 1 ]; then
                ddnsto_install --action update "$@" --switch-environment || return $?
            else
                ddnsto_install --action update "$@" || return $?
            fi
        fi
        ddnsto_flow_note installed
    fi
    ddnsto_ensure_linux_running || return 13
    ddnsto_flow_note started
}

# Called again while holding the shared machine lease, before mutation.
ddnsto_ensure_linux_locked() {
    [ "${DDNSTO_ENSURE_ACTIVE:-0}" = 1 ] || return 0
    if [ "${DDNSTO_LEGACY_MIGRATION:-0}" = 1 ]; then
        ddnsto_legacy_probe
        return $?
    fi
    if [ -n "${SERVICE_OLD:-}" ]; then
        ddnsto_ensure_linux_account || return $?
        if [ "${ACTION:-}" = update ]; then
            ensure_locked_order=$(ddnsto_version_order "${SERVICE_OLD#versions/}" "$(ddnsto_pinned_version standard linux)") || return 2
            [ "$ensure_locked_order" != 1 ] || {
                ddnsto_flow_error E_VERSION '已安装版本在执行期间变为更高版本' '请重新执行同一命令；不会降级'; return 2;
            }
        fi
    elif [ -e "$SERVICE_CONFIG" ] || [ -L "$SERVICE_CONFIG" ]; then
        ddnsto_flow_error E_OWNERSHIP '执行期间出现未归属的配置' '请检查并发安装；不会覆盖'; return 2
    fi
}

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

# Plain Linux fallback: no supervisor, privilege escalation or persistence promise.
ddnsto_process_needed() {
    [ ! -d /run/systemd/system ] || ! command -v systemctl >/dev/null 2>&1
}

ddnsto_process_paths() {
    PROCESS_PREFIX=${HOME:-}/.local/share/ddnsto
    case "${HOME:-}" in /*) ;; *) return 12 ;; esac
    case "$HOME" in *'
'*|*"$(printf '\r')"*) return 12 ;; esac
    process_home=$(CDPATH= cd -P -- "$HOME" && pwd -P) || return 12
    [ "$process_home" != / ] || return 12
    PROCESS_PREFIX=$process_home/.local/share/ddnsto
}

ddnsto_process_error() {
    ddnsto_flow_error "$1" "$2" "请检查 $PROCESS_PREFIX；启动输出在 startup.log，不会接管其他进程" || :
}

ddnsto_process_private() {
    [ -d "$1" ] && [ ! -L "$1" ] &&
        [ "$("$ZSETUP_BIN" storage "$1" get private_directory)" = true ]
}

ddnsto_process_storage() {
    # Check the nearest existing parent before creating ~/.local/share; never
    # follow a writable/foreign/symlink parent or chmod an existing directory.
    process_parent=${PROCESS_PREFIX%/*}
    process_existing=$process_parent
    while [ ! -e "$process_existing" ] && [ ! -L "$process_existing" ]; do
        process_existing=${process_existing%/*}
        [ -n "$process_existing" ] || process_existing=/
    done
    ddnsto_bootstrap_safe_ancestors "$process_existing" || return 12
    (umask 077; mkdir -p "$process_parent") || return 12
    ddnsto_bootstrap_safe_ancestors "$process_parent" || return 12
    [ ! -L "$PROCESS_PREFIX" ] || return 12
    if [ ! -e "$PROCESS_PREFIX" ]; then (umask 077; mkdir "$PROCESS_PREFIX") || return 12; fi
    ddnsto_process_private "$PROCESS_PREFIX" || return 12
    [ "$("$ZSETUP_BIN" storage "$PROCESS_PREFIX" get read_only)" = false ] || return 12
    [ "$("$ZSETUP_BIN" storage "$PROCESS_PREFIX" get noexec)" = false ] || return 12
    # tmpfs/overlay are allowed: files may disappear on reboot/recreation.
    for process_file in receipt config.yaml ddnsto pid startup.log .ddnsto_boot.cfg; do
        [ ! -L "$PROCESS_PREFIX/$process_file" ] || return 12
        [ ! -e "$PROCESS_PREFIX/$process_file" ] || [ -f "$PROCESS_PREFIX/$process_file" ] || return 12
    done
    for process_dir in tmp logs .staging; do
        [ ! -e "$PROCESS_PREFIX/$process_dir" ] && [ ! -L "$PROCESS_PREFIX/$process_dir" ] ||
            ddnsto_process_private "$PROCESS_PREFIX/$process_dir" || return 12
    done
}

ddnsto_process_read() {
    PROCESS_OLD_VERSION=; PROCESS_OLD_ENV=production; PROCESS_OLD_DIGEST=
    if [ ! -f "$PROCESS_PREFIX/receipt" ]; then
        [ ! -e "$PROCESS_PREFIX/config.yaml" ] && [ ! -e "$PROCESS_PREFIX/ddnsto" ] &&
            [ ! -e "$PROCESS_PREFIX/pid" ] || return 2
        return 0
    fi
    installer_file_size "$PROCESS_PREFIX/receipt" || return 2
    [ "$INSTALLER_FILE_SIZE" -le 1024 ] || return 2
    { IFS= read -r process_owner; IFS= read -r PROCESS_OLD_VERSION
      IFS= read -r PROCESS_OLD_DIGEST; IFS= read -r process_arch
      IFS= read -r PROCESS_OLD_ENV; } < "$PROCESS_PREFIX/receipt" || return 2
    [ "$process_owner" = ddnsto-process-v1 ] && [ "$process_arch" = "$arch" ] || return 2
    ddnsto_version_parts "$PROCESS_OLD_VERSION" >/dev/null || return 2
    case "$PROCESS_OLD_ENV" in production|test) ;; *) return 2 ;; esac
    [ -x "$PROCESS_PREFIX/ddnsto" ] || return 2
    installer_file_size "$PROCESS_PREFIX/config.yaml" || return 2
    [ "$INSTALLER_FILE_SIZE" -le 32768 ] || return 2
    IFS= read -r process_token_line < "$PROCESS_PREFIX/config.yaml" || return 2
}

# PID + kernel start ticks + exact executable: never signal a recycled PID.
ddnsto_process_ticks() (
    IFS= read -r process_stat < "/proc/$1/stat" || exit 1
    process_stat=${process_stat##*) }
    set -f; set -- $process_stat
    [ "$#" -ge 20 ] && [ "$1" != Z ] || exit 1
    shift 19; printf '%s\n' "$1"
)

ddnsto_process_running() {
    [ -f "$PROCESS_PREFIX/pid" ] && [ ! -L "$PROCESS_PREFIX/pid" ] || return 1
    IFS=' ' read -r process_pid process_birth < "$PROCESS_PREFIX/pid" || return 1
    case "$process_pid:$process_birth" in *[!0-9:]*|:*|*:) return 1 ;; esac
    [ "$process_pid" -gt 1 ] || return 1
    [ "$(readlink "/proc/$process_pid/exe" 2>/dev/null)" = "$PROCESS_PREFIX/ddnsto" ] || return 1
    [ "$(ddnsto_process_ticks "$process_pid" 2>/dev/null)" = "$process_birth" ]
}

ddnsto_process_stop() {
    ddnsto_process_running || return 0
    kill -TERM "$process_pid" || return 13
    process_wait=0
    while ddnsto_process_running; do
        process_wait=$((process_wait + 1)); [ "$process_wait" -lt 50 ] || return 13
        sleep .1
    done
}

ddnsto_process_start() {
    if ! ddnsto_process_running; then
        process_assignment=$(ddnsto_business_assignment "$BUSINESS_ENV") || return 2
        (
            trap '' HUP
            TMPDIR=$PROCESS_PREFIX/tmp
            DDNSTO_TEST_SERVER_ASSIGNMENT_JSON=$process_assignment
            export TMPDIR DDNSTO_TEST_SERVER_ASSIGNMENT_JSON
            # Detach from terminal/process-group cleanup when the base system
            # provides setsid; minimal systems still inherit ignored SIGHUP.
            if command -v setsid >/dev/null 2>&1; then
                exec setsid "$PROCESS_PREFIX/ddnsto" --config "$PROCESS_PREFIX/config.yaml"
            fi
            exec "$PROCESS_PREFIX/ddnsto" --config "$PROCESS_PREFIX/config.yaml"
        ) </dev/null > "$PROCESS_PREFIX/startup.log" 2>&1 &
        process_pid=$!
        process_birth=$(ddnsto_process_ticks "$process_pid") || return 13
        printf '%s %s\n' "$process_pid" "$process_birth" > "$PROCESS_PREFIX/pid"
        process_wait=0
        until ddnsto_process_running; do
            kill -0 "$process_pid" 2>/dev/null || return 13
            process_wait=$((process_wait + 1)); [ "$process_wait" -lt 30 ] || return 13
            sleep .1
        done
    fi
    process_wait=0
    while [ "$process_wait" -lt 3 ]; do
        sleep 1
        ddnsto_process_running || return 13
        process_wait=$((process_wait + 1))
    done
}

ddnsto_process_entry() (
    ddnsto_process_paths || { ddnsto_process_error E_HOME '用户主目录不存在或无效，无法安装后台进程'; exit 12; }
    case "$arch" in x86_64|aarch64) ;; *) ddnsto_process_error E_ARCH "Linux 二进制尚不支持架构 $arch"; exit 2 ;; esac
    [ -z "${installer_prefix:-}${installer_work_dir:-}" ] || {
        ddnsto_process_error E_OPTIONS '后台进程模式使用 ~/.local/share/ddnsto，不支持自定义安装路径'; exit 2;
    }
    case "$ACTION" in ensure|install|update|status|start|stop|restart|repair) ;;
        *) ddnsto_process_error E_ACTION '后台进程模式不支持此动作'; exit 2 ;; esac
    case "${TOKEN:-}" in *[!a-zA-Z0-9_-]*) ddnsto_process_error E_TOKEN 'Token 格式不正确'; exit 2 ;; esac
    case "$ACTION" in ensure|install) [ -n "${TOKEN:-}" ] || { ddnsto_process_error E_TOKEN '缺少账号 Token'; exit 2; } ;; esac
    ddnsto_process_storage || { ddnsto_process_error E_STORAGE '进程目录不安全、只读或不可执行'; exit 12; }
    umask 077
    INSTALLER_WORK_ROOT=$PROCESS_PREFIX/.staging
    installer_transaction_begin || { ddnsto_process_error E_LOCK '安装锁或工作目录不可用，请检查是否仍有安装进行中'; exit 12; }
    ddnsto_process_read || { ddnsto_process_error E_OWNERSHIP '现有安装记录或配置不属于此进程安装器，未覆盖'; exit 2; }
    if [ -n "$PROCESS_OLD_VERSION" ]; then
        [ -z "${TOKEN:-}" ] || [ "$process_token_line" = "userToken: '$TOKEN'" ] || {
            ddnsto_process_error E_ACCOUNT '已安装账号与提供的 Token 不一致，未换绑'; exit 2;
        }
        ddnsto_business_match "$PROCESS_OLD_ENV" || exit 2
        if [ "$BUSINESS_ENV" != "$PROCESS_OLD_ENV" ]; then
            case "$ACTION" in ensure|install|update) ;;
                *) ddnsto_process_error E_ENV_SWITCH '切换环境请使用安装或更新动作及 --switch-environment'; exit 2 ;;
            esac
        fi
    fi
    if [ "$ACTION" = status ]; then
        if ddnsto_process_running; then printf 'local_service=running cloud_status=unverified mode=process\n'
        else printf 'local_service=stopped cloud_status=unverified mode=process\n'; fi
        exit 0
    fi
    if [ "$ACTION" = ensure ] || [ "$ACTION" = install ] || [ "$ACTION" = update ]; then
        ddnsto_process_install || exit $?
    else
        [ -n "$PROCESS_OLD_VERSION" ] || { ddnsto_process_error E_NOT_INSTALLED '尚未安装后台进程'; exit 2; }
    fi
    case "$ACTION" in stop|restart)
        ddnsto_process_stop || { ddnsto_process_error E_STOP '进程未能停止，请检查进程状态'; exit 13; } ;;
    esac
    [ "$ACTION" != stop ] || exit 0
    ddnsto_flow_note installed
    ddnsto_flow_note starting
    ddnsto_process_start || { ddnsto_process_error E_START '客户端未能稳定启动，请检查 startup.log 中的运行错误'; exit 13; }
    PROCESS_CHANGED=0
    installer_transaction_finish || exit $?
    ddnsto_flow_note started
    [ -z "${DDNSTO_FLOW_DIR:-}" ] || printf '%s\n' '后台进程模式：文件位于 ~/.local/share/ddnsto；不提供开机自启或崩溃重启，系统重启或容器重建后请重新运行安装命令。' > "$DDNSTO_FLOW_DIR/notice"
    printf 'DDNSTO：后台进程已启动；目录 %s；不保证重启后恢复。\n' "$PROCESS_PREFIX"
)

# Product choice for the Linux user process adapter only. No package managers
# or systemd installs use this fallback. Mutable raw URLs remain digest/size
# pinned: a CDN update requires reviewed product metadata, never blind execution.
ddnsto_process_product_budget() {
    PROCESS_RESERVE=8388608
    [ "$PROCESS_VARIANT" != zig ] || PROCESS_RESERVE=1048576
    process_budget_sum=$((PROCESS_DOWNLOAD_BYTES + PROCESS_EXPANDED_BYTES + process_backup_bytes + 262144))
    PROCESS_REQUIRED_BYTES=$((process_budget_sum + (process_budget_sum + 9) / 10 + PROCESS_RESERVE))
}

ddnsto_process_product_plan() {
    ddnsto_process_product_metadata standard || return $?
    process_backup_bytes=0
    if [ -f "$PROCESS_PREFIX/ddnsto" ]; then
        installer_file_size "$PROCESS_PREFIX/ddnsto" || return 11
        [ "$INSTALLER_FILE_SIZE" -le 134217728 ] || return 11
        process_backup_bytes=$INSTALLER_FILE_SIZE
    fi
    ddnsto_process_product_budget
    process_available=$("$ZSETUP_BIN" storage "$PROCESS_PREFIX" get available_bytes) || return 12
    case "$process_available" in ''|*[!0-9]*)
        ddnsto_process_error E_STORAGE '无法确认客户端目录可用空间'; return 12 ;;
    esac
    if [ "${FORCE_VERSION:-}" = lite ] || [ "$process_available" -lt "$PROCESS_REQUIRED_BYTES" ]; then
        if [ "${FORCE_VERSION:-}" = standard ]; then
            ddnsto_process_error E_SPACE '空间不足以安装明确指定的 standard，不自动替换'; return 12
        fi
        if [ "${BUSINESS_ENV:-production}" != production ] || [ "${SWITCH_ENVIRONMENT:-0}" = 1 ]; then
            ddnsto_process_error E_SPACE 'standard 空间不足；Zig 尚未验证测试环境切换能力，未替换客户端'; return 12
        fi
        ddnsto_process_product_metadata zig || return $?
        if [ -n "${PROCESS_OLD_VERSION:-}" ]; then
            process_order=$(ddnsto_version_order "$PROCESS_OLD_VERSION" "$PROCESS_VERSION") || return 11
            [ "$process_order" != 1 ] || {
                ddnsto_process_error E_SPACE 'standard 空间不足，已发布 Zig 版本低于当前安装；不会自动降级'; return 12;
            }
            if [ "$process_order" = 0 ] && [ "${PROCESS_OLD_DIGEST:-}" = "$PROCESS_DIGEST" ] &&
                [ "${PROCESS_OLD_ENV:-production}" = "${BUSINESS_ENV:-production}" ]; then
                # Already-installed verified product: starting it is not a new
                # download/backup transaction, even when free space is now low.
                PROCESS_REQUIRED_BYTES=0
                printf '%s\n' 'DDNSTO：保留当前 Zig 客户端，无需重新下载。' >&2
                return 0
            fi
        fi
        ddnsto_process_product_budget
    fi
    if [ "$process_available" -lt "$PROCESS_REQUIRED_BYTES" ]; then
        ddnsto_process_error E_SPACE "客户端目录需要 $PROCESS_REQUIRED_BYTES 字节，可用 $process_available 字节"; return 12
    fi
    printf 'DDNSTO：选择 %s %s；空间预算 %s 字节，可用 %s 字节。\n' \
        "$PROCESS_VARIANT" "$PROCESS_VERSION" "$PROCESS_REQUIRED_BYTES" "$process_available" >&2
}

ddnsto_process_product_policy() {
    INSTALLER_REMOTE_APP=ddnsto
    INSTALLER_DOWNLOAD_BYTES=0; INSTALLER_EXPANDED_BYTES=0; INSTALLER_FILE_COUNT=0
    INSTALLER_RESERVE=$PROCESS_RESERVE
    INSTALLER_MAX_DOWNLOAD=$PROCESS_DOWNLOAD_BYTES
    INSTALLER_MAX_EXPANDED=$PROCESS_EXPANDED_BYTES
    INSTALLER_MAX_FILES=1
    INSTALLER_REQUIRED_BYTES=$PROCESS_REQUIRED_BYTES
}

# Reuse the native verified, bounded download/extraction and transaction owner.
ddnsto_process_fetch() {
    INSTALLER_REMOTE_APP=ddnsto
    process_output="$transaction_dir/package.tar.gz"
    [ "$PROCESS_VARIANT" != zig ] || process_output="$transaction_dir/ddnsto"
    installer_download "$PROCESS_PRODUCT_PATH" "$process_output" "$PROCESS_DIGEST" 0 "$PROCESS_DOWNLOAD_BYTES" || {
        ddnsto_process_error E_DOWNLOAD '客户端包下载或 SHA-256 校验失败，未更改运行中的客户端'; return 11;
    }
    if [ "$PROCESS_VARIANT" != zig ]; then
        installer_extract_member "$transaction_dir/ddnsto" tar -xOzf "$transaction_dir/package.tar.gz" \
        "ddnsto-standard-$PROCESS_VERSION/ddnsto.$arch" || {
        ddnsto_process_error E_EXTRACT '无法解出对应架构客户端，请检查空间和 tar 工具'; return 11;
    }
    fi
    chmod 0700 "$transaction_dir/ddnsto" || return 12
    process_version=$("$transaction_dir/ddnsto" -v 2>/dev/null) || {
        ddnsto_process_error E_BINARY '已校验的客户端无法运行，可能是内核、ABI 或执行权限不兼容'; return 13;
    }
    [ "$process_version" = "$PROCESS_VERSION" ] || { ddnsto_process_error E_VERSION '客户端实际版本与推荐版本不一致'; return 11; }
    ddnsto_linux_environment_capability "$transaction_dir/ddnsto"
}

ddnsto_process_rollback() {
    [ "${PROCESS_CHANGED:-0}" = 1 ] && [ -n "$PROCESS_OLD_VERSION" ] || return 0
    ddnsto_process_stop || return 13
    cp -p "$transaction_dir/old-ddnsto" "$PROCESS_PREFIX/ddnsto" || return 12
    cp -p "$transaction_dir/old-receipt" "$PROCESS_PREFIX/receipt" || return 12
    BUSINESS_ENV=$PROCESS_OLD_ENV
    [ "$PROCESS_WAS_RUNNING" = 0 ] || ddnsto_process_start || return 13
    PROCESS_CHANGED=0
}

ddnsto_process_install() {
    PROCESS_VERSION=$(ddnsto_pinned_version standard linux) || return 2
    PROCESS_DIGEST=$(ddnsto_pinned_sha "linux-binary/ddnsto-standard-$PROCESS_VERSION.tar.gz") || return 11
    [ "$ACTION" != update ] || [ -n "$PROCESS_OLD_VERSION" ] || {
        ddnsto_process_error E_NOT_INSTALLED '尚无可升级的后台进程安装'; return 2;
    }
    if [ -n "$PROCESS_OLD_VERSION" ]; then
        process_order=$(ddnsto_version_order "$PROCESS_OLD_VERSION" "$PROCESS_VERSION") || return 2
        [ "$process_order" != 1 ] || { ddnsto_process_error E_VERSION '已安装版本高于推荐版本，不会降级'; return 2; }
        if [ "$process_order" = 0 ]; then
            [ "$PROCESS_DIGEST" = "$PROCESS_OLD_DIGEST" ] || { ddnsto_process_error E_VERSION '相同版本的安装包摘要发生变化'; return 11; }
            [ "$BUSINESS_ENV" != "$PROCESS_OLD_ENV" ] || return 0
        fi
    fi
    ddnsto_process_product_plan || return $?
    if [ "$PROCESS_OLD_VERSION" = "$PROCESS_VERSION" ]; then
        [ "$PROCESS_OLD_DIGEST" = "$PROCESS_DIGEST" ] || {
            ddnsto_process_error E_VERSION '相同版本的客户端摘要发生变化，未替换'; return 11;
        }
        [ "$BUSINESS_ENV" != "$PROCESS_OLD_ENV" ] || return 0
    fi
    ddnsto_process_product_policy || return $?
    PROCESS_CHANGED=0; PROCESS_WAS_RUNNING=0
    INSTALLER_CLEANUP_HOOK=ddnsto_process_rollback
    ddnsto_flow_note installing
    ddnsto_process_fetch || return $?
    mkdir -p "$PROCESS_PREFIX/tmp" "$PROCESS_PREFIX/logs" || return 12
    if [ -n "$PROCESS_OLD_VERSION" ]; then
        cp -p "$PROCESS_PREFIX/ddnsto" "$transaction_dir/old-ddnsto" || return 12
        cp -p "$PROCESS_PREFIX/receipt" "$transaction_dir/old-receipt" || return 12
        if ddnsto_process_running; then PROCESS_WAS_RUNNING=1; fi
        PROCESS_CHANGED=1
        ddnsto_process_stop || return 13
    else
        installer_service_replace "$PROCESS_PREFIX" "'" "''"
        process_config_prefix=$service_replaced
        printf "userToken: '%s'\nbootConfigPath: '%s/.ddnsto_boot.cfg'\nlogPath: '%s/logs'\nhttpAddr: '127.0.0.1:0'\n" \
            "$TOKEN" "$process_config_prefix" "$process_config_prefix" > "$PROCESS_PREFIX/config.yaml" || return 12
        if [ "$PROCESS_VARIANT" = zig ]; then
            # A tunnel-only fallback must not enable the example's WebDAV server.
            printf 'webdav:\n  enabled: false\n' >> "$PROCESS_PREFIX/config.yaml" || return 12
        fi
    fi
    mv "$transaction_dir/ddnsto" "$PROCESS_PREFIX/ddnsto" || return 12
    printf '%s\n' ddnsto-process-v1 "$PROCESS_VERSION" "$PROCESS_DIGEST" "$arch" "$BUSINESS_ENV" > "$transaction_dir/receipt" || return 12
    mv "$transaction_dir/receipt" "$PROCESS_PREFIX/receipt" || return 12
}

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

# Generated from templates/auto-synology.sh.in and platform-releases.json; edit those sources, then run scripts/build-entrypoints.py.
# DSM package-managed default workflow. Never install a generic Linux service.
ddnsto_synopkg() { /usr/syno/bin/synopkg "$@"; }

# Local read-only status must not bootstrap a binary in DSM's noexec /tmp.
ddnsto_synology_status() (
    [ "$(id -u)" = 0 ] || {
        ddnsto_flow_error E_PRIVILEGE '群晖状态检查需要管理员权限' '请 sudo -i 后执行 --action status'; exit 2;
    }
    syno_pkg=/var/packages/ddnsto
    syno_config=$syno_pkg/var/ddnsto-config.json
    if [ ! -e "$syno_pkg/INFO" ]; then
        printf '%s\n' 'local_service=not_installed cloud_status=unverified'
        exit 0
    fi
    command -v jq >/dev/null 2>&1 && ddnsto_synology_check_paths || {
        ddnsto_flow_error E_OWNERSHIP '无法安全检查群晖套件文件' '请检查 jq、套件来源和文件权限'; exit 2;
    }
    syno_status=$(ddnsto_synopkg status ddnsto) || {
        ddnsto_flow_error E_STATUS 'DSM 套件状态查询失败' '请检查套件中心和运行日志' || :; exit 13;
    }
    syno_state=$(printf '%s' "$syno_status" | jq -er '.status') || exit 13
    case "$syno_state" in
        running)
            if ddnsto_synology_running; then
                printf '%s\n' 'local_service=running cloud_status=unverified'
            else
                printf '%s\n' 'local_service=unverified cloud_status=unverified'
                ddnsto_flow_error E_STATUS '套件报告运行但未确认本地进程稳定' '请检查套件日志和 PID 文件' || :; exit 13
            fi ;;
        stopped|stop) printf '%s\n' 'local_service=stopped cloud_status=unverified' ;;
        *) ddnsto_flow_error E_STATUS 'DSM 返回未知套件状态' '请检查套件中心' || :; exit 13 ;;
    esac
)

ddnsto_synology_storage() {
    # DSM /tmp is noexec; /var/tmp can be world-writable without sticky bit.
    # Do not change mounts or weaken the shared cache ownership rules.
    syno_storage=/var/lib/ddnsto-installer
    ddnsto_bootstrap_safe_ancestors /var/lib && ddnsto_bootstrap_private_dir "$syno_storage" || {
        ddnsto_flow_error E_STORAGE '群晖安装器缓存目录不安全或不可写' '请检查 /var/lib/ddnsto-installer 权限'; return 12;
    }
}

ddnsto_synology_preflight() {
    [ "$(id -u)" = 0 ] || { ddnsto_flow_error E_PRIVILEGE '群晖套件安装需要管理员权限' '请使用 sudo -i 后重新执行'; return 2; }
    for tool in jq readlink stat; do
        command -v "$tool" >/dev/null 2>&1 || { ddnsto_flow_error E_DEPENDENCY '缺少群晖配置或进程检查工具' '请检查 DSM 的 jq、stat、readlink'; return 2; }
    done
    [ -x /usr/syno/bin/synopkg ] || { ddnsto_flow_error E_DEPENDENCY '找不到 DSM 套件管理器' '请通过套件中心手动安装'; return 2; }
    ddnsto_synology_select || { ddnsto_flow_error E_PLATFORM '此 DSM 版本或架构尚未支持自动安装' '请使用匹配机型的手动套件'; return 2; }
    [ "$major" = 7 ] || { ddnsto_flow_error E_PLATFORM 'DSM 6 暂仅支持手动安装' '请使用套件中心手动安装'; return 2; }
    syno_pkg=/var/packages/ddnsto
    syno_config=$syno_pkg/var/ddnsto-config.json
    ddnsto_synology_storage
}

ddnsto_synology_check_paths() {
    # DSM owns target/var symlinks. Resolve and check their actual ancestors;
    # package data may be owned by the dedicated service user, never strangers.
    syno_uid=$(id -u ddnsto) || return 2
    for path in "$syno_pkg/INFO" "$syno_pkg/target/bin/ddnsto" "$syno_config"; do
        [ -f "$path" ] || return 2
        resolved=$(readlink -f "$path") || return 2
        while [ "$resolved" != / ]; do
            owner=$(stat -c %u "$resolved") || return 2
            mode=$(stat -c %a "$resolved") || return 2
            case "$owner" in 0|"$syno_uid") ;; *) return 2 ;; esac
            [ "$((0$mode & 0022))" = 0 ] || return 2
            resolved=${resolved%/*}; [ -n "$resolved" ] || resolved=/
        done
    done
}

ddnsto_synology_account() {
    ddnsto_synology_check_paths || { ddnsto_flow_error E_OWNERSHIP '群晖套件文件缺失或权限不安全' '请核对套件来源与配置权限，不要强制覆盖'; return 2; }
    # Token comes via stdin, never jq argv or diagnostic output.
    printf '%s' "$TOKEN" | jq -Rse --slurpfile config "$syno_config" '
        . as $expected | ($config | length == 1) and
        ($config[0] | type == "object" and (.token == $expected) and
        (.routeridx | type == "number" and . >= 0 and . <= 99 and floor == .))
    ' >/dev/null 2>&1 || {
        ddnsto_flow_error E_ACCOUNT '套件账号不匹配或设备编号无法安全确认' '请使用原账号检查套件设置，不会自动换绑'; return 2;
    }
}

ddnsto_synology_version() {
    syno_version=$(ddnsto_synopkg version ddnsto) || return 2
    case "$syno_version" in *-*) ;; *) return 2 ;; esac
    syno_release=${syno_version%-*}; syno_revision=${syno_version##*-}
    ddnsto_version_parts "$syno_release" >/dev/null || return 2
    case "$syno_revision" in ''|*[!0-9]*|0*) return 2 ;; esac
    [ "${#syno_revision}" -le 6 ]
}

ddnsto_synology_fetch() (
    ddnsto_synology_storage || exit $?
    WORK_ROOT="$syno_storage/native"
    ACTIVE_ZSETUP=$(bootstrap_zsetup_path) || { ddnsto_flow_error E_BOOTSTRAP 'zsetup 下载或校验失败' '请检查 HTTPS 下载和缓存权限'; exit 2; }
    ddnsto_synology_select || exit 2
    "$ACTIVE_ZSETUP" download -o "$1" --sha256 "$digest" --max-bytes 33554432 --min-free-bytes 8388608 \
        "https://fw.koolcenter.com/binary/ddnsto/$relative" \
        "https://fw.d4ctech.com/binary/ddnsto/$relative" \
        --fallback-url "https://fw20.koolcenter.com/binary/ddnsto/$relative"
)

ddnsto_synology_running() {
    binary=$(readlink -f "$syno_pkg/target/bin/ddnsto") || return 13
    pid=$(cat "$syno_pkg/var/ddnsto.pid") || return 13
    case "$pid" in ''|*[!0-9]*) return 13 ;; esac
    [ "$pid" -gt 1 ] || return 13
    for probe in 1 2 3; do
        ddnsto_synopkg status ddnsto | jq -e '.status == "running"' >/dev/null || return 13
        kill -0 "$pid" 2>/dev/null && [ "$(readlink "/proc/$pid/exe")" = "$binary" ] || return 13
        [ "$(cat "$syno_pkg/var/ddnsto.pid")" = "$pid" ] || return 13
        [ "$probe" = 3 ] || sleep 1
    done
}

ddnsto_synology_ensure_locked() (
    umask 077
    ddnsto_synology_preflight || exit $?
    case "$TOKEN" in ''|*[!a-zA-Z0-9_-]*) ddnsto_flow_error E_TOKEN 'Token 格式不适用于群晖套件' '请从控制台重新复制'; exit 2 ;; esac
    need_install=1; existing=0
    if [ -e "$syno_pkg/INFO" ]; then
        existing=1
        ddnsto_synology_account || exit $?
        ddnsto_synology_version || { ddnsto_flow_error E_VERSION '无法识别当前套件版本' '请检查套件中心，不会强制覆盖'; exit 2; }
        order=$(ddnsto_version_order "$syno_release" 4.2.9) || exit 2
        if [ "$order" = 1 ] || { [ "$order" = 0 ] && [ "$syno_revision" -ge 7 ]; }; then need_install=0; fi
    elif [ -e "$syno_config" ] || [ -e "$syno_pkg/target" ] || [ -L "$syno_pkg/target" ]; then
        ddnsto_flow_error E_OWNERSHIP '发现未登记的群晖套件残留' '请在套件中心检查，不会覆盖原配置'; exit 2
    else
        ddnsto_synology_fresh_preflight || exit $?
    fi
    if [ "$need_install" = 1 ]; then
        syno_work=$(mktemp -d "$syno_storage/package.XXXXXX") || exit 12
        # Keep private backup and package for recovery; never auto-uninstall.
        [ "$existing" = 0 ] || cp -p "$syno_config" "$syno_work/config.before.json" || exit 12
        ddnsto_synology_fetch "$syno_work/package.spk" || {
            ddnsto_flow_error E_DOWNLOAD '群晖套件下载或校验失败，尚未修改套件' '请检查下载连通性后重试'; exit 11;
        }
        if [ "$existing" = 1 ]; then
            ddnsto_synology_account || exit $?
            cmp -s "$syno_config" "$syno_work/config.before.json" || { ddnsto_flow_error E_CONFIG '下载期间配置已改变' '请重新执行，不会覆盖修改'; exit 2; }
            ddnsto_synology_version || exit 2
            order=$(ddnsto_version_order "$syno_release" 4.2.9) || exit 2
            [ "$order" != 1 ] && { [ "$order" != 0 ] || [ "$syno_revision" -le 7 ]; } || {
                ddnsto_flow_error E_VERSION '下载期间已安装版本变更' '请重新执行，不会降级'; exit 2;
            }
        fi
        ddnsto_flow_note installing
        if [ "$existing" = 0 ]; then
            ddnsto_synology_fresh_install "$syno_work/package.spk" || exit $?
        else
            ddnsto_synopkg install "$syno_work/package.spk" >/dev/null 2>&1 || {
            ddnsto_flow_error E_PACKAGE 'DSM 套件安装失败，未自动卸载或删除配置' "请检查套件中心；私有备份目录：$syno_work"; exit 11;
            }
        fi
        ddnsto_synology_version && [ "$syno_version" = 4.2.9-7 ] || {
            ddnsto_flow_error E_PACKAGE '套件版本未达到预期' '请检查套件中心安装记录'; exit 11;
        }
        if [ "$existing" = 1 ]; then
            cmp -s "$syno_config" "$syno_work/config.before.json" || {
                ddnsto_flow_error E_CONFIG '升级后配置与备份不一致' "停止自动操作，请检查私有备份：$syno_work"; exit 12;
            }
        fi
    fi
    ddnsto_synology_account || exit $?
    ddnsto_flow_note installed
    ddnsto_flow_note starting
    ddnsto_synopkg start ddnsto >/dev/null 2>&1 && ddnsto_synology_running || {
        ddnsto_flow_error E_START '套件已安装，但未确认稳定启动' '请检查套件中心和套件运行日志，配置已保留'; exit 13;
    }
    ddnsto_flow_note started
)

ddnsto_synology_ensure() { ddnsto_machine_locked ddnsto_synology_ensure_locked; }

# DSM's Package Center API carries wizard values; synopkg drops shell env.
ddnsto_synowebapi() { /usr/syno/bin/synowebapi --exec "$@"; }

ddnsto_synology_absent_paths() {
    for path do
        if [ -e "$path" ] || [ -L "$path" ]; then
            ddnsto_flow_error E_OWNERSHIP '发现群晖套件或历史配置残留，未执行新装' '请检查套件中心和原配置，不会自动删除或换绑'; return 2
        fi
    done
}

ddnsto_synology_fresh_check() {
    ddnsto_synology_absent_paths "$syno_pkg" /volume*/@appdata/ddnsto \
        /volume*/@appstore/ddnsto /tmp/.ddnsto/ddnsto-config.json
}

ddnsto_synology_fresh_preflight() {
    [ -x /usr/syno/bin/synowebapi ] || {
        ddnsto_flow_error E_DEPENDENCY 'DSM 缺少套件中心本机安装接口' '请通过套件中心手动安装 SPK'; return 2;
    }
    syno_check=$(ddnsto_synowebapi api=SYNO.Core.Package.Installation method=check version=1 'id="ddnsto"' 2>/dev/null) &&
    syno_volume=$(printf '%s' "$syno_check" | jq -er '
        select(.success == true and .data.is_occupied == false) |
        .data | .volume_path as $v | select(.volume_list | any(.mount_point == $v)) |
        $v | select(type == "string")
    ' 2>/dev/null) || {
        ddnsto_flow_error E_STORAGE 'DSM 无法确认可用的默认套件安装卷，或安装器正忙' '请在套件中心设置默认安装卷，等待其他安装完成后重试'; return 2;
    }
    # DSM jq 1.5 may be compiled without regex support.
    case "$syno_volume" in
        /volume*) volume_number=${syno_volume#/volume} ;;
        *) volume_number=invalid ;;
    esac
    case "$volume_number" in ''|*[!0-9]*)
        ddnsto_flow_error E_STORAGE 'DSM 返回的默认安装卷路径不受支持' '请通过套件中心手动安装'; return 2 ;;
    esac
    ddnsto_bootstrap_safe_ancestors "$syno_volume" || {
        ddnsto_flow_error E_STORAGE '群晖安装卷权限不安全' '请检查默认安装卷权限'; return 2;
    }
    ddnsto_synology_fresh_check
}

ddnsto_synology_fresh_install() (
    ddnsto_synology_fresh_check || exit $?
    # JSON string containing a JSON object: same encoding as DSM Package Center.
    # No shared temporary token file. Native CLI requires argv; suppress its
    # argument-echoing stderr and never copy its raw reply into diagnostics.
    extra=$(printf '%s' "$TOKEN" | jq -Rsc '{wizard_ddnsto_token:.,wizard_ddnsto_idx:"0"}|tojson') || exit 2
    package_path=$(printf '%s' "$1" | jq -Rsc .) || exit 2
    result=$(ddnsto_synowebapi api=SYNO.Core.Package.Installation method=install version=1 \
        "path=$package_path" "volume_path=\"$syno_volume\"" "extra_values=$extra" \
        check_codesign=false force=false installrunpackage=false 2>/dev/null) || {
        ddnsto_flow_error E_PACKAGE 'DSM 本机安装接口执行失败' '请检查套件中心安装记录；不会自动卸载或强制重装'; exit 11;
    }
    unset extra
    # Accept only this SHA-verified third-party SPK, as in Package Center's
    # third-party confirmation. Never change global trust settings or force.
    printf '%s' "$result" | jq -e '.success == true and (.data.has_fail != true)' >/dev/null 2>&1 || {
        code=$(printf '%s' "$result" | jq -r '.error.code | select(type == "number" and floor == .)' 2>/dev/null) || code=
        case "$code" in ''|*[!0-9]*) code=unknown ;; esac
        ddnsto_flow_error E_PACKAGE "DSM 套件安装被拒绝（接口错误码 $code）" '请检查套件中心安装记录；不会自动卸载或强制重装'; exit 11;
    }
)

# Generated from templates/asus-platform.sh.in and platform-releases.json; edit those sources, then run scripts/build-entrypoints.py.
# Pure channel selection. Inputs are firmware facts, never executable settings.
# Caller must first establish ASUS firmware + an existing software center.
# Keep CPU selection separate: each modern archive contains two binaries.
ddnsto_asus_channel() (
    model=$1 kernel=$2 architecture=$3 source=$4
    model_channel= source_channel=
    case "$kernel" in ''|*[!a-zA-Z0-9._+-]*) return 2 ;; esac
    release=${kernel%%-*}; release=${release%%+*}
    case "$release" in ''|*[!0-9.]*|.*|*.|*..*) return 2 ;; esac
    # Validate every numeric component, without arithmetic on untrusted input.
    IFS=.; set -- $release; unset IFS
    [ "$#" -ge 3 ] || return 2
    for component do
        case "$component" in 0|[1-9]*) ;; *) return 2 ;; esac
    done
    case "$architecture" in armv7l|aarch64) ;; *) return 2 ;; esac
    case "$model" in
        TX-AX6000|TUF-AX4200Q|RT-AX57_Go|GS7|ZenWiFi_BT8P|GS7_Air|GS-BE7200X)
            model_channel=mtksoft ;;
        ZenWiFi_BD4) model_channel=ipq32soft ;;
        TUF_6500) model_channel=ipq64soft ;;
        RT-AX89X) model_channel=qcasoft ;;
    esac
    # Only use a source as a classification hint. It is never a download URL.
    # Do not guess HND from ARM64 or an unfamiliar model alone.
    case "${source%/}" in
        '') ;;
        https://rogsoft.ddnsto.com) source_channel=rogsoft ;;
        https://armsoft.ddnsto.com) source_channel=armsoft ;;
        https://mtksoft.ddnsto.com) source_channel=mtksoft ;;
        https://ipq32soft.ddnsto.com) source_channel=ipq32soft ;;
        https://ipq64soft.ddnsto.com) source_channel=ipq64soft ;;
        https://qcasoft.ddnsto.com) source_channel=qcasoft ;;
        *) return 2 ;;
    esac
    if [ -n "$model_channel" ] && [ -n "$source_channel" ]; then
        [ "$model_channel" = "$source_channel" ] || return 2
    fi
    channel=${model_channel:-$source_channel}
    case "$kernel" in
        2.6.*)
            [ "$architecture" = armv7l ] || return 2
            [ -z "$channel" ] || [ "$channel" = armsoft ] || return 2
            channel=armsoft ;;
        4.[1-9]*|5.*|6.*)
            [ -n "$channel" ] && [ "$channel" != armsoft ] || return 2 ;;
        *) return 2 ;;
    esac
    printf '%s\n' "$channel"
)

# Reviewed CDN bytes on 2026-12-09. These URLs are mutable, so a changed
# package must fail verification until a new installer reviews its pin.
# Output: URL, plugin version, .valid marker, byte size, SHA-256.
ddnsto_asus_version() {
    case "$1" in
        armsoft) printf '%s\n' 4.2.8 ;;
        rogsoft|mtksoft|ipq32soft|ipq64soft|qcasoft) printf '%s\n' 4.2.9 ;;
        *) return 2 ;;
    esac
}

ddnsto_asus_package() (
    case "$1" in
        rogsoft) marker=hnd size=8220440 sha=15de1f64831d0344ea0892263fd06538119d60cbcde6caa95c900e3abf410a60 ;;
        armsoft) marker=arm384 size=3430887 sha=8e0ff71269b8ba8674427896310d99309d97eae92b007d97cb968eb1d880664d ;;
        mtksoft) marker=mtk size=8220447 sha=68ae50a4edfdbb27a75def66b59f98117e31b50999341e7b94c2c3df2ed1f21c ;;
        ipq32soft) marker=ipq32 size=8220443 sha=505f6ffe1bbac0c6dea80b1bea6b4acee0bb2a23d64dbc621924824d1d42e458 ;;
        ipq64soft) marker=ipq64 size=8220443 sha=23a281c9e84a393d3c2480f8fe471ab9e5febaeff68a2cf2098be4d770e5c478 ;;
        qcasoft) marker=qca size=8220447 sha=58fe6304b891de40ce684230db90ff8eff0238ea0d518f250306166d8653d418 ;;
        *) return 2 ;;
    esac
    version=$(ddnsto_asus_version "$1") || return 2
    printf '%s\n' "https://asusgo.koolcenter.com/$1/ddnsto/ddnsto.tar.gz" "$version" "$marker" "$size" "$sha"
)

# Source-only ASUS storage helpers. No environment-selected trust roots.
# Caller must supply a trusted shell/PATH and establish ASUS firmware identity.
# Public predicates return 0 on success, nonzero on refusal/error. Only uid,
# fields, hash and mktemp print results; storage sets ASUS_STATE in the caller.
# Checks are not protection against concurrent root writers or mount changes:
# callers must serialize transactions. This does not secure legacy /koolshare.
_ddnsto_asus_status() { cat /proc/self/status; }

# Print effective UID, or fail without output on malformed/duplicate records.
ddnsto_asus_uid() (
    status=$(_ddnsto_asus_status) || return 1
    printf '%s\n' "$status" | LC_ALL=C awk '
        $1 == "Uid:" {
            count++
            if (NF != 5) bad=1
            for (i=2; i<=5; i++) if ($i !~ /^[0-9]+$/) bad=1
            uid=$3
        }
        END { if (count != 1 || bad) exit 1; print uid }
    '
)

ddnsto_asus_has() { [ "$#" = 1 ] && type "$1" >/dev/null 2>&1; }

_ddnsto_asus_ls() { LC_ALL=C ls -nd "$1"; }

# Internal output adds the file type as a fourth field.
# Restrict names and reject ACL/extra-line output, never eval it.
_ddnsto_asus_metadata() (
    [ "$#" = 1 ] || return 1
    case "$1" in /*) ;; *) return 1 ;; esac
    case "$1" in *[!a-zA-Z0-9_./-]*|*/|*//*|*/../*|*/..|*/./*|*/.) return 1 ;; esac
    listing=$(_ddnsto_asus_ls "$1") || return 1
    printf '%s\n' "$listing" | LC_ALL=C awk '
        NR == 1 && NF == 9 &&
        $1 ~ /^[-d][r-][w-][xsS-][r-][w-][xsS-][r-][w-][xtT-]$/ &&
        $2 ~ /^[1-9][0-9]*$/ && $3 ~ /^[0-9]+$/ &&
        $4 ~ /^[0-9]+$/ && $5 ~ /^[0-9]+$/ {
            mode=0
            for (i=2; i<=10; i++) {
                c=substr($1,i,1)
                mode=mode*2 + (c != "-" && c != "S" && c != "T")
            }
            if (substr($1,4,1) ~ /[sS]/) mode+=2048
            if (substr($1,7,1) ~ /[sS]/) mode+=1024
            if (substr($1,10,1) ~ /[tT]/) mode+=512
            value=sprintf("%s %o %s %s", $3, mode, $2, substr($1,1,1)); ok=1
        }
        END { if (NR != 1 || !ok) exit 1; print value }
    '
)

# Equivalent to stat -c "%u %a %h" for supported unambiguous paths.
ddnsto_asus_fields() (
    fields=$(_ddnsto_asus_metadata "$@") || return 1
    set -- $fields
    printf '%s %s %s\n' "$1" "$2" "$3"
)

_ddnsto_asus_mounts() { cat /proc/mounts; }
_ddnsto_asus_mkdir() { mkdir -m 700 "$1"; }

# Bounded ASUS compatibility exception: a live mount cannot be renamed or
# unlinked by writers of /. Never extend this to ordinary writable ancestors.
# Trust kernel /proc/mounts, not user-selected paths or source-device symlinks.
# Approve local block ext2/3/4, MTD jffs2, and UBI ubifs sources only. These
# records do not prove backing-media durability or protect against privileged
# mount attackers; six-channel device acceptance remains a separate check.
ddnsto_asus_anchor() (
    [ "$(ddnsto_asus_uid)" = 0 ] || return 1
    mounts=$(_ddnsto_asus_mounts) || return 1
    printf '%s\n' "$mounts" | LC_ALL=C awk '
        function approved_source(source, fs) {
            if (fs == "ext2" || fs == "ext3" || fs == "ext4")
                return source ~ /^\/dev\/[a-zA-Z0-9_-]+(\/[a-zA-Z0-9_-]+)*$/
            if (fs == "jffs2")
                return source ~ /^\/dev\/mtdblock([0-9]+|\/[0-9]+)$/
            if (fs == "ubifs")
                return source ~ /^\/dev\/ubi[0-9]+_[0-9]+$/ ||
                       source ~ /^ubi[0-9]+:[a-zA-Z0-9_][a-zA-Z0-9_.-]*$/
            return 0
        }
        $2 == "/jffs" {
            count++
            if (NF != 6 || !approved_source($1,$3)) bad=1
            n=split($4,opts,","); rw=0
            for (i=1;i<=n;i++) {
                if (opts[i] == "rw") rw++
                if (opts[i] == "ro" || opts[i] == "noexec" || opts[i] == "bind" || opts[i] == "rbind") bad=1
            }
            if (rw != 1) bad=1
        }
        index($2,"/jffs/") == 1 { bad=1 }
        END { if (count != 1 || bad) exit 1 }
    ' || return 1
    fields=$(_ddnsto_asus_metadata /jffs) || return 1
    set -- $fields
    [ "$1" = 0 ] && [ "$4" = d ] || return 1
    case "$2" in 700|750|755) ;; *) return 1 ;; esac
)

# Initialize only our own directory; never repair modes of existing objects.
# On failure ASUS_STATE is empty, even if inherited from the environment.
ddnsto_asus_storage() {
    ASUS_STATE=
    ddnsto_asus_anchor || return 1
    if ! _ddnsto_asus_metadata /jffs/.ddnsto-installer >/dev/null 2>&1; then
        (umask 077; _ddnsto_asus_mkdir /jffs/.ddnsto-installer) || return 1
    fi
    _ddnsto_asus_private_existing /jffs/.ddnsto-installer || return 1
    ASUS_STATE=/jffs/.ddnsto-installer
}

_ddnsto_asus_private_existing() (
    fields=$(_ddnsto_asus_metadata "$1") || return 1
    set -- $fields
    [ "$1" = 0 ] && [ "$2" = 700 ] && [ "$4" = d ]
)

_ddnsto_asus_descendant() {
    [ "$#" = 1 ] || return 1
    case "$1" in /jffs/*) ;; *) return 1 ;; esac
    case "$1" in *[!a-zA-Z0-9_./-]*|*/|*//*|*/../*|*/..|*/./*|*/.) return 1 ;; esac
}

# Check parents of PATH (leaf may not exist); stop at the mounted /jffs.
# The leaf is excluded: to validate directory DIR itself, pass "$DIR/probe".
# No probe file is opened or created.
# Walk top-down so metadata lookup never traverses an unverified symlink.
ddnsto_asus_safe_ancestors() (
    _ddnsto_asus_descendant "$@" || return 1
    ddnsto_asus_anchor || return 1
    rest=${1#/jffs/} parent=/jffs
    while case "$rest" in */*) true;; *) false;; esac; do
        parent=$parent/${rest%%/*}; rest=${rest#*/}
        fields=$(_ddnsto_asus_metadata "$parent") || return 1
        set -- $fields
        [ "$1" = 0 ] && [ "$4" = d ] || return 1
        case "$2" in 7[0145][0145]) ;; *) return 1 ;; esac
    done
)

_ddnsto_asus_private_path() {
    _ddnsto_asus_descendant "$@" || return 1
    case "$1" in /jffs/.ddnsto-installer|/jffs/.ddnsto-installer/*) ;; *) return 1 ;; esac
    ddnsto_asus_safe_ancestors "$1" || return 1
    _ddnsto_asus_private_existing /jffs/.ddnsto-installer
}

# Idempotent mkdir of one leaf inside initialized state; no mkdir -p/chmod.
ddnsto_asus_private_dir() (
    _ddnsto_asus_private_path "$@" || return 1
    if ! _ddnsto_asus_metadata "$1" >/dev/null 2>&1; then
        (umask 077; _ddnsto_asus_mkdir "$1") || return 1
    fi
    _ddnsto_asus_private_existing "$1"
)

# Existing regular root-owned single-link file inside private state; readable
# by root, no group/other writes or special bits. Never opens FIFOs/devices.
ddnsto_asus_safe_file() (
    _ddnsto_asus_private_path "$@" || return 1
    fields=$(_ddnsto_asus_metadata "$1") || return 1
    set -- $fields
    [ "$1" = 0 ] && [ "$3" = 1 ] && [ "$4" = - ] || return 1
    case "$2" in [4567][0145][0145]) ;; *) return 1 ;; esac
)

_ddnsto_asus_random() { openssl rand -hex 12; }

# Print a fresh 0700 directory. Atomic mkdir claims ownership; an existing
# name is never reused, removed, or repaired. Eight attempts bound collisions.
# Caller owns cleanup and transaction locking; this helper acquires no lock.
ddnsto_asus_mktemp() (
    _ddnsto_asus_private_path "$@" || return 1
    _ddnsto_asus_private_existing "$1" || return 1
    parent=$1 attempt=0
    umask 077
    while [ "$attempt" -lt 8 ]; do
        random=$(_ddnsto_asus_random) || return 1
        [ "${#random}" = 24 ] || return 1
        case "$random" in *[!0-9a-f]*) return 1 ;; esac
        path=$parent/tmp.$random
        if _ddnsto_asus_mkdir "$path" 2>/dev/null; then
            _ddnsto_asus_private_existing "$path" || return 1
            printf '%s\n' "$path"
            return 0
        fi
        attempt=$((attempt + 1))
    done
    return 1
)

_ddnsto_asus_openssl_hash() { openssl dgst -sha256 < "$1"; }
_ddnsto_asus_sha256_hash() { sha256sum < "$1"; }

# Hash only a checked private-state file. stdin avoids filename-dependent
# digest output. A present but failing backend is an error, not a fallback.
ddnsto_asus_hash() (
    ddnsto_asus_safe_file "$@" || return 1
    if ddnsto_asus_has openssl; then
        output=$(_ddnsto_asus_openssl_hash "$1") || return 1
        backend=openssl
    elif ddnsto_asus_has sha256sum; then
        output=$(_ddnsto_asus_sha256_hash "$1") || return 1
        backend=sha256sum
    else
        return 1
    fi
    printf '%s\n' "$output" | LC_ALL=C awk -v backend="$backend" '
        NR == 1 && NF == 2 {
            if (backend == "openssl" && ($1 == "SHA256(stdin)=" || $1 == "SHA2-256(stdin)=" || $1 == "(stdin)=")) digest=$2
            if (backend == "sha256sum" && $2 == "-") digest=$1
        }
        END {
            if (NR != 1 || length(digest) != 64 || digest ~ /[^0-9a-fA-F]/) exit 1
            print tolower(digest)
        }
    '
)

# Generated from templates/asus-package.sh.in and platform-releases.json; edit those sources, then run scripts/build-entrypoints.py.
# Controlled ASUS package adapter; source asus-platform.sh before this module.
# ddnsto_asus_extract ARCHIVE DEST CHANNEL ARCH -> 0 success, nonzero rejection.
# Caller MUST verify ARCHIVE size + SHA256 against ddnsto_asus_package CHANNEL,
# keep it immutable through this call, and establish trusted owner state for
# DEST's parent and all ancestors. A private child of writable /tmp or
# /koolshare is NOT sufficient. This module does not establish that trust.
# Success leaves only three private staged files; it never runs package code.
# OS commands remain shell-function mockable; no stat/id/command dependency.
# Requires tar (-t/-v/-xO/-z), awk, wc, cmp, mkdir/rmdir, rm, chmod and shell
# ulimit/type. od is optional: absent od relies on the caller-verified pin;
# present but failing od is fatal. ARCH is armv7l or aarch64 (armsoft: armv7l).
# Limits: compressed archive/binary 12 MiB, other members 64 KiB, metadata
# extraction 64 B, each listing 16 KiB, declared aggregate 26 MiB.
# Validation covers the complete logical member listing reported by tar, not
# raw extension headers or bytes tar ignores after its end marker. Exact pins
# remain mandatory. Output is bounded; decompression CPU time is not bounded
# on the legacy path; trusted native capture bounds each command to 30s.
# Caller owns cancellation, trusted storage, and subsequent installation.
# On failure only this call's fixed staging filenames are removed. An existing
# DEST is never reused/deleted. SIGKILL or I/O failure may leave private residue;
# never consume DEST unless the function returned zero.
_ddnsto_asus_package_tar() { tar "$@"; }
_ddnsto_asus_package_od() { od "$@"; }
_ddnsto_asus_package_has_od() { type od >/dev/null 2>&1; }

# Modern installation supplies ASUS_ZSETUP after verified bootstrap/download.
# Reuse its bounded capture; failure never falls back to shell extraction.
# Standalone callers without a trusted core and armsoft retain the legacy path.
# Per-file kernel ceiling before opening output, then an exact byte ceiling.
# POSIX/ash uses 512-byte blocks; shells using 1024-byte blocks can transiently
# write up to twice the ceiling. No unbounded command substitution or pipeline
# masks tar failure. gzip/tar stream data; no archive tree is ever materialized.
_ddnsto_asus_package_capture() (
    ceiling=$1 output=$2; shift 2
    if [ "${channel:-}" != armsoft ] && [ -n "${ASUS_ZSETUP:-}" ]; then
        "$ASUS_ZSETUP" capture -o "$output" --max-bytes "$ceiling" \
            --min-free-bytes 8388608 --timeout 30s -- tar "$@" || return 1
    else
        (ulimit -c 0 || exit 1
         ulimit -f "$(((ceiling + 511) / 512))" || exit 1
         _ddnsto_asus_package_tar "$@" > "$output" 2>/dev/null) || return 1
    fi
    bytes=$(wc -c < "$output") || return 1
    [ "$bytes" -gt 0 ] && [ "$bytes" -le "$ceiling" ]
)

_ddnsto_asus_package_member() (
    member=$1 output=$2 ceiling=$3
    expected=$(awk -v name="$member" '$6 == name {print $3}' .types) || return 1
    _ddnsto_asus_package_capture "$ceiling" "$output" -xOzf "$archive" "$member" || return 1
    [ "$(wc -c < "$output")" -eq "$expected" ]
)

ddnsto_asus_extract() (
    [ "$#" = 4 ] || return 2
    unset IFS # POSIX default splitting, independent of caller overrides.
    archive=$1 dest=$2 channel=$3 arch=$4
    # Use the existing platform authority, not a second marker/version table.
    pins=$(ddnsto_asus_package "$channel") || return 2
    set -f
    set -- $pins
    [ "$#" = 5 ] && [ "$2" = "$(ddnsto_asus_version "$channel")" ] || return 2
    version=$2 marker=$3
    case "$channel:$arch" in
        armsoft:armv7l) binary=ddnsto ;;
        armsoft:*) return 2 ;;
        *:armv7l) binary=ddnsto_arm ;;
        *:aarch64) binary=ddnsto_aarch64 ;;
        *) return 2 ;;
    esac
    # Absolute, unambiguous paths only. Ownership/ancestor permissions are the
    # caller storage adapter contract; reject symlinks as an extra guard.
    for path in "$archive" "$dest"; do
        case "$path" in /*) ;; *) return 2 ;; esac
        case "$path" in /|*/|*//*|*/./*|*/../*|*/.|*/..|*[!a-zA-Z0-9_./+-]*) return 2 ;; esac
        while [ "$path" != / ]; do
            [ ! -L "$path" ] || return 2
            path=${path%/*}; path=${path:-/}
        done
    done
    [ -f "$archive" ] || return 2
    bytes=$(wc -c < "$archive") || return 1
    [ "$bytes" -gt 0 ] && [ "$bytes" -le 12582912 ] || return 1
    LC_ALL=C; export LC_ALL
    unset TAR_OPTIONS GZIP
    umask 077
    mkdir "$dest" || return 1
    cd "$dest" || { rmdir "$dest"; return 1; }
    trap 'rm -f ddnsto Module_ddnsto.asp icon-ddnsto.png .names .types .valid .version; rmdir "$dest"' 0
    trap 'exit 1' 1 2 3 15
    _ddnsto_asus_package_capture 16384 .names -tzf "$archive" || return 1
    _ddnsto_asus_package_capture 16384 .types -tvzf "$archive" || return 1
    # GNU and BusyBox verbose listings have mode, owner/group, size, date,
    # time, name. Reject every other grammar rather than guessing a name.
    LC_ALL=C awk -v channel="$channel" '
        BEGIN {
            split("ddnsto/ ddnsto/webs/ ddnsto/res/ ddnsto/bin/ ddnsto/scripts/", dirs, " ")
            for (i in dirs) want[dirs[i]] = "d"
            split("webs/Module_ddnsto.asp res/icon-ddnsto.png .valid version install.sh uninstall.sh scripts/ddnsto_config.sh scripts/ddnsto_status.sh", files, " ")
            for (i in files) want["ddnsto/" files[i]] = "-"
            if (channel == "armsoft") {
                want["ddnsto/bin/ddnsto"] = "-"
                want["ddnsto/res/ddnsto_check.html"] = "-"
            } else {
                want["ddnsto/bin/ddnsto_arm"] = "-"
                want["ddnsto/bin/ddnsto_aarch64"] = "-"
            }
        }
        NR == FNR {
            if (!($0 in want) || seen[$0]++) bad = 1
            names[FNR] = $0
            count++
            next
        }
        {
            if (NF != 6 || $6 != names[FNR] || substr($1, 1, 1) != want[$6] ||
                length($1) != 10 || $3 !~ /^[0-9]+$/) bad = 1
            ceiling = ($6 ~ /^ddnsto\/bin\/ddnsto/) ? 12582912 : 65536
            if (want[$6] == "d") { if ($3 != 0) bad = 1 }
            else if ($3 < 1 || $3 > ceiling) bad = 1
            total += $3
            types++
        }
        END {
            for (name in want) if (seen[name] != 1) bad = 1
            if (count != 15 || types != count || total > 27262976) bad = 1
            exit bad
        }
    ' .names .types || return 1
    _ddnsto_asus_package_member ddnsto/.valid .valid 64 || return 1
    _ddnsto_asus_package_member ddnsto/version .version 64 || return 1
    printf '%s\n' "$marker" | cmp -s .valid - || return 1
    printf '%s\n' "$version" | cmp -s .version - || return 1
    _ddnsto_asus_package_member "ddnsto/bin/$binary" ddnsto 12582912 || return 1
    _ddnsto_asus_package_member ddnsto/webs/Module_ddnsto.asp Module_ddnsto.asp 65536 || return 1
    _ddnsto_asus_package_member ddnsto/res/icon-ddnsto.png icon-ddnsto.png 65536 || return 1
    if _ddnsto_asus_package_has_od; then
        header=$(_ddnsto_asus_package_od -An -v -tu1 -N20 ddnsto) || return 1
        set -- $header
        [ "$#" = 20 ] || return 1
        [ "$1 $2 $3 $4 $6 $7" = '127 69 76 70 1 1' ] || return 1
        class=$5
        shift 16
        case "$1 $2" in '2 0'|'3 0') ;; *) return 1 ;; esac
        case "$arch:$class:$3:$4" in armv7l:1:40:0|aarch64:2:183:0) ;; *) return 1 ;; esac
    fi
    chmod 700 ddnsto || return 1
    rm -f .names .types .valid .version || return 1
    trap - 0
)

# Generated from templates/asus-service.sh.in and platform-releases.json; edit those sources, then run scripts/build-entrypoints.py.
# Controlled ASUS lifecycle. Source after asus-storage.sh; caller owns the
# transaction lock and verified payload. Never execute the native plugin scripts.
# Software-center execution trust is inherited: writable firmware dispatchers
# can still execute arbitrary code. These bridges do not secure the whole router.
# All publication uses a same-filesystem source with the EXACT leaf basename,
# and destination '.' in a pinned physical directory. No mv -T requirement.
# Never execute original root scripts, even during recovery.

_ddnsto_asus_plugin_files() {
    printf '%s\n' bin/ddnsto scripts/ddnsto_config.sh scripts/ddnsto_status.sh \
        scripts/uninstall_ddnsto.sh init.d/S70ddnsto.sh webs/Module_ddnsto.asp res/icon-ddnsto.png
}

_ddnsto_asus_metadata_keys() {
    printf '%s\n' ddnsto_token ddnsto_enable ddnsto_version ddnsto_client_version \
        softcenter_module_ddnsto_version softcenter_module_ddnsto_install \
        softcenter_module_ddnsto_name softcenter_module_ddnsto_title \
        softcenter_module_ddnsto_description
}

# Called in a subshell. Each operation stays relative to the pinned physical
# directory; a changed ancestor either fails validation or cannot redirect it.
_ddnsto_asus_plugin_cd() {
    case "$1" in bin|scripts|init.d|webs|res) ;; *) return 1 ;; esac
    cd -P /jffs || return 1
    [ ! -L .koolshare ] && cd -P .koolshare || return 1
    [ "$(pwd -P)" = /jffs/.koolshare ] || return 1
    [ ! -L "$1" ] && cd -P "$1" || return 1
    [ "$(pwd -P)" = "/jffs/.koolshare/$1" ]
}

# Destination is always the pinned cwd, never a separately resolved leaf path.
# mv appends the source basename once; rename replaces a leaf symlink instead
# of traversing it. Verify firmware semantics in private state before stop.
_ddnsto_asus_publish() { mv -f "$1" .; }

_ddnsto_asus_probe_mv() (
    probe="$ASUS_ATTEMPT/mv-probe"
    mkdir "$probe" "$probe/source" "$probe/dest" "$probe/outside" || return 1
    printf probe > "$probe/source/leaf"
    ln -s "$probe/outside" "$probe/dest/leaf" || return 1
    cd -P "$probe/dest" || return 1
    _ddnsto_asus_publish "$probe/source/leaf" || return 1
    [ ! -L leaf ] && [ -f leaf ] && [ "$(cat leaf)" = probe ] || return 1
    [ ! -e "$probe/outside/leaf" ] || return 1
    mkdir "$probe/dest/directory" || return 1
    printf probe > "$probe/source/directory"
    if _ddnsto_asus_publish "$probe/source/directory" 2>/dev/null; then return 1; fi
    [ ! -e "$probe/dest/directory/directory" ]
)

ddnsto_asus_backup_plugin() (
    umask 077
    ddnsto_asus_private_dir "$ASUS_ATTEMPT" || return 1
    mkdir "$ASUS_ATTEMPT/backup" "$ASUS_ATTEMPT/changed" || return 1
    mkdir "$ASUS_ATTEMPT/backup/files" "$ASUS_ATTEMPT/backup/config" || return 1
    _ddnsto_asus_probe_mv || return 1
    for key in $(_ddnsto_asus_metadata_keys); do
        ddnsto_asus_get "$key" > "$ASUS_ATTEMPT/backup/config/$key" || return 1
    done
    for entry in $(_ddnsto_asus_plugin_files); do
        (
            _ddnsto_asus_plugin_cd "${entry%/*}" || exit 1
            leaf=${entry##*/}
            if [ -e "$leaf" ] || [ -L "$leaf" ]; then
                [ -L "$leaf" ] || [ -f "$leaf" ] || exit 1
                cp -pP "$leaf" "$ASUS_ATTEMPT/backup/files/$leaf" || exit 1
                [ -L "$ASUS_ATTEMPT/backup/files/$leaf" ] ||
                    ddnsto_asus_safe_file "$ASUS_ATTEMPT/backup/files/$leaf" || exit 1
            fi
        ) || return 1
    done
    if [ -L "$ASUS_STATE/current" ]; then
        previous=$(readlink -f "$ASUS_STATE/current") || return 1
        case "$previous" in "$ASUS_STATE"/*/runtime) ;; *) return 1 ;; esac
        ddnsto_asus_safe_file "$previous/ddnsto" &&
            ddnsto_asus_safe_file "$previous/service.sh" || return 1
        cp -pP "$ASUS_STATE/current" "$ASUS_ATTEMPT/backup/current" || return 1
    elif [ -e "$ASUS_STATE/current" ]; then return 1
    fi
    # Rollback may run ONLY reviewed bytes. Native originals remain complete in
    # backup even when they cannot be trusted to execute. Fail before stop if an
    # enabled legacy binary cannot be matched to this reviewed package.
    if [ ! -L "$ASUS_ATTEMPT/backup/current" ] &&
        [ "$(cat "$ASUS_ATTEMPT/backup/config/ddnsto_enable")" = 1 ]; then
        old="$ASUS_ATTEMPT/backup/files/ddnsto"
        ddnsto_asus_safe_file "$old" && cmp -s "$old" "$ASUS_ATTEMPT/payload/ddnsto" || {
            printf '%s\n' 'ASUS: enabled native binary is not reviewed recovery material' >&2
            return 1
        }
    fi
    # Prepare recovery before the first stop, including failures before install.
    _ddnsto_asus_prepare_runtime || return 1
    : > "$ASUS_ATTEMPT/backup/complete"
)

_ddnsto_asus_runtime() {
    cat <<'ASUS_RUNTIME'
#!/bin/sh
PATH=/usr/sbin:/usr/bin:/sbin:/bin
export PATH
unset ENV BASH_ENV CDPATH
umask 077
service_binary=/jffs/.ddnsto-installer/current/ddnsto

asus_service_get() { /usr/bin/dbus get "$1"; }

# pidof is only an enumerator. Root ownership, executable and process birth
# time are checked independently, immediately before each signal/probe.
asus_service_identity() (
    case "$1" in ''|*[!0-9]*|0|1) exit 1 ;; esac
    target=$(readlink "/proc/$1/exe") || exit 1
    case "$target" in
        /.koolshare/bin/ddnsto|/jffs/.koolshare/bin/ddnsto)
            [ "${2:-}" = legacy ] || exit 1 ;;
        *) wanted=$(readlink -f "$service_binary") || exit 1
            [ "$target" = "$wanted" ] || exit 1 ;;
    esac
    role=$(awk '
        $1=="Uid:" {u++; if (NF!=5 || $2!=0 || $3!=0 || $4!=0 || $5!=0) bad=1}
        $1=="PPid:" {p++; parent=$2}
        END {if (u!=1 || p!=1 || bad || parent !~ /^[0-9]+$/) exit 1; print parent}
    ' "/proc/$1/status") || exit 1
    birth=$(sed 's/^.*) //' "/proc/$1/stat" | awk 'NF>=20 && $20 ~ /^[0-9]+$/ {print $20}')
    [ -n "$birth" ] || exit 1
    printf '%s:%s:%s\n' "$target" "$role" "$birth"
)

asus_service_main() {
    main=
    for pid in $(pidof ddnsto 2>/dev/null); do
        ident=$(asus_service_identity "$pid") || return 1
        case "$ident" in *:1:*)
            [ -z "$main" ] || return 1
            main=$pid; main_identity=$ident ;;
        esac
    done
    [ -n "$main" ]
}

asus_service_running() {
    asus_service_main || return 1
    stable_pid=$main stable_identity=$main_identity
    for probe in 2 3; do
        sleep 1
        asus_service_main || return 1
        [ "$main" = "$stable_pid" ] && [ "$main_identity" = "$stable_identity" ] || return 1
    done
}

asus_service_stop() {
    # Include the legacy executable only for installer migration, never for UI.
    mains= children=
    for pid in $(pidof ddnsto 2>/dev/null); do
        ident=$(asus_service_identity "$pid" "${1:-}") || continue
        case "$ident" in *:1:*) mains="$mains $pid" ;; *) children="$children $pid" ;; esac
    done
    # Stop the supervisor first so it cannot respawn the WebDAV child. Recheck
    # identity at signal time (children may have become reparented meanwhile).
    for pid in $mains $children; do
        ident=$(asus_service_identity "$pid" "${1:-}") || continue
        [ "$(asus_service_identity "$pid" "${1:-}")" = "$ident" ] || return 1
        kill -TERM "$pid" 2>/dev/null || {
            [ "$(asus_service_identity "$pid" "${1:-}")" != "$ident" ] || return 1
        }
    done
    for probe in 1 2 3 4 5; do
        remaining=0
        # Unknown or inaccessible ddnsto PIDs are never signalled, but prevent
        # replacement/startup. Otherwise migration could launch duplicates.
        for pid in $(pidof ddnsto 2>/dev/null); do remaining=1; done
        [ "$remaining" = 0 ] && return 0
        sleep 1
    done
    # No broad killall or forced kill. A resistant process blocks replacement.
    return 1
}

asus_service_start() {
    [ "$(asus_service_get ddnsto_enable)" = 1 ] || return 0
    asus_service_main && return 0
    [ -z "$(pidof ddnsto 2>/dev/null)" ] || return 1
    token=$(asus_service_get ddnsto_token) || return 1
    case "$token" in ''|*[!a-zA-Z0-9_-]*) return 1 ;; esac
    enabled=$(asus_service_get ddnsto_feat_enabled) || return 1
    user=$(asus_service_get ddnsto_feat_username) || return 1
    pass=$(asus_service_get ddnsto_feat_password) || return 1
    port=$(asus_service_get ddnsto_feat_port) || return 1
    disk=$(asus_service_get ddnsto_feat_disk_path_selected) || return 1
    set -- -u "$token" -d
    if [ "$enabled" = 1 ] && [ -n "$user" ] && [ -n "$pass" ] && [ -n "$port" ]; then
        case "$port" in *[!0-9]*|'') return 1 ;; esac
        [ "${#port}" -le 5 ] && [ "$port" -gt 0 ] && [ "$port" -le 65535 ] || return 1
        set -- "$@" -n "$user" -k "$pass" -p "$port" -s "${disk:-/}"
    fi
    "$service_binary" "$@" >/dev/null 2>&1
}

asus_service_json() {
    # Escape every control byte representable in shell strings, without eval.
    LC_ALL=C awk 'BEGIN {printf "\""; for(i=1;i<32;i++) ctrl[sprintf("%c",i)]=i}
        {if(NR>1) printf "\\n"; for(i=1;i<=length($0);i++) {
            c=substr($0,i,1)
            if(c=="\\" || c=="\"") printf "\\%s",c
            else if(c in ctrl) printf "\\u%04x",ctrl[c]
            else printf "%s",c
        }} END {printf "\""}'
}

asus_service_response() {
    case "$1" in ''|*[!0-9]*) return 1 ;; esac
    [ "${#1}" -le 16 ] || return 1
    curl --noproxy '*' --connect-timeout 2 --max-time 5 -fsS \
        -H 'Content-Type: application/json' --data-binary "$2" \
        "http://127.0.0.1:3030/_resp/$1" >/dev/null
}

asus_service_router_id() (
    # config.go prints "%s %s\n", VERSION, RouterId for -w and exits before
    # connecting. identity/routerid.go derives ASUS IDs as 12 lowercase hex
    # digits. Never run the writable software-center binary or vendor scripts.
    query=/jffs/.ddnsto-installer/router-query.lock
    mkdir -m 700 "$query" 2>/dev/null || exit 1
    child=
    cleanup_query() {
        if [ -n "$child" ]; then
            kill -KILL "$child" 2>/dev/null || :
            wait "$child" 2>/dev/null || :
        fi
        rm -f "$query/output"
        rmdir "$query" 2>/dev/null || :
    }
    trap cleanup_query 0
    trap 'exit 1' 1 2 3 15
    # -f is in 512-byte or 1024-byte units across supported shells. Either
    # cap is <=1 KiB. Reject >128 bytes as well; no output reaches shell eval.
    (ulimit -c 0 && ulimit -f 1 && exec "$service_binary" -w) > "$query/output" 2>/dev/null &
    child=$!
    for probe in 1 2 3; do
        sleep 1
        kill -0 "$child" 2>/dev/null || break
    done
    # This PID is our directly spawned query, never a daemon discovered by name.
    if kill -0 "$child" 2>/dev/null; then exit 1; fi
    wait "$child" 2>/dev/null; result=$?
    child=
    [ "$result" = 0 ] || exit 1
    [ "$(wc -c < "$query/output")" -le 128 ] || exit 1
    LC_ALL=C awk '
        NR==1 && NF==2 && $1 ~ /^[0-9]+\.[0-9]+\.[0-9]+$/ &&
            length($2)==12 && $2 ~ /^[0-9a-f]+$/ { id=$2; valid=1 }
        END { if(NR!=1 || !valid) exit 1; print id }
    ' "$query/output"
)

asus_service_plugin_cd() {
    case "$1" in bin|scripts|init.d|webs|res) ;; *) return 1 ;; esac
    cd -P /jffs || return 1
    [ ! -L .koolshare ] && cd -P .koolshare || return 1
    [ "$(pwd -P)" = /jffs/.koolshare ] || return 1
    [ ! -L "$1" ] && cd -P "$1" || return 1
    [ "$(pwd -P)" = "/jffs/.koolshare/$1" ]
}

asus_service_owned_leaf() {
    case "$1" in Module_ddnsto.asp|icon-ddnsto.png)
        [ ! -L "./$1" ] && [ -f "./$1" ] &&
            cmp -s "./$1" "/jffs/.ddnsto-installer/current/$1" ;;
        *) [ -L "./$1" ] &&
            [ "$(readlink "./$1")" = "/jffs/.ddnsto-installer/current/$1" ] ;;
    esac
}

asus_service_uninstall() {
    # Explicit software-center uninstall only. Keep protected runtime and all
    # original backups; never call a vendor hook or enumerate wildcard paths.
    owned='bin/ddnsto scripts/ddnsto_config.sh scripts/ddnsto_status.sh scripts/uninstall_ddnsto.sh init.d/S70ddnsto.sh webs/Module_ddnsto.asp res/icon-ddnsto.png'
    for entry in $owned; do
        (asus_service_plugin_cd "${entry%/*}" &&
            asus_service_owned_leaf "${entry##*/}") || {
            printf '%s\n' 'ASUS: uninstall refused: plugin file ownership changed' >&2
            return 1
        }
    done
    asus_service_stop || return 1
    for entry in $owned; do
        (
            asus_service_plugin_cd "${entry%/*}" || exit 1
            leaf=${entry##*/}
            asus_service_owned_leaf "$leaf" || exit 1
            rm -f "./$leaf"
        ) || return 1
    done
    for key in ddnsto_token ddnsto_enable ddnsto_version ddnsto_client_version \
        ddnsto_feat_enabled ddnsto_feat_username ddnsto_feat_password \
        ddnsto_feat_port ddnsto_feat_disk_path_selected \
        softcenter_module_ddnsto_version softcenter_module_ddnsto_install \
        softcenter_module_ddnsto_name softcenter_module_ddnsto_title \
        softcenter_module_ddnsto_description; do
        /usr/bin/dbus remove "$key" || return 1
    done
}

asus_service_status() {
    request=$1
    case "$request" in ''|*[!0-9]*) return 1 ;; esac
    [ "${#request}" -le 16 ] || return 1
    state=0 feat=0 pidtext=
    if asus_service_main; then
        state=1; pidtext=$main
        for pid in $(pidof ddnsto 2>/dev/null); do
            ident=$(asus_service_identity "$pid") || continue
            case "$ident" in *:"$main":*) feat=1 ;; esac
        done
    fi
    version=$(asus_service_get ddnsto_version | asus_service_json) || return 1
    username=$(asus_service_get ddnsto_feat_username | asus_service_json) || return 1
    port=$(asus_service_get ddnsto_feat_port | asus_service_json) || return 1
    router_id=$(asus_service_router_id) || router_id=
    asus_service_response "$request" "{\"version\":$version,\"status\":$state,\"router_id\":\"$router_id\",\"pid\":\"$pidtext\",\"feat\":{\"status\":\"$feat\",\"username\":$username,\"port\":$port,\"disk_path\":\"/webdav/\"}}"
}

# UI/autostart shares the installer lock. The trusted installer already owns
# it and uses explicit internal operations; status is read-only.
case "${1:-}" in
    start|stop|config|uninstall)
        mkdir -m 700 /jffs/.ddnsto-installer/install.lock 2>/dev/null || exit 16
        trap 'rmdir /jffs/.ddnsto-installer/install.lock 2>/dev/null || :' 0
        trap 'exit 1' 1 2 3 15 ;;
esac
case "${1:-}" in
    library) ;; # private installer/test source use; performs no action
    start|installer-start) asus_service_start ;;
    stop) asus_service_stop ;;
    migrate-stop) asus_service_stop legacy ;;
    running) asus_service_running ;;
    status) asus_service_status "${2:-}" ;;
    uninstall) asus_service_uninstall ;;
    config)
        case "${2:-}" in ''|*[!0-9]*) exit 2 ;; esac
        [ "${#2}" -le 16 ] || exit 2
        result=0
        asus_service_stop && asus_service_start || result=1
        asus_service_response "$2" "$2" || exit 1
        exit "$result" ;;
    *) exit 2 ;;
esac
ASUS_RUNTIME
}

_ddnsto_asus_prepare_runtime() (
    umask 077
    mkdir "$ASUS_ATTEMPT/runtime" || return 1
    ddnsto_asus_safe_file "$ASUS_ATTEMPT/payload/ddnsto" || return 1
    cp "$ASUS_ATTEMPT/payload/ddnsto" "$ASUS_ATTEMPT/runtime/ddnsto" || return 1
    chmod 700 "$ASUS_ATTEMPT/runtime/ddnsto" || return 1
    _ddnsto_asus_runtime > "$ASUS_ATTEMPT/runtime/service.sh" || return 1
    chmod 700 "$ASUS_ATTEMPT/runtime/service.sh" || return 1
    pins=$(ddnsto_asus_package "$ASUS_CHANNEL") || return 1
    printf '%s\n' "$pins" > "$ASUS_ATTEMPT/runtime/source-pin" || return 1
    digest=$(ddnsto_asus_hash "$ASUS_ATTEMPT/runtime/ddnsto") || return 1
    printf '%s\n' "$digest" > "$ASUS_ATTEMPT/runtime/binary.sha256" || return 1
)

# Read-only fast path, called after main's storage preflight and snapshot.
# No execution or sourcing of an installed hook; no new files or directories.
ddnsto_asus_reusable() (
    [ "$(ddnsto_asus_get ddnsto_version)" = "$(ddnsto_asus_version "$ASUS_CHANNEL")" ] || return 1
    [ -L "$ASUS_STATE/current" ] || return 1
    runtime=$(readlink -f "$ASUS_STATE/current") || return 1
    case "$runtime" in "$ASUS_STATE"/*/runtime) ;; *) return 1 ;; esac
    for name in ddnsto service.sh source-pin binary.sha256 \
        ddnsto_config.sh ddnsto_status.sh uninstall_ddnsto.sh S70ddnsto.sh \
        Module_ddnsto.asp icon-ddnsto.png; do
        ddnsto_asus_safe_file "$runtime/$name" || return 1
    done
    [ -x "$runtime/ddnsto" ] || return 1
    pins=$(ddnsto_asus_package "$ASUS_CHANNEL") || return 1
    printf '%s\n' "$pins" | cmp -s "$runtime/source-pin" - || return 1
    digest=$(ddnsto_asus_hash "$runtime/ddnsto") || return 1
    printf '%s\n' "$digest" | cmp -s "$runtime/binary.sha256" - || return 1
    _ddnsto_asus_runtime | cmp -s "$runtime/service.sh" - || return 1
    for kind in config status uninstall init; do
        case "$kind" in config) leaf=ddnsto_config.sh ;; status) leaf=ddnsto_status.sh ;;
            uninstall) leaf=uninstall_ddnsto.sh ;; init) leaf=S70ddnsto.sh ;; esac
        _ddnsto_asus_bridge "$kind" | cmp -s "$runtime/$leaf" - || return 1
    done
    for entry in $(_ddnsto_asus_plugin_files); do
        (
            _ddnsto_asus_plugin_cd "${entry%/*}" || exit 1
            leaf=${entry##*/}
            case "$leaf" in Module_ddnsto.asp|icon-ddnsto.png)
                [ ! -L "$leaf" ] && [ -f "$leaf" ] && cmp -s "$leaf" "$runtime/$leaf" ;;
                *) [ -L "$leaf" ] && [ "$(readlink "$leaf")" = "$ASUS_STATE/current/$leaf" ] ;;
            esac
        ) || return 1
    done
)

_ddnsto_asus_bridge() {
    printf '%s\n' '#!/bin/sh' 'PATH=/usr/sbin:/usr/bin:/sbin:/bin' 'export PATH' \
        'unset ENV BASH_ENV CDPATH'
    case "$1" in
        config) printf '%s\n' 'case "${1:-}" in start|stop) action=$1; shift ;; *) action=config ;; esac' \
            'exec /bin/sh /jffs/.ddnsto-installer/current/service.sh "$action" "$@"' ;;
        status) printf '%s\n' 'exec /bin/sh /jffs/.ddnsto-installer/current/service.sh status "$@"' ;;
        uninstall) printf '%s\n' 'exec /bin/sh /jffs/.ddnsto-installer/current/service.sh uninstall' ;;
        init) printf '%s\n' 'case "${1:-start}" in start|stop) ;; *) exit 2 ;; esac' \
            'exec /bin/sh /jffs/.ddnsto-installer/current/service.sh "${1:-start}"' ;;
    esac
}

ddnsto_asus_install_plugin() (
    umask 077
    [ -f "$ASUS_ATTEMPT/backup/complete" ] || return 1
    ddnsto_asus_safe_file "$ASUS_ATTEMPT/runtime/ddnsto" &&
        ddnsto_asus_safe_file "$ASUS_ATTEMPT/runtime/service.sh" || return 1
    for name in Module_ddnsto.asp icon-ddnsto.png; do
        ddnsto_asus_safe_file "$ASUS_ATTEMPT/payload/$name" || return 1
        cp "$ASUS_ATTEMPT/payload/$name" "$ASUS_ATTEMPT/runtime/$name" || return 1
        chmod 644 "$ASUS_ATTEMPT/runtime/$name" || return 1
    done
    _ddnsto_asus_bridge config > "$ASUS_ATTEMPT/runtime/ddnsto_config.sh" || return 1
    _ddnsto_asus_bridge status > "$ASUS_ATTEMPT/runtime/ddnsto_status.sh" || return 1
    _ddnsto_asus_bridge init > "$ASUS_ATTEMPT/runtime/S70ddnsto.sh" || return 1
    _ddnsto_asus_bridge uninstall > "$ASUS_ATTEMPT/runtime/uninstall_ddnsto.sh" || return 1
    chmod 755 "$ASUS_ATTEMPT/runtime/ddnsto_config.sh" \
        "$ASUS_ATTEMPT/runtime/ddnsto_status.sh" "$ASUS_ATTEMPT/runtime/S70ddnsto.sh" \
        "$ASUS_ATTEMPT/runtime/uninstall_ddnsto.sh" || return 1
    mkdir "$ASUS_ATTEMPT/publish" || return 1
    ln -s "$ASUS_ATTEMPT/runtime" "$ASUS_ATTEMPT/publish/current" || return 1
    : > "$ASUS_ATTEMPT/changed/current"
    (cd -P "$ASUS_STATE" && _ddnsto_asus_publish "$ASUS_ATTEMPT/publish/current") || return 1
    for entry in $(_ddnsto_asus_plugin_files); do
        (
            _ddnsto_asus_plugin_cd "${entry%/*}" || exit 1
            leaf=${entry##*/}
            # Static UI files must remain readable by the firmware HTTP user.
            # Copy them to the anchored destination; protected runtime stays 0700.
            case "$leaf" in Module_ddnsto.asp|icon-ddnsto.png)
                cp "$ASUS_ATTEMPT/runtime/$leaf" "$ASUS_ATTEMPT/publish/$leaf" || exit 1
                chmod 644 "$ASUS_ATTEMPT/publish/$leaf" || exit 1 ;;
                *) ln -s "$ASUS_STATE/current/$leaf" "$ASUS_ATTEMPT/publish/$leaf" || exit 1 ;;
            esac
            : > "$ASUS_ATTEMPT/changed/$leaf"
            _ddnsto_asus_publish "$ASUS_ATTEMPT/publish/$leaf"
        ) || return 1
    done
    for key in ddnsto_version ddnsto_client_version softcenter_module_ddnsto_version \
        softcenter_module_ddnsto_install softcenter_module_ddnsto_name \
        softcenter_module_ddnsto_title softcenter_module_ddnsto_description; do
        case "$key" in
            *_version) value=$(ddnsto_asus_version "$ASUS_CHANNEL") || return 1 ;; *_install) value=1 ;;
            *_name) value=ddnsto ;; *_title) value=DDNSTO ;;
            *_description) value='DDNSTO remote access' ;;
        esac
        : > "$ASUS_ATTEMPT/changed/$key"
        ddnsto_asus_set "$key" "$value" || return 1
    done
)

# Always emit a fresh protected runner, including before initial installation.
_ddnsto_asus_service_call() (
    umask 077
    ddnsto_asus_private_dir "$ASUS_ATTEMPT" || return 1
    runner=$(ddnsto_asus_mktemp "$ASUS_ATTEMPT") || return 1
    _ddnsto_asus_runtime > "$runner/service.sh" || return 1
    /bin/sh "$runner/service.sh" "$1"
)
ddnsto_asus_stop() { _ddnsto_asus_service_call migrate-stop; }
ddnsto_asus_start() { _ddnsto_asus_service_call installer-start; }
ddnsto_asus_running() { _ddnsto_asus_service_call running; }

ddnsto_asus_restore_plugin() (
    umask 077
    [ -f "$ASUS_ATTEMPT/backup/complete" ] || return 1
    ddnsto_asus_stop || return 1
    restore=$(ddnsto_asus_mktemp "$ASUS_ATTEMPT") || return 1
    for entry in $(_ddnsto_asus_plugin_files); do
        (
            leaf=${entry##*/}
            [ -f "$ASUS_ATTEMPT/changed/$leaf" ] || exit 0
            _ddnsto_asus_plugin_cd "${entry%/*}" || exit 1
            saved="$ASUS_ATTEMPT/backup/files/$leaf"
            if [ -e "$saved" ] || [ -L "$saved" ]; then
                cp -pP "$saved" "$restore/$leaf" || exit 1
                _ddnsto_asus_publish "$restore/$leaf" || exit 1
            else
                rm -f "./$leaf" || exit 1
            fi
        ) || return 1
    done
    recovery_conflict=0
    for key in $(_ddnsto_asus_metadata_keys); do
        [ -f "$ASUS_ATTEMPT/changed/$key" ] || continue
        case "$key" in ddnsto_token|ddnsto_enable)
            # Main journals the intended literal value BEFORE setting dbus.
            # Never overwrite account edits made outside our transaction.
            expected=$(cat "$ASUS_ATTEMPT/changed/$key") || return 1
            live=$(ddnsto_asus_get "$key") || return 1
            if [ "$live" != "$expected" ]; then
                recovery_conflict=1
                continue
            fi ;;
        esac
        value=$(cat "$ASUS_ATTEMPT/backup/config/$key") || return 1
        ddnsto_asus_set "$key" "$value" || return 1
    done
    if [ -f "$ASUS_ATTEMPT/changed/current" ]; then
        if [ -L "$ASUS_ATTEMPT/backup/current" ]; then
            cp -pP "$ASUS_ATTEMPT/backup/current" "$restore/current" || return 1
            (cd -P "$ASUS_STATE" && _ddnsto_asus_publish "$restore/current") || return 1
        elif [ "$(cat "$ASUS_ATTEMPT/backup/config/ddnsto_enable")" != 1 ]; then
            rm -f "$ASUS_STATE/current" || return 1
        fi
        # For native rollback the reviewed runtime remains available, while
        # original plugin files are restored byte-for-byte (never executed).
    fi
    if [ "$recovery_conflict" = 1 ]; then
        printf '%s\n' 'ASUS: recovery refused: concurrent account/enable change; external values preserved' >&2
        return 1
    fi
    if [ "$(cat "$ASUS_ATTEMPT/backup/config/ddnsto_enable")" = 1 ]; then
        if [ ! -L "$ASUS_STATE/current" ]; then
            ln -s "$ASUS_ATTEMPT/runtime" "$restore/current" || return 1
            (cd -P "$ASUS_STATE" && _ddnsto_asus_publish "$restore/current") || return 1
        fi
        ddnsto_asus_start && ddnsto_asus_running || return 1
    fi
)

# Generated from templates/asus-transaction.sh.in and platform-releases.json; edit those sources, then run scripts/build-entrypoints.py.
# Controlled transaction. OS/package/service boundaries live in ASUS adapters.
# No vendor install.sh, uninstall.sh, base.sh or dbus export is executed.
ddnsto_asus_identity() {
    if [ "$#" = 2 ]; then
        asus_existing_token=$1 asus_version=$2
    else
        asus_existing_token=$(ddnsto_asus_get ddnsto_token) || return 2
        asus_version=$(ddnsto_asus_get ddnsto_version) || return 2
    fi
    [ -z "$asus_existing_token" ] || [ "$asus_existing_token" = "$TOKEN" ] || {
        ddnsto_flow_error E_ACCOUNT '插件属于其他账号，未执行换绑' '请使用原账号重新复制命令'; return 2;
    }
    if [ -n "$asus_version" ]; then
        asus_order=$(ddnsto_version_order "$asus_version" "$(ddnsto_asus_version "$ASUS_CHANNEL")") || asus_order=unknown
        case "$asus_order" in -1|0) ;; *)
            ddnsto_flow_error E_VERSION '插件版本更新或无法识别，未覆盖现有版本' '请使用对应版本安装器；不会降级'; return 2 ;;
        esac
        [ -n "$asus_existing_token" ] || {
            ddnsto_flow_error E_ACCOUNT '已安装插件缺少账号信息，未修改配置' '请先在软件中心检查 Token'; return 2;
        }
    fi
}

ddnsto_asus_checkpoint() {
    [ -z "${ASUS_CANCEL:-}" ] || [ ! -f "$ASUS_CANCEL" ] || {
        ddnsto_flow_error E_CANCELLED '安装已取消，正在完成必要恢复' '请等待当前命令结束后检查状态'; return 143;
    }
}

ddnsto_asus_snapshot_config() {
    mkdir "$ASUS_ATTEMPT/config" || return 12
    for key in ddnsto_token ddnsto_enable ddnsto_version ddnsto_client_version \
        ddnsto_feat_enabled ddnsto_feat_username ddnsto_feat_password \
        ddnsto_feat_port ddnsto_feat_disk_path_selected; do
        ddnsto_asus_get "$key" > "$ASUS_ATTEMPT/config/$key" || return 12
    done
}

ddnsto_asus_config_unchanged() {
    for key in ddnsto_token ddnsto_enable ddnsto_version ddnsto_client_version \
        ddnsto_feat_enabled ddnsto_feat_username ddnsto_feat_password \
        ddnsto_feat_port ddnsto_feat_disk_path_selected; do
        ddnsto_asus_get "$key" > "$ASUS_ATTEMPT/compare" || return 12
        cmp -s "$ASUS_ATTEMPT/config/$key" "$ASUS_ATTEMPT/compare" || return 2
    done
}

ddnsto_asus_ensure_locked() (
    umask 077
    ddnsto_asus_preflight || exit $?
    case "$TOKEN" in ''|*[!a-zA-Z0-9_-]*)
        ddnsto_flow_error E_TOKEN 'Token 格式无效' '请从控制台重新复制'; exit 2 ;;
    esac
    ddnsto_asus_busy || { ddnsto_flow_error E_BUSY '软件中心正在安装其他插件' '请等待软件中心任务结束'; exit 16; }
    ddnsto_asus_identity || exit $?
    ASUS_ATTEMPT=$(ddnsto_asus_mktemp "$ASUS_STATE") || exit 12
    # Keep the private evidence/backup on both success and failure. Never clean
    # arbitrary /tmp/ddnsto* paths; no credentials reach the diagnostic stream.
    ddnsto_asus_snapshot_config || exit $?
    ddnsto_asus_identity "$(cat "$ASUS_ATTEMPT/config/ddnsto_token")" "$(cat "$ASUS_ATTEMPT/config/ddnsto_version")" || exit $?
    ddnsto_asus_checkpoint || exit $?
    if [ "$asus_version" = "$(ddnsto_asus_version "$ASUS_CHANNEL")" ] && [ "$(cat "$ASUS_ATTEMPT/config/ddnsto_enable")" = 1 ] &&
        ddnsto_asus_reusable && ddnsto_asus_running; then
        ddnsto_asus_config_unchanged && ddnsto_asus_checkpoint || exit 2
        ddnsto_flow_note installed
        ddnsto_flow_note starting
        ddnsto_flow_note started
        exit 0
    fi
    ddnsto_asus_fetch "$ASUS_ATTEMPT/package.tar.gz" || {
        case "${ASUS_FETCH_FAILURE:-E_DOWNLOAD}" in
            E_PACKAGE_CHANGED) ddnsto_flow_error E_PACKAGE_CHANGED '下载包与安装器审核的版本、大小或摘要不一致，现有服务未停止' '下载站可能已更新同名插件包；请反馈渠道与安装器版本，等待更新安装器，不要关闭校验' || : ;;
            E_INSTALL_TOOL) ddnsto_flow_error E_INSTALL_TOOL '安装工具准备或校验失败，现有服务未停止' '请检查安装工具下载源和私有缓存目录' || : ;;
            *) ddnsto_flow_error E_DOWNLOAD '插件 HTTPS 下载失败，现有服务未停止' '请检查设备联网及插件下载地址后重试' || : ;;
        esac
        exit 11;
    }
    ddnsto_asus_extract "$ASUS_ATTEMPT/package.tar.gz" "$ASUS_ATTEMPT/payload" "$ASUS_CHANNEL" "$ASUS_ARCH" || {
        ddnsto_flow_error E_PACKAGE '插件包结构或平台标记不符合审核记录' '请联系发布者检查安装包，未执行包内脚本'; exit 11;
    }
    ddnsto_asus_checkpoint || exit $?
    ddnsto_asus_busy && ddnsto_asus_config_unchanged || {
        ddnsto_flow_error E_CONFIG '下载期间软件中心或配置发生变化' '请稍后重新执行，未覆盖修改'; exit 2;
    }
    ddnsto_asus_backup_plugin || {
        ddnsto_flow_error E_BACKUP '无法安全备份现有插件' '请检查存储和插件文件，未停止服务'; exit 12;
    }
    changed=0
    finish_asus() {
        result=$?
        trap - EXIT HUP INT TERM
        if [ "$result" != 0 ] && [ "$changed" = 1 ]; then
            if ! ddnsto_asus_restore_plugin; then
                ddnsto_flow_error E_RECOVERY '安装失败且恢复未完成，已保留私有备份' "请检查 $ASUS_ATTEMPT" || :
            fi
        fi
        exit "$result"
    }
    trap finish_asus EXIT
    trap 'exit 129' HUP
    trap 'exit 130' INT
    trap 'exit 143' TERM
    ddnsto_asus_checkpoint || exit $?
    ddnsto_flow_note installing
    changed=1
    ddnsto_asus_stop || { ddnsto_flow_error E_STOP '未确认旧进程停止，未覆盖文件' '请检查客户端进程'; exit 13; }
    ddnsto_asus_install_plugin || {
        ddnsto_flow_error E_PACKAGE '插件文件安装失败，正在尝试恢复' "备份位于 $ASUS_ATTEMPT"; exit 11;
    }
    ddnsto_asus_checkpoint || exit $?
    # Only initialize an empty account. Existing feature settings are untouched.
    [ "$(ddnsto_asus_get ddnsto_token)" = "$asus_existing_token" ] || {
        ddnsto_flow_error E_ACCOUNT '安装期间账号发生变化，不覆盖新配置' '请检查软件中心账号后重试'; exit 2;
    }
    if [ -z "$asus_existing_token" ]; then
        printf '%s' "$TOKEN" > "$ASUS_ATTEMPT/changed/ddnsto_token" || exit 12
        ddnsto_asus_set ddnsto_token "$TOKEN" || exit 12
    fi
    printf '1' > "$ASUS_ATTEMPT/changed/ddnsto_enable" || exit 12
    ddnsto_asus_set ddnsto_enable 1 || exit 12
    [ "$(ddnsto_asus_get ddnsto_token)" = "$TOKEN" ] || {
        ddnsto_flow_error E_ACCOUNT '启动前账号发生变化，不覆盖新配置' '请停止并发修改后重试'; exit 2;
    }
    ddnsto_flow_note installed
    ddnsto_flow_note starting
    ddnsto_asus_start && ddnsto_asus_running || {
        ddnsto_flow_error E_START '插件安装后未确认稳定启动，正在尝试恢复' "请检查私有备份 $ASUS_ATTEMPT"; exit 13;
    }
    ddnsto_asus_checkpoint || exit $?
    [ "$(ddnsto_asus_get ddnsto_token)" = "$TOKEN" ] || {
        ddnsto_flow_error E_ACCOUNT '启动期间账号发生变化，不能确认安装成功' '请停止并发修改后检查软件中心配置'; exit 2;
    }
    changed=0
    ddnsto_flow_note started
)

# ASUS appliance adapter. Never dispatch through the generic Linux installer.
ddnsto_asus_get() { /usr/bin/dbus get "$1"; }
ddnsto_asus_set() { /usr/bin/dbus set "$1=$2"; }

ddnsto_asus_busy() {
    [ -z "$(ddnsto_asus_get softcenter_installing_name)" ] &&
        [ -z "$(ddnsto_asus_get softcenter_installing_todo)" ]
}

ddnsto_asus_facts() {
    [ -x /bin/nvram ] && [ -x /usr/bin/dbus ] && [ -d /koolshare ] || {
        ddnsto_flow_error E_PLATFORM '需要兼容的华硕软件中心固件' '不会自动刷机或安装软件中心'; return 2;
    }
    asus_model=$(/bin/nvram get odmpid)
    [ -n "$asus_model" ] || asus_model=$(/bin/nvram get productid)
    ASUS_ARCH=$(uname -m)
    ASUS_CHANNEL=$(ddnsto_asus_channel "$asus_model" "$(uname -r)" "$ASUS_ARCH" "$(/bin/nvram get sc_url)") || {
        ddnsto_flow_error E_PLATFORM '无法安全确定华硕插件渠道或处理器兼容性' '请核对软件中心来源和机型'; return 2;
    }
}

ddnsto_asus_preflight() {
    # Do not load plugin-supplied commands or exported shell expressions.
    PATH=/usr/sbin:/usr/bin:/sbin:/bin; export PATH
    ddnsto_asus_facts || return $?
    ddnsto_asus_storage || { ddnsto_flow_error E_STORAGE '华硕私有目录不安全或不可写' '请检查 /jffs 挂载及剩余空间'; return 12; }
    for tool in awk openssl curl tar cmp wc readlink df; do
        ddnsto_asus_has "$tool" || { ddnsto_flow_error E_DEPENDENCY '固件缺少安装校验工具' "缺少 $tool，请通过软件中心手动安装"; return 2; }
    done
    asus_available=$(df -Pk /jffs | awk 'NR==2 { print $4 }')
    case "$asus_available" in ''|*[!0-9]*) return 12 ;; esac
    [ "$asus_available" -ge 98304 ] || {
        ddnsto_flow_error E_SPACE '安装及恢复备份需要至少 96 MiB 可用空间' '请释放 JFFS 空间后重试，不会删除现有插件'; return 12;
    }
}

ddnsto_asus_transport() (
    # Reuse the audited bounded HTTPS transport without changing other shells.
    if ! type command >/dev/null 2>&1; then
        command() { [ "$1" = -v ] && [ "$#" = 2 ] && type "$2"; }
    fi
    ddnsto_https_fetch "$@"
)

ddnsto_asus_native() {
    umask 077
    # Legacy ASUS ash lacks command. Shared metadata/hash discovery uses only
    # command -v; keep this bounded compatibility helper in the ASUS worker.
    if ! type command >/dev/null 2>&1; then
        command() { [ "$1" = -v ] && [ "$#" = 2 ] && type "$2"; }
    fi
    case "$ASUS_ARCH" in aarch64) ZSETUP_ARCH=aarch64 ;; armv7l) ZSETUP_ARCH=armv7 ;; *) return 2 ;; esac
    bootstrap_arch || return $?
    native_metadata=$(ddnsto_asus_mktemp "$ASUS_STATE") || return 12
    native_metadata_rc=0
    fetch_bootstrap_metadata https "$native_metadata/stable" "$native_metadata/SHA256SUMS" || native_metadata_rc=$?
    rm -f "$native_metadata/stable" "$native_metadata/SHA256SUMS"
    rmdir "$native_metadata" || return 12
    [ "$native_metadata_rc" = 0 ] || return "$native_metadata_rc"
    case "$EXPECTED_SHA256" in ''|*[!0-9a-f]*) return 11 ;; esac
    [ "${#EXPECTED_SHA256}" = 64 ] || return 11
    native_cache=$ASUS_STATE/native-$RESCUE_VERSION-$ZSETUP_ARCH
    ddnsto_asus_private_dir "$native_cache" || return 12
    ASUS_ZSETUP=$native_cache/zsetup
    if [ -e "$ASUS_ZSETUP" ] || [ -L "$ASUS_ZSETUP" ]; then
        ddnsto_asus_safe_file "$ASUS_ZSETUP" && [ -x "$ASUS_ZSETUP" ] &&
            [ "$(ddnsto_asus_hash "$ASUS_ZSETUP")" = "$EXPECTED_SHA256" ] || return 11
        return 0
    fi
    native_dir=$(ddnsto_asus_mktemp "$native_cache") || return 12
    native_code=0
    ddnsto_asus_transport "https://fw.koolcenter.com/binary/zsetup/$RESCUE_VERSION/zsetup-linux-$ZSETUP_ARCH" "$native_dir/zsetup" 16777216 || native_code=11
    if [ "$native_code" = 0 ]; then
        [ "$(ddnsto_asus_hash "$native_dir/zsetup")" = "$EXPECTED_SHA256" ] || native_code=11
    fi
    if [ "$native_code" = 0 ]; then
        chmod 700 "$native_dir/zsetup" && (cd "$native_cache" && mv -f "$native_dir/zsetup" .) || native_code=12
    fi
    rm -f "$native_dir/zsetup"
    rmdir "$native_dir" || return 12
    return "$native_code"
}

ddnsto_asus_fetch() {
    ASUS_FETCH_FAILURE=E_DOWNLOAD
    package_facts=$(ddnsto_asus_package "$ASUS_CHANNEL") || return 2
    set -- "$1" $package_facts
    asus_output=$1 asus_url=$2 asus_size=$5 asus_digest=$6
    if [ "$ASUS_CHANNEL" = armsoft ]; then
        # Explicitly approved Linux 2.6 compatibility path. Never unverified
        # execution or silent fallback after a modern native download fails.
        ddnsto_asus_transport "$asus_url" "$asus_output" "$asus_size" || return 11
        [ "$(wc -c < "$asus_output")" -eq "$asus_size" ] &&
            [ "$(ddnsto_asus_hash "$asus_output")" = "$asus_digest" ] || { ASUS_FETCH_FAILURE=E_PACKAGE_CHANGED; return 11; }
    else
        ddnsto_asus_native || { ASUS_FETCH_FAILURE=E_INSTALL_TOOL; return 11; }
        # The pinned native verifies digest AND exact size before publication.
        # No copy/privilege boundary follows this call: do not rehash the same
        # private file with a second implementation. Bootstrap trust and the
        # package-content validation in ddnsto_asus_extract remain unchanged.
        # Do not expose arbitrary native stderr. Classify its fixed integrity
        # diagnostic; only bounded static advice reaches the user/events.
        if asus_fetch_message=$("$ASUS_ZSETUP" download -o "$asus_output" --sha256 "$asus_digest" \
            --size "$asus_size" --max-bytes "$asus_size" --min-free-bytes 8388608 "$asus_url" 2>&1); then
            unset asus_fetch_message
        else
            case "$asus_fetch_message" in *'integrity check failed'*) ASUS_FETCH_FAILURE=E_PACKAGE_CHANGED ;; esac
            unset asus_fetch_message
            return 11
        fi
    fi
}

ddnsto_asus_ensure() {
    ddnsto_asus_preflight || return $?
    mkdir -m 700 "$ASUS_STATE/install.lock" 2>/dev/null || {
        ddnsto_flow_error E_BUSY '另一安装或恢复任务持有华硕安装锁' '请确认任务结束后再处理残留锁'; return 16;
    }
    ASUS_CANCEL=$ASUS_STATE/install.lock/cancel
    asus_cancel_rc=0 asus_worker= asus_worker_rc=0
    # Cancel at transaction checkpoints, then join recovery. Killing only an
    # intermediate shell can orphan its installer or release the lock too early.
    trap 'asus_cancel_rc=129; : > "$ASUS_CANCEL"' HUP
    trap 'asus_cancel_rc=130; : > "$ASUS_CANCEL"' INT
    trap 'asus_cancel_rc=143; : > "$ASUS_CANCEL"' TERM
    ddnsto_asus_ensure_locked &
    asus_worker=$!
    while :; do
        asus_worker_rc=0
        wait "$asus_worker" || asus_worker_rc=$?
        kill -0 "$asus_worker" 2>/dev/null || break
    done
    trap - HUP INT TERM
    rm -f "$ASUS_CANCEL"
    rmdir "$ASUS_STATE/install.lock" || return 16
    [ "$asus_cancel_rc" = 0 ] || return "$asus_cancel_rc"
    return "$asus_worker_rc"
}


installer_dispatch ddnsto "$@"
ZSETUP_PRIVATE_ROOT_PROGRAM
}

bootstrap_and_run() {
    status "[1/4] Checking zsetup..."
    # bootstrap_zsetup_path isolates cleanup traps in a subprocess; retain the
    # selected architecture in this shell for installer-mode context.
    bootstrap_arch || return $?
    ACTIVE_ZSETUP=$(bootstrap_zsetup_path) || {
        bootstrap_rc=$?
        ddnsto_flow_error E_BOOTSTRAP 'zsetup 最新稳定版下载、校验或缓存检查失败，尚未安装客户端' '请检查下载连通性、系统时间及缓存权限；不要删除客户端配置' || :
        return "$bootstrap_rc"
    }
    status "      $("$ACTIVE_ZSETUP" --version) is ready"
    ZSETUP_BIN=$ACTIVE_ZSETUP
    ZSETUP_SOURCE_BASES=${ZSETUP_SOURCE_BASES:-$DIRECT_PRIMARY_BASES}
    ZSETUP_SOURCE_FALLBACK=${ZSETUP_SOURCE_FALLBACK-$DIRECT_FALLBACK_BASE}
    export ZSETUP_BIN ZSETUP_ARCH ZSETUP_SOURCE_BASES ZSETUP_SOURCE_FALLBACK
    installer_dispatch ddnsto "$@"
}

# installer_dispatch parses shared options before this business preflight.
ddnsto_entry_install() {
    case "${1:-}" in --help|-h) ddnsto_usage; return 0 ;; esac
    ddnsto_parse_args "$@" || return $?
    if [ "${ZSETUP_INSTALLER_MODE:-0}" = 1 ] && [ "$PLAN_ONLY" = 0 ]; then
        os=${ZSETUP_OS:-$("$ZSETUP_BIN" context get os)}
        package_manager=${ZSETUP_PACKAGE_MANAGER:-$("$ZSETUP_BIN" context get package_manager)}
        ddnsto_detect_platform || return $?
    else
        ddnsto_local_platform || return $?
    fi
    if [ "$ACTION" = doctor ]; then ddnsto_doctor_entry; return $?; fi
    ddnsto_validate_platform_options || return $?
    ddnsto_business_environment_preflight || return $?
    if [ "$ACTION" = ensure ] && [ "$PLAN_ONLY" = 0 ]; then
        if [ "$detected_platform" = synology ] && [ "$(id -u)" != 0 ]; then
            # Recommendation entry is already a verified private file. DSM
            # administrators authorize the same file; never download it again.
            [ -f "$0" ] && command -v sudo >/dev/null 2>&1 || {
                ddnsto_flow_error E_PRIVILEGE '群晖自动安装需要管理员权限及本地脚本文件' '请 sudo -i 后重新执行控制台命令'; return 2;
            }
            printf '%s\n' 'DDNSTO：需要 DSM 管理员权限，请按提示输入当前用户的密码。' >&2
            sudo -v || {
                ddnsto_flow_error E_PRIVILEGE '未取得 DSM 管理员授权，尚未修改套件' '请在交互式 SSH 终端输入当前管理员密码，或 sudo -i 后重试'; return 2;
            }
            sudo -n -- sh "$0" "$@"
            return $?
        fi
        ddnsto_ensure_entry "$@"
        return $?
    fi
    if [ "$REQUESTED_METHOD" = docker ]; then
        if [ "$PLAN_ONLY" = 1 ]; then ddnsto_docker_plan
        elif [ "$ACTION" = status ]; then ddnsto_docker_lifecycle
        else ddnsto_docker_locked; fi
        return $?
    fi
    if [ "$PLAN_ONLY" = 1 ]; then ddnsto_plan; return $?; fi
    if [ "$detected_platform" = synology ]; then
        if [ "$ACTION" = status ]; then ddnsto_synology_status; return $?; fi
        ddnsto_synology_entry
        return $?
    fi
    case "$detected_platform" in linux|openwrt) ;; *) ddnsto_error 'native installation unavailable for this device'; return 2 ;; esac
    if [ "$detected_platform" = linux ] && [ "${ZSETUP_INSTALLER_MODE:-0}" = 1 ] && ddnsto_process_needed; then
        ddnsto_install "$@"
        return $?
    fi
    case "$ACTION" in
        status|start|stop|restart|repair|configure|uninstall)
            if [ "$detected_platform" = openwrt ]; then
                if [ "$ACTION" = status ]; then ddnsto_openwrt_local
                else ddnsto_machine_locked ddnsto_openwrt_local; fi
                return $?
            fi
            if [ "${ZSETUP_INSTALLER_MODE:-0}" != 1 ]; then
                bootstrap_and_run "$@"
                return $?
            fi
            ddnsto_managed_native || return $?
            ddnsto_managed_action
            return $? ;;
    esac
    # Preserve shared directory choices when bootstrap dispatches a second time.
    ZSETUP_INSTALL_SCOPE=${installer_scope:-system}
    ZSETUP_INSTALL_PREFIX=${installer_prefix:-}
    [ -z "${installer_work_dir:-}" ] || ZSETUP_WORK_DIR=$installer_work_dir
    export ZSETUP_INSTALL_SCOPE ZSETUP_INSTALL_PREFIX
    [ -z "${ZSETUP_WORK_DIR:-}" ] || export ZSETUP_WORK_DIR
    if [ "${ZSETUP_INSTALLER_MODE:-0}" = 1 ]; then
        ddnsto_install "$@"
    else
        bootstrap_and_run "$@"
    fi
}

main() {
    case "${1:-}" in --help|-h) ddnsto_usage; return 0 ;; esac
    if [ "${0##*/}" = setup_ddnsto.sh ]; then
        [ "$#" -ge 1 ] && [ -n "$1" ] || { ddnsto_error 'Usage: setup_ddnsto.sh TOKEN'; return 2; }
        setup_token=$1; shift
        set -- --token "$setup_token" "$@"
    fi
    installer_dispatch ddnsto-entry "$@"
}
main "$@"
