#!/bin/bash

# ===== 1. Argon 主题 =====
git clone --depth=1 https://github.com/jerrykuku/luci-theme-argon.git package/luci-theme-argon

# 将默认主题从 bootstrap 替换为 argon
sed -i 's/luci-theme-bootstrap/luci-theme-argon/g' feeds/luci/collections/luci/Makefile

# ===== 2. AdGuardHome =====
git clone --depth=1 https://github.com/kenzok78/luci-app-adguardhome.git package/luci-app-adguardhome

# ===== 3. PassWall =====
# 只移除与 PassWall 真正冲突的旧核心
rm -rf feeds/packages/net/{xray-core,v2ray-geodata,sing-box}
rm -rf feeds/luci/applications/luci-app-passwall
git clone --depth=1 https://github.com/Openwrt-Passwall/openwrt-passwall-packages package/passwall-packages
git clone --depth=1 https://github.com/Openwrt-Passwall/openwrt-passwall package/passwall-luci

# 强制关闭 x86_64 上默认开启的 Rust 客户端，避免数小时编译
sed -i 's/default y if aarch64||x86_64/default n/' package/passwall-luci/luci-app-passwall/Makefile 2>/dev/null || true

# ===== 4. MosDNS（不替换官方 Golang）=====
rm -rf feeds/packages/net/v2ray-geodata
git clone --depth=1 https://github.com/sbwml/luci-app-mosdns -b v5 package/mosdns
git clone --depth=1 https://github.com/sbwml/v2ray-geodata package/v2ray-geodata

# ===== 5. 只安装新克隆的包，避免重复 install -a 把删除的旧包拉回来 =====
./scripts/feeds install luci-app-mosdns
./scripts/feeds install luci-app-passwall
./scripts/feeds install luci-app-adguardhome
./scripts/feeds install luci-theme-argon
