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
