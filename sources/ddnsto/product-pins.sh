# Generated from templates/product-pins.sh.in and platform-releases.json; edit those sources, then run scripts/build-entrypoints.py.
# Maintained product metadata; embedded in install.sh, never fetched at runtime.
# HTTPS bytes verified 2026-11-03; see docs/ddnsto-artifacts-2026-11-03.json.
# OpenWrt installs standard or Zig; lite URLs contain the pinned Zig product.
# Size metadata is audited per artifact, never inferred from the channel name.

ddnsto_process_product_metadata() {
    PROCESS_VARIANT=$1
    case "$1:$arch" in
        standard:x86_64|standard:aarch64)
            PROCESS_VERSION=$(ddnsto_pinned_version standard linux) || return 11
            PROCESS_PRODUCT_PATH="linux-binary/ddnsto-standard-$PROCESS_VERSION.tar.gz"
            PROCESS_DIGEST=$(ddnsto_pinned_sha "$PROCESS_PRODUCT_PATH") || return 11
            PROCESS_DOWNLOAD_BYTES=16825320
            case "$arch" in
                x86_64) PROCESS_EXPANDED_BYTES=4565772 ;;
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
        openwrt/standard/4.2.9/ddnsto_aarch64.ipk) printf '%s %s\n' 4455874 11190272 ;;
        openwrt/standard/4.2.9/ddnsto_arm.ipk) printf '%s %s\n' 3913647 4042752 ;;
        openwrt/standard/4.2.9/ddnsto_mipsel.ipk) printf '%s %s\n' 3916825 4055040 ;;
        openwrt/standard/4.2.9/ddnsto_x86_64.ipk) printf '%s %s\n' 4298518 4419584 ;;
        openwrt/standard-apk/4.2.9/ddnsto_aarch64.apk) printf '%s %s\n' 4435495 11210752 ;;
        openwrt/standard-apk/4.2.9/ddnsto_arm.apk) printf '%s %s\n' 3917327 4063232 ;;
        openwrt/standard-apk/4.2.9/ddnsto_mipsel.apk) printf '%s %s\n' 3919278 4075520 ;;
        openwrt/standard-apk/4.2.9/ddnsto_x86_64.apk) printf '%s %s\n' 4301149 4440064 ;;
        openwrt/luci/4.2.8-r4/r1/luci-app-ddnsto.ipk) printf '%s %s\n' 93124 393216 ;;
        openwrt/luci/4.2.8-r4/r1/luci-i18n-ddnsto-zh-cn.ipk) printf '%s %s\n' 1484 40960 ;;
        openwrt/luci/4.2.8-r4/r1/luci-app-ddnsto.apk) printf '%s %s\n' 92649 405504 ;;
        openwrt/luci/4.2.8-r4/r1/luci-i18n-ddnsto-zh-cn.apk) printf '%s %s\n' 1294 53248 ;;
        *) return 11 ;;
    esac
}
ddnsto_recommended_version() {
    case "$1" in
        linux) printf '%s\n' 4.2.10 ;;
        openwrt) printf '%s\n' 4.2.9 ;;
        synology) printf '%s\n' 4.2.10 ;;
        asus)
            [ -n "${ASUS_CHANNEL:-}" ] || ddnsto_asus_facts || return $?
            ddnsto_asus_version "$ASUS_CHANNEL" ;;
        *) return 11 ;;
    esac
}

ddnsto_pinned_version() {
    case "${2:-openwrt}:$1" in
        linux:standard) printf '%s\n' 4.2.10 ;;
        openwrt:zig) printf '%s\n' 4.2.9 ;;
        openwrt:standard) printf '%s\n' 4.2.9 ;;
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
        linux-binary/ddnsto-standard-4.2.10.tar.gz) printf '%s\n' 38f81aabf90b11fc3878825e9ac3dcca3df92e622e882f6786363bc20d8a5bb2 ;;
        openwrt/luci/4.2.8-r4/r1/luci-app-ddnsto.apk) printf '%s\n' 9abdb6f89b745019ba971768b48754996c253d6d66068e5feb458f97c75cc180 ;;
        openwrt/luci/4.2.8-r4/r1/luci-app-ddnsto.ipk) printf '%s\n' 514862971d3db40be5c0561c608cd30a629e5bf4ca136989ada59f381368c727 ;;
        openwrt/luci/4.2.8-r4/r1/luci-i18n-ddnsto-zh-cn.apk) printf '%s\n' 39ef34c34e20e21a7ae1b92f87f706e6cc2c4c7ac0bd6bfa9435820be5319903 ;;
        openwrt/luci/4.2.8-r4/r1/luci-i18n-ddnsto-zh-cn.ipk) printf '%s\n' 1d2ae00afce28d0299bd927302e6db01fc6bc722840be07b0097d1704c449572 ;;
        openwrt/standard-apk/4.2.9/ddnsto_aarch64.apk) printf '%s\n' 86991a9dfda9feed5f0b948e5bb839149b4f93adc50a7c0fcfea6a6bd8af2be9 ;;
        openwrt/standard-apk/4.2.9/ddnsto_arm.apk) printf '%s\n' 7becf445761399f3b91b9c83a78cdd39d1f66e41347b74406048ac203d3a0f12 ;;
        openwrt/standard-apk/4.2.9/ddnsto_mipsel.apk) printf '%s\n' 3023db820e935764b2ba5a3c02679228861fa6147834dc01fce60a141a722969 ;;
        openwrt/standard-apk/4.2.9/ddnsto_x86_64.apk) printf '%s\n' 7749b1148809d1733ee201661cd2661920b148585f8c3ac1f07ef1ac4afe88d5 ;;
        openwrt/standard/4.2.9/ddnsto_aarch64.ipk) printf '%s\n' a9047c9161d0835b959a7d639c5030c318f3e34f670e4c15fb702e4b35092a7e ;;
        openwrt/standard/4.2.9/ddnsto_arm.ipk) printf '%s\n' ad7e92033a28675dd86ff476f6c7c8c05b570d26e6fa28d3886b44f4c70ed2de ;;
        openwrt/standard/4.2.9/ddnsto_mipsel.ipk) printf '%s\n' f5121aea159d8cfda808b704de52f9b236c760f3cdba2089834e97bc8413db98 ;;
        openwrt/standard/4.2.9/ddnsto_x86_64.ipk) printf '%s\n' c8b3826453efb33fbb6878d710abbf9fc6e864ffa2c374d39fd7f235befbc98e ;;
        *) printf '%s\n' "DDNSTO: no pinned artifact for $1; use a reviewed newer installer" >&2; return 11 ;;
    esac
}

# Exact reviewed product identities also cover packed binaries without readable
# assignment markers. This is capability evidence, not a version-string bypass.
ddnsto_linux_assignment_sha() {
    case "${arch:-}" in
        x86_64) printf '%s\n' 9de5de5a883193944e57e557a1bd1933edbfc706645c7c572f1ca5129412c466 ;;
        aarch64) printf '%s\n' 5de98826eee7a3345a4eecf132abdb0ea9fff8fe482056e84630db3de6a1c077 ;;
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
