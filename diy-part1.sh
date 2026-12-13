#!/bin/bash

# 修改默认 LAN IP
if [ -n "$LAN_IP" ]; then
  sed -i "s/192.168.1.1/${LAN_IP}/g" package/base-files/files/bin/config_generate
fi

# 修改内核版本（default 表示不修改，自动适配当前平台）
if [ -n "$KERNEL_VERSION" ] && [ "$KERNEL_VERSION" != "default" ]; then
  # 从配置中提取当前目标平台名，如 x86、mediatek、armsr
  TARGET_PLATFORM=$(grep -m1 "^CONFIG_TARGET_[a-z0-9_]*=y" .config | sed 's/^CONFIG_TARGET_//;s/=y//' | cut -d'_' -f1)
  if [ -n "$TARGET_PLATFORM" ] && [ -f "target/linux/${TARGET_PLATFORM}/Makefile" ]; then
    sed -i "s/^KERNEL_PATCHVER:=.*/KERNEL_PATCHVER:=${KERNEL_VERSION}/" "target/linux/${TARGET_PLATFORM}/Makefile"
  fi
fi
