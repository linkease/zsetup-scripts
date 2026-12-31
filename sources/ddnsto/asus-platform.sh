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

# Modern packages use reviewed immutable version/revision paths.
# Legacy armsoft keeps its separately reviewed source and version.
# Output: URL, plugin version, .valid marker, byte size, SHA-256.
ddnsto_asus_version() {
    case "$1" in
        armsoft) printf '%s\n' 4.2.8 ;;
        rogsoft|mtksoft|ipq32soft|ipq64soft|qcasoft) printf '%s\n' 4.2.10 ;;
        *) return 2 ;;
    esac
}

ddnsto_asus_package() (
    case "$1" in
        rogsoft) marker=hnd size=1824170 sha=b60bd94c7d485d5fa1070ac272db73e9fa2a2550df799ed5852e08878de5b7d5 ;;
        armsoft) marker=arm384 size=3430887 sha=8e0ff71269b8ba8674427896310d99309d97eae92b007d97cb968eb1d880664d ;;
        mtksoft) marker=mtk size=1824170 sha=ae0ab8ad674828362f72aebf099f3c1260fb3511fc9237de2554c9f558e1539d ;;
        ipq32soft) marker=ipq32 size=1824170 sha=53e51c07113524bb7150937c52a0a1da99e67d3094ef87cc5b5f1e5abc2a2f66 ;;
        ipq64soft) marker=ipq64 size=1824169 sha=75e7927a35b56584b0804c0778151d15eb749f69880cc816f2f4e822b66146b2 ;;
        qcasoft) marker=qca size=1824169 sha=c5f00714859c50de1c46acf625dfa5614a81407077ad993d035def5535d7b6cb ;;
        *) return 2 ;;
    esac
    version=$(ddnsto_asus_version "$1") || return 2
    case "$1" in
        armsoft) url="https://asusgo.koolcenter.com/armsoft/ddnsto/ddnsto.tar.gz" ;;
        *) url="https://fw.koolcenter.com/binary/ddnsto/merlin/$1/$version/r1/ddnsto.tar.gz" ;;
    esac
    printf '%s\n' "$url" "$version" "$marker" "$size" "$sha"
)
