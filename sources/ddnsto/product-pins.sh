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
