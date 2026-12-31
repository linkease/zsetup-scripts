# Desktop GUI handoff runs before the retired CLI/native bootstrap.
ddnsto_gui_macos() (
    set -eu
    umask 077
    gui_plan=0
    while [ "$#" -gt 0 ]; do
        case "$1" in
            --token|--token-file) [ "$#" -ge 2 ] || exit 2; shift 2 ;;
            --env) [ "$#" -ge 2 ] && [ "$2" = production ] || { printf '%s\n' 'MyGO GUI稳定版不能代替指定的测试业务环境。请使用已确认支持该环境的GUI通道。' >&2; exit 2; }; shift 2 ;;
            --action) [ "$#" -ge 2 ] && [ "$2" = ensure ] || { printf '%s\n' '桌面GUI不执行旧CLI服务管理动作；原服务保持不变。' >&2; exit 2; }; shift 2 ;;
            --plan) gui_plan=1; shift ;;
            --help|-h) printf '%s\n' 'MyGO GUI：下载稳定版、校验SHA256及Apple签名/公证，然后打开DMG。使用--plan只查看步骤。'; exit 0 ;;
            --) shift ;;
            *) printf '%s\n' '桌面GUI不接受CLI版本、路径或服务参数；请不带这些参数重试。已有安装保持不变。' >&2; exit 2 ;;
        esac
    done
    gui_arch=$(uname -m)
    case "$gui_arch" in
        arm64|aarch64) gui_arch=arm64 ;;
        x86_64|amd64)
            if [ "$(sysctl -in sysctl.proc_translated 2>/dev/null || :)" = 1 ]; then gui_arch=arm64; else gui_arch=amd64; fi ;;
        *) printf '%s\n' 'MyGO GUI仅支持Intel和Apple Silicon Mac。' >&2; exit 2 ;;
    esac
    printf '%s\n' "[1/4] MyGO GUI：macOS/${gui_arch}，读取当前稳定版。" 'GUI使用自己的登录/扫码流程，不传递CLI Token，不停止或迁移已有CLI服务。'
    if [ "$gui_plan" = 1 ]; then printf '%s\n' '计划：HTTPS下载 → SHA256/Developer ID/Gatekeeper校验 → 打开DMG → 拖入应用程序 → 启动DDNSTO并登录。'; exit 0; fi
    for gui_tool in curl plutil shasum codesign spctl hdiutil open; do
        command -v "$gui_tool" >/dev/null 2>&1 || { printf '%s\n' "缺少系统工具：${gui_tool}；请从https://web.ddnsto.com/手动下载MyGO GUI。" >&2; exit 2; }
    done
    gui_dir=$(mktemp -d "${TMPDIR:-/tmp}/ddnsto-gui.XXXXXX")
    gui_keep=0; gui_mounted=0
    gui_cleanup() {
        if [ "$gui_mounted" = 1 ]; then
            if ! hdiutil detach "$gui_dir/mount" >/dev/null 2>&1; then
                printf '%s\n' "校验挂载未能退出，请手动弹出：$gui_dir/mount" >&2
                return
            fi
        fi
        if [ "$gui_keep" = 0 ]; then rm -rf -- "$gui_dir"; fi
    }
    trap gui_cleanup EXIT
    trap 'exit 130' INT
    trap 'exit 143' TERM
    gui_base=https://fw.koolcenter.com/binary/ddnsto/gui
    gui_fetch() {
        curl -qfsSL --proto '=https' --proto-redir '=https' --max-redirs 3 \
            --connect-timeout 15 --max-time 600 --max-filesize "$3" -o "$2" "$1" &&
            [ "$(wc -c < "$2" | tr -d ' ')" -le "$3" ]
    }
    gui_fetch "$gui_base/latest.json" "$gui_dir/latest.json" 65536 || { printf '%s\n' '稳定版清单下载失败，未打开安装包。请检查网络后重试。' >&2; exit 11; }
    [ "$(plutil -extract schema raw -o - "$gui_dir/latest.json")" = 1 ] || exit 11
    gui_version=$(plutil -extract platforms.macos.version raw -o - "$gui_dir/latest.json")
    printf '%s\n' "$gui_version" | grep -Eq '^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$' || exit 11
    gui_name="ddnsto-$gui_version-darwin-$gui_arch.dmg"
    gui_path=$(plutil -extract "platforms.macos.downloads.$gui_arch.dmg" raw -o - "$gui_dir/latest.json")
    [ "$gui_path" = "$gui_version/$gui_name" ] || { printf '%s\n' '稳定版下载路径不匹配，未打开安装包。' >&2; exit 11; }
    printf '%s\n' "[2/4] 正在下载MyGO GUI ${gui_version}；请稍候。"
    gui_fetch "$gui_base/$gui_version/SHA256SUMS" "$gui_dir/SHA256SUMS" 65536 || exit 11
    gui_fetch "$gui_base/$gui_path" "$gui_dir/$gui_name" 536870912 || exit 11
    gui_expected=$(awk -v name="$gui_name" '$2 == name {print $1; count++} END {if (count != 1) exit 1}' "$gui_dir/SHA256SUMS") || exit 11
    printf '%s\n' "$gui_expected" | grep -Eq '^[0-9a-f]{64}$' || exit 11
    gui_actual=$(shasum -a 256 "$gui_dir/$gui_name"); gui_actual=${gui_actual%% *}
    [ "$gui_actual" = "$gui_expected" ] || { printf '%s\n' 'SHA256校验失败，未打开安装包；请勿运行此文件。' >&2; exit 11; }
    printf '%s\n' '[3/4] 正在验证Apple Developer ID签名及Gatekeeper公证状态。'
    gui_verify_code() {
        codesign --verify --deep --strict "$1" &&
        codesign -dv "$1" 2>&1 | grep -qx 'TeamIdentifier=D2MQN93RPN'
    }
    hdiutil verify "$gui_dir/$gui_name" >/dev/null || exit 11
    gui_verify_code "$gui_dir/$gui_name" || { printf '%s\n' 'Apple签名或发布者校验失败。' >&2; exit 11; }
    spctl --assess --type open --context context:primary-signature "$gui_dir/$gui_name" || exit 11
    mkdir "$gui_dir/mount"
    hdiutil attach -readonly -nobrowse -mountpoint "$gui_dir/mount" "$gui_dir/$gui_name" >/dev/null || exit 11
    gui_mounted=1
    set -- "$gui_dir/mount/"*.app
    [ "$#" = 1 ] && [ -d "$1" ] && [ ! -L "$1" ] || exit 11
    gui_verify_code "$1" && gui_verify_code "$1/Contents/Resources/ddnsto-core" || exit 11
    spctl --assess --type execute "$1" || exit 11
    hdiutil detach "$gui_dir/mount" >/dev/null || exit 11
    gui_mounted=0
    gui_keep=1
    if [ "$(stat -f '%Su' /dev/console)" = "$(id -un)" ] && [ "$(id -u)" != 0 ]; then
        open "$gui_dir/$gui_name" || { printf '%s\n' "打开失败；已校验安装包保留在：$gui_dir/$gui_name" >&2; exit 12; }
        printf '%s\n' '[4/4] GUI_INSTALLER_OPENED：已打开DMG。请将DDNSTO拖入“应用程序”，再从“应用程序”启动DDNSTO。'
    else
        printf '%s\n' '[4/4] GUI_DOWNLOADED：当前不是Mac图形登录用户，无法代为打开窗口。请由登录用户打开以下安装包并拖入“应用程序”。'
    fi
    printf '%s\n' "安装包：$gui_dir/$gui_name" '下一步：启动DDNSTO，按界面完成登录/扫码连接；确认GUI显示连接状态后再验收。' \
        '此时仅完成下载校验/安装程序交接，不代表已安装或登录成功。安装完成后可删除本次临时安装包目录。'
)
case "$(uname -s)" in
    Darwin) ddnsto_gui_macos "$@"; exit "$?" ;;
    MINGW*|MSYS*|CYGWIN*)
        printf '%s\n' '请在Windows PowerShell运行https://run.ddnsto.com/install.ps1，继续自动下载、校验和打开MyGO GUI安装器。' >&2
        exit 2 ;;
esac
