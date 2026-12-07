#!/bin/bash

# ===== 1. Argon 主题 =====
# Argon 3.0 已内置配置界面，无需 luci-app-argon-config
git clone --depth=1 https://github.com/jerrykuku/luci-theme-argon.git package/luci-theme-argon

# ===== 2. AdGuardHome =====
git clone --depth=1 https://github.com/kenzok8/luci-app-adguardhome.git package/luci-app-adguardhome

# ===== 3. PassWall（官方推荐方法2）=====
# 移除 feeds 自带的旧核心，避免冲突
rm -rf feeds/packages/net/{xray-core,v2ray-geodata,sing-box,chinadns-ng,dns2socks,hysteria,ipt2socks,microsocks,naiveproxy,shadowsocks-rust,shadowsocksr-libev,simple-obfs,tcping,v2ray-plugin,xray-plugin,geoview,shadow-tls,smartdns}
rm -rf feeds/luci/applications/luci-app-passwall
git clone --depth=1 https://github.com/Openwrt-Passwall/openwrt-passwall-packages package/passwall-packages
git clone --depth=1 https://github.com/Openwrt-Passwall/openwrt-passwall package/passwall-luci

# ===== 4. MosDNS（官方快照适配）=====
# OpenWrt 25.12 需要 Go 1.25+，替换 feeds 中的旧版 Golang
rm -rf feeds/packages/lang/golang
git clone https://github.com/OpenListTeam/packages_lang_golang -b 27.x feeds/packages/lang/golang
# 移除 feeds 中的旧版 v2ray-geodata
rm -rf feeds/packages/net/v2ray-geodata
git clone https://github.com/sbwml/luci-app-mosdns -b v5 package/mosdns
git clone https://github.com/sbwml/v2ray-geodata package/v2ray-geodata

# ===== 5. 重新索引新克隆的包 =====
./scripts/feeds install -a
