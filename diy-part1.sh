#!/bin/bash
# 修改默认 LAN IP（按需调整）
sed -i 's/192.168.1.1/192.168.1.1/g' package/base-files/files/bin/config_generate
