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
        openwrt/lite/4.2.2/ddnsto_aarch64.ipk) printf '%s %s\n' 795542 1478656 ;;
        openwrt/lite-apk/4.2.2/ddnsto_aarch64.apk) printf '%s %s\n' 794329 1478656 ;;
        openwrt/lite/4.2.2/ddnsto_arm.ipk) printf '%s %s\n' 738219 774144 ;;
        openwrt/lite-apk/4.2.2/ddnsto_arm.apk) printf '%s %s\n' 738445 774144 ;;
        openwrt/lite/4.2.2/ddnsto_mipsel.ipk) printf '%s %s\n' 824105 864256 ;;
        openwrt/lite-apk/4.2.2/ddnsto_mipsel.apk) printf '%s %s\n' 824083 864256 ;;
        openwrt/lite/4.2.2/ddnsto_x86_64.ipk) printf '%s %s\n' 744476 774144 ;;
        openwrt/lite-apk/4.2.2/ddnsto_x86_64.apk) printf '%s %s\n' 744342 774144 ;;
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
        openwrt/luci-app-ddnsto.ipk) printf '%s %s\n' 75316 327680 ;;
        openwrt/luci-i18n-ddnsto-zh-cn.ipk) printf '%s %s\n' 1410 40960 ;;
        openwrt/luci-app-ddnsto.apk) printf '%s %s\n' 74883 344064 ;;
        openwrt/luci-i18n-ddnsto-zh-cn.apk) printf '%s %s\n' 1290 57344 ;;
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
        openwrt:zig) printf '%s\n' 4.2.2 ;;
        openwrt:standard|openwrt:lite) printf '%s\n' 4.2.8 ;;
        *) printf '%s\n' 'DDNSTO: unknown pinned variant' >&2; return 11 ;;
    esac
}

ddnsto_pinned_sha() {
    case "$1" in
        openwrt/lite/4.2.2/ddnsto_aarch64.ipk) printf '%s\n' 4f1542dc9e8f14a2da69800190e2d2b5f20288c96c2067eb1ada62e9d9999d0c ;;
        openwrt/lite-apk/4.2.2/ddnsto_aarch64.apk) printf '%s\n' fa8715e298357b1f194fd303b7bc53fe97fc2d62847099c8942fb1d833c44bba ;;
        openwrt/lite/4.2.2/ddnsto_arm.ipk) printf '%s\n' 3ccdc5100c4e43e7a75a6fd1cbfd5718e8ba7fce40ac4626da83487db2f3ea96 ;;
        openwrt/lite-apk/4.2.2/ddnsto_arm.apk) printf '%s\n' a0d748be8936b8515a4a83e624529ee9873728c434b44e330e03159e2f7fd4b4 ;;
        openwrt/lite/4.2.2/ddnsto_mipsel.ipk) printf '%s\n' 22df2e1f8c9238e861954778d9b48f149660ee7b0fd8639b1e73731454209fbe ;;
        openwrt/lite-apk/4.2.2/ddnsto_mipsel.apk) printf '%s\n' 34cf69a86b7c22993e974d54b973ad65eda9a81b59b79a77eff68140bf3f421d ;;
        openwrt/lite/4.2.2/ddnsto_x86_64.ipk) printf '%s\n' 1434d56a8122d4fdb470a744a512373741307631fabde0a31e37733984461ca4 ;;
        openwrt/lite-apk/4.2.2/ddnsto_x86_64.apk) printf '%s\n' 291a24cb1e8e821f127ad08249bcfbc1517501189b895fbad261c950e2aa0abf ;;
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
        openwrt/luci-app-ddnsto.apk) printf '%s\n' edd733e46d476b688da2dc046f6d87eee5365c72b1be34c82c6b9f5ef4b87a18 ;;
        openwrt/luci-app-ddnsto.ipk) printf '%s\n' 702828cdfc1cf2e33dc1b2894ec69a49f1739dfd3ece8948da0d093c6348d123 ;;
        openwrt/luci-i18n-ddnsto-zh-cn.apk) printf '%s\n' dbb3b6d2176f1c223e82ca46e6be4fda50ff30f449c9302be3382eb6162d8e2d ;;
        openwrt/luci-i18n-ddnsto-zh-cn.ipk) printf '%s\n' fff0850c893a75eb597d9e60cada9350caf5bc22219628a8c212f79f82e90679 ;;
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
        aarch64) printf '%s\n' f03976ccff955042beadbfe4e839474854bad714e9eb6dc5d54268d29855f055 ;;
        arm|armv7) printf '%s\n' 7adffae9dae7d6b88329fdd64943fadd2f8835f0ac5027249a8c9e7e51462343 ;;
        mipsel) printf '%s\n' 91910159171ce6dd52f65aa60911ee8ea85f22490040607b511ade11b502a2a4 ;;
        x86_64) printf '%s\n' cc85bdf8c8338d9340c3e1ff7ae47bd8425170fe6a9172c40baa9746c87f2c6e ;;
        *) return 11 ;;
    esac
}
