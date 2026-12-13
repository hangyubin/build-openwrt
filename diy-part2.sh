#!/bin/bash

SOURCE="$1"

# ===== Argon 主题（通用）=====
git clone --depth=1 https://github.com/jerrykuku/luci-theme-argon.git package/luci-theme-argon
sed -i 's/luci-theme-bootstrap/luci-theme-argon/g' feeds/luci/collections/luci/Makefile 2>/dev/null || true

case "$SOURCE" in
  openwrt)
    # ===== AdGuardHome =====
    git clone --depth=1 https://github.com/kenzok78/luci-app-adguardhome.git package/luci-app-adguardhome

    # ===== PassWall =====
    rm -rf feeds/packages/net/{xray-core,v2ray-geodata,sing-box}
    rm -rf feeds/luci/applications/luci-app-passwall
    git clone --depth=1 https://github.com/Openwrt-Passwall/openwrt-passwall-packages package/passwall-packages
    git clone --depth=1 https://github.com/Openwrt-Passwall/openwrt-passwall package/passwall-luci
    if [ -f package/passwall-packages/xray-core/Makefile ]; then
    sed -i 's|PKG_BUILD_DEPENDS:=golang/host|PKG_BUILD_DEPENDS:=golang1.27/host|' package/passwall-packages/xray-core/Makefile
    echo "已修改 xray-core Makefile 依赖为 golang1.27/host"
fi
    sed -i 's/default y if aarch64||x86_64/default n/' package/passwall-luci/luci-app-passwall/Makefile 2>/dev/null || true

    # ===== MosDNS =====
    rm -rf feeds/packages/net/v2ray-geodata
    git clone --depth=1 https://github.com/sbwml/luci-app-mosdns -b v5 package/mosdns
    git clone --depth=1 https://github.com/sbwml/v2ray-geodata package/v2ray-geodata

    ./scripts/feeds install luci-app-mosdns
    ./scripts/feeds install luci-app-passwall
    ./scripts/feeds install luci-app-adguardhome
    ;;

  immortalwrt)
    # ImmortalWrt 自带部分插件，跳过重复克隆
    # 按需补充 ImmortalWrt 缺失的包
    if [ ! -d "feeds/luci/applications/luci-app-adguardhome" ]; then
      git clone --depth=1 https://github.com/kenzok78/luci-app-adguardhome.git package/luci-app-adguardhome
    fi
    ./scripts/feeds install luci-app-adguardhome 2>/dev/null || true
    ;;

  lede)
    # LEDE 的 feeds 结构与 OpenWrt 不同，按实际包名调整
    git clone --depth=1 https://github.com/kenzok78/luci-app-adguardhome.git package/luci-app-adguardhome
    git clone --depth=1 https://github.com/sbwml/luci-app-mosdns -b v5 package/mosdns
    ./scripts/feeds install luci-app-adguardhome 2>/dev/null || true
    ./scripts/feeds install luci-app-mosdns 2>/dev/null || true
    ;;
esac

./scripts/feeds install luci-theme-argon 2>/dev/null || true
