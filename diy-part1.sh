#!/bin/bash
# 修改默认 LAN IP（按需调整）
#!/bin/bash

# 修改默认 LAN IP
if [ -n "$LAN_IP" ]; then
  sed -i "s/192.168.1.1/${LAN_IP}/g" package/base-files/files/bin/config_generate
fi

# 修改内核版本（仅当输入了非空值）
if [ -n "$KERNEL_VERSION" ]; then
  sed -i "s/^KERNEL_PATCHVER:=.*/KERNEL_PATCHVER:=${KERNEL_VERSION}/" target/linux/x86/Makefile
fi
