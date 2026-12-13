#!/bin/bash
# 打包toolchain目录
if [[ "$REBUILD_TOOLCHAIN" = 'true' ]]; then
    cd $OPENWRT_PATH
    sed -i 's/ $(tool.*\/stamp-compile)//' Makefile
    if [[ -d ".ccache" && $(du -s .ccache | cut -f1) -gt 0 ]]; then
        echo "🔍 缓存目录大小:"
        du -h --max-depth=1 .ccache
        ccache_dir=".ccache"
    fi
    echo "📦 工具链目录大小:"
    du -h --max-depth=1 staging_dir
    tar -I zstdmt -cf "$GITHUB_WORKSPACE/output/$CACHE_NAME.tzst" staging_dir/host* staging_dir/tool* $ccache_dir
    echo "📁 输出目录内容:"
    ls -lh "$GITHUB_WORKSPACE/output"
    if [[ ! -e "$GITHUB_WORKSPACE/output/$CACHE_NAME.tzst" ]]; then
        echo "❌ 工具链打包失败!"
        exit 1
    fi
    echo "✅ 工具链打包完成"
    exit 0
fi

# 创建toolchain缓存保存目录
[ -d "$GITHUB_WORKSPACE/output" ] || mkdir "$GITHUB_WORKSPACE/output"

# 颜色输出（改用 printf，避免 echo -e 的多余换行）
color() {
    case "$1" in
        cr) printf "\e[1;31m%s\e[0m" "$2" ;;
        cg) printf "\e[1;32m%s\e[0m" "$2" ;;
        cy) printf "\e[1;33m%s\e[0m" "$2" ;;
        cb) printf "\e[1;34m%s\e[0m" "$2" ;;
        cp) printf "\e[1;35m%s\e[0m" "$2" ;;
        cc) printf "\e[1;36m%s\e[0m" "$2" ;;
        cw) printf "\e[1;37m%s\e[0m" "$2" ;;
    esac
}

# 状态显示和时间统计
status_info() {
    local task_name="$1" begin_time=$(date +%s) exit_code time_info
    shift
    "$@"
    exit_code=$?
    [[ "$exit_code" -eq 99 ]] && return 0
    time_info="==> 用时 $(($(date +%s) - begin_time)) 秒"
    if [[ "$exit_code" -eq 0 ]]; then
        printf "%s %s %s %s %s\n" "$(color cy "⏳ $task_name")" "[" "$(color cg ✔)" "]" "$(color cw "$time_info")"
    else
        printf "%s %s %s %s %s\n" "$(color cy "⏳ $task_name")" "[" "$(color cr ✖)" "]" "$(color cw "$time_info")"
    fi
}

# 查找目录
find_dir() {
    find $1 -maxdepth 3 -type d -name "$2" -print -quit 2>/dev/null
}

# 打印信息
print_info() {
    printf "%s %-40s %s %s %s\n" "$1" "$2" "$3" "$4" "$5"
}

# 添加整个源仓库(git clone)
git_clone() {
    local repo_url branch target_dir current_dir
    if [[ "$1" == */* ]]; then
        repo_url="$1"
        shift
    else
        branch="-b $1 --single-branch"
        repo_url="$2"
        shift 2
    fi
    target_dir="${1:-${repo_url##*/}}"
    git clone -q $branch --depth=1 "$repo_url" "$target_dir" 2>/dev/null || {
        print_info "$(color cr 拉取)" "$repo_url" "[" "$(color cr ✖)" "]"
        return 1
    }
    rm -rf $target_dir/{.git*,README*.md,LICENSE}
    current_dir=$(find_dir "package/ feeds/ target/" "$target_dir")
    if [[ -d "$current_dir" ]]; then
        rm -rf "$current_dir"
        mv -f "$target_dir" "${current_dir%/*}"
        print_info "$(color cg 替换)" "$target_dir" "[" "$(color cg ✔)" "]"
    else
        mv -f "$target_dir" "$destination_dir"
        print_info "$(color cb 添加)" "$target_dir" "[" "$(color cb ✔)" "]"
    fi
}

# 添加源仓库内的指定目录
clone_dir() {
    local repo_url branch temp_dir=$(mktemp -d)
    if [[ "$1" == */* ]]; then
        repo_url="$1"
        shift
    else
        branch="-b $1 --single-branch"
        repo_url="$2"
        shift 2
    fi
    git clone -q $branch --depth=1 "$repo_url" "$temp_dir" 2>/dev/null || {
        print_info "$(color cr 拉取)" "$repo_url" "[" "$(color cr ✖)" "]"
        rm -rf "$temp_dir"
        return 1
    }
    local target_dir source_dir current_dir
    for target_dir in "$@"; do
        source_dir=$(find_dir "$temp_dir" "$target_dir")
        [[ -d "$source_dir" ]] || \
        source_dir=$(find "$temp_dir" -maxdepth 4 -type d -name "$target_dir" -print -quit) && \
        [[ -d "$source_dir" ]] || {
            print_info "$(color cr 查找)" "$target_dir" "[" "$(color cr ✖)" "]"
            continue
        }
        current_dir=$(find_dir "package/ feeds/ target/" "$target_dir")
        if [[ -d "$current_dir" ]]; then
            rm -rf "$current_dir"
            mv -f "$source_dir" "${current_dir%/*}"
            print_info "$(color cg 替换)" "$target_dir" "[" "$(color cg ✔)" "]"
        else
            mv -f "$source_dir" "$destination_dir"
            print_info "$(color cb 添加)" "$target_dir" "[" "$(color cb ✔)" "]"
        fi
    done
    rm -rf "$temp_dir"
}

# 添加源仓库内的所有子目录
clone_all() {
    local repo_url branch temp_dir=$(mktemp -d)
    if [[ "$1" == */* ]]; then
        repo_url="$1"
        shift
    else
        branch="-b $1 --single-branch"
        repo_url="$2"
        shift 2
    fi
    git clone -q $branch --depth=1 "$repo_url" "$temp_dir" 2>/dev/null || {
        print_info "$(color cr 拉取)" "$repo_url" "[" "$(color cr ✖)" "]"
        rm -rf "$temp_dir"
        return 1
    }
    process_dir() {
        while IFS= read -r source_dir; do
            local target_dir=$(basename "$source_dir")
            local current_dir=$(find_dir "package/ feeds/ target/" "$target_dir")
            if [[ -d "$current_dir" ]]; then
                rm -rf "$current_dir"
                mv -f "$source_dir" "${current_dir%/*}"
                print_info "$(color cg 替换)" "$target_dir" "[" "$(color cg ✔)" "]"
            else
                mv -f "$source_dir" "$destination_dir"
                print_info "$(color cb 添加)" "$target_dir" "[" "$(color cb ✔)" "]"
            fi
        done < <(find "$1" -maxdepth 1 -mindepth 1 -type d ! -name '.*')
    }
    if [[ $# -eq 0 ]]; then
        process_dir "$temp_dir"
    else
        for dir_name in "$@"; do
            [[ -d "$temp_dir/$dir_name" ]] && process_dir "$temp_dir/$dir_name" || \
            print_info "$(color cr 目录)" "$dir_name" "[" "$(color cr ✖)" "]"
        done
    fi
    rm -rf "$temp_dir"
}

# 主流程
main() {
    echo "$(color cp "🚀 开始运行自定义脚本")"
    echo "========================================"
    # 拉取编译源码
    status_info "拉取编译源码" clone_source_code
    # 设置环境变量
    status_info "设置环境变量" set_variable_values
    # 下载部署toolchain缓存
    status_info "下载部署toolchain缓存" download_toolchain
    # 添加额外软件源（istore + nas）
    # status_info "添加额外软件源" add_extra_feeds
    # 更新&安装插件
    status_info "更新&安装插件" update_install_feeds
    # 添加额外插件
    status_info "添加额外插件" add_custom_packages
    # 校正 Xray 的 Go 版本依赖
    status_info "校正 Go 版本依赖" ensure_xray_uses_default_golang
    # 加载个人设置
    status_info "加载个人设置" apply_custom_settings
    # 更新配置文件
    status_info "更新配置文件" update_config_file
    # 下载openclash运行内核
    status_info "下载openclash运行内核" preset_openclash_core
    # 下载zsh终端工具
    status_info "下载zsh终端工具" preset_shell_tools
    # 显示编译信息
    show_go_build_info
    show_build_info
    echo "$(color cp "✅ 自定义脚本运行完成")"
    echo "========================================"
}

# 拉取编译源码
clone_source_code() {
    # 设置编译源码与分支
    REPO_URL="https://github.com/coolsnowwolf/lede"
    echo "REPO_URL=$REPO_URL" >> $GITHUB_ENV
    REPO_BRANCH="master"
    echo "REPO_BRANCH=$REPO_BRANCH" >> $GITHUB_ENV
    # 拉取编译源码
    cd /workdir
    git clone -q -b "$REPO_BRANCH" --single-branch "$REPO_URL" openwrt
    ln -sf /workdir/openwrt $GITHUB_WORKSPACE/openwrt
    [ -d openwrt ] && cd openwrt || exit
    echo "OPENWRT_PATH=$PWD" >> $GITHUB_ENV
    # 设置 luci 版本：必须与 LEDE master 主源码配套（apk / ucode 时代）
    # 原写法 master 是 18.06 的纯 lua 版本，自 2026-06-08 起已停止维护，
    # 与当前源码树（openwrt-25.12）错配，会导致 luci-lua-runtime、
    # luci-proto-ppp 等纯 LuCI 包在打包阶段失败。
    sed -i '/luci/d' feeds.conf.default
    sed -i '1a src-git luci https://github.com/coolsnowwolf/luci.git;openwrt-25.12' feeds.conf.default
}

# 设置环境变量
set_variable_values() {
    local TARGET_NAME SUBTARGET_NAME KERNEL TOOLS_HASH
    # 源仓库与分支
    SOURCE_REPO=$(basename "$REPO_URL")
    echo "SOURCE_REPO=$SOURCE_REPO" >> $GITHUB_ENV
    echo "LITE_BRANCH=${REPO_BRANCH#*-}" >> $GITHUB_ENV
    # 平台架构
    TARGET_NAME=$(grep -oP "^CONFIG_TARGET_\K[a-z0-9]+(?==y)" "$GITHUB_WORKSPACE/$CONFIG_FILE")
    SUBTARGET_NAME=$(grep -oP "^CONFIG_TARGET_${TARGET_NAME}_\K[a-z0-9]+(?==y)" "$GITHUB_WORKSPACE/$CONFIG_FILE")
    DEVICE_TARGET="$TARGET_NAME-$SUBTARGET_NAME"
    echo "DEVICE_TARGET=$DEVICE_TARGET" >> $GITHUB_ENV
    # 内核版本
    KERNEL=$(grep -oP 'KERNEL_PATCHVER:=\K[\d\.]+' "target/linux/$TARGET_NAME/Makefile")
    KERNEL_VERSION=$(grep -oP 'LINUX_KERNEL_HASH-\K[\d\.]+' "include/kernel-$KERNEL")
    echo "KERNEL_VERSION=$KERNEL_VERSION" >> $GITHUB_ENV
    # toolchain缓存文件名
    TOOLS_HASH=$(git log -1 --pretty=format:"%h" tools toolchain)
    CACHE_NAME="$SOURCE_REPO-${REPO_BRANCH#*-}-$DEVICE_TARGET-cache-$TOOLS_HASH"
    echo "CACHE_NAME=$CACHE_NAME" >> $GITHUB_ENV
    # 源码更新信息（--format 使用单引号，避免双引号嵌套）
    echo "COMMIT_AUTHOR=$(git show -s --date=short --format='作者: %an')" >> $GITHUB_ENV
    echo "COMMIT_DATE=$(git show -s --date=short --format='时间: %ci')" >> $GITHUB_ENV
    echo "COMMIT_MESSAGE=$(git show -s --date=short --format='内容: %s')" >> $GITHUB_ENV
    echo "COMMIT_HASH=$(git show -s --date=short --format='hash: %H')" >> $GITHUB_ENV
}

# 下载部署toolchain缓存（只查本仓库，不再使用第三方公共缓存）
download_toolchain() {
    local cache_url
    if [[ "$TOOLCHAIN" = 'true' ]]; then
        cache_url=$(curl -sL "https://api.github.com/repos/$GITHUB_REPOSITORY/releases" \
            | awk -F '"' '/download_url/{print $4}' | grep "$CACHE_NAME" | head -n 1)
        if [[ -n "$cache_url" ]]; then
            echo "⬇️  命中本仓库缓存: $cache_url"
            wget -qc -t=3 "$cache_url" || true
            if compgen -G "*.tzst" > /dev/null; then
                if tar -I unzstd -xf *.tzst 2>/dev/null || tar -xf *.tzst; then
                    [ -d staging_dir ] && sed -i 's/ $(tool.*\/stamp-compile)//' Makefile
                    rm -f ./*.tzst
                    echo "✅ 工具链缓存解压完成"
                    return 0
                fi
            fi
            rm -f ./*.tzst
            echo "⚠️  缓存下载或解压失败，改为本地重建工具链"
        else
            echo "⚠️  未找到匹配的缓存: $CACHE_NAME"
        fi
    fi
    echo "REBUILD_TOOLCHAIN=true" >> $GITHUB_ENV
    return 99
}

# 添加额外软件源（istore 应用商店 + NAS/Quickstart）
add_extra_feeds() {
    # iStore 应用商店
    echo 'src-git istore https://github.com/linkease/istore;main' >> feeds.conf.default
    # NAS 相关包
    echo 'src-git nas https://github.com/linkease/nas-packages.git;master' >> feeds.conf.default
    # NAS LuCI 界面（含 Quickstart 首页/向导）
    echo 'src-git nas_luci https://github.com/linkease/nas-packages-luci.git;main' >> feeds.conf.default
    # 可选：显示当前 feeds 源
    if [[ "$DEBUG" = 'true' ]]; then
        echo "$(color cc "📋 当前feeds.conf.default内容:")"
        cat feeds.conf.default | grep -v "^#" | grep -v "^$"
    fi
}

# 更新&安装插件
update_install_feeds() {
    ./scripts/feeds update -a 1>/dev/null 2>&1
    ./scripts/feeds install -a 1>/dev/null 2>&1

    # 诊断：确认 luci 源分支是否与主源码配套
    echo "$(color cc "===== luci feed 版本检查 =====")"
    echo "分支: $(git -C feeds/luci rev-parse --abbrev-ref HEAD 2>/dev/null || echo 'feeds/luci 不存在')"
    echo "提交: $(git -C feeds/luci log -1 --format='%h %ad %s' --date=short 2>/dev/null)"
    echo "luci-proto-ppp 目录:"
    ls feeds/luci/protocols/luci-proto-ppp/ 2>/dev/null || echo "  (未找到)"
    echo "$(color cc "==============================")"
}

# 添加额外插件
add_custom_packages() {
    echo "📦 添加额外插件..."
    # 创建插件保存目录
    destination_dir="package/A"
    [ -d "$destination_dir" ] || mkdir -p "$destination_dir"
    # 基础插件
   git_clone https://github.com/kongfl888/luci-app-adguardhome
   clone_all lua https://github.com/sirpdboy/luci-app-ddns-go
   clone_all v5-lua https://github.com/sbwml/luci-app-mosdns
   # 【已禁用】该仓库克隆到 package/golang，不会替换 feeds/packages/lang/golang，
   # 等于无效，且可能与已有 golang 包重名，改用 LEDE 自带 golang（1.27.4）
   # git_clone https://github.com/sbwml/packages_lang_golang golang
   git_clone lede https://github.com/pymumu/luci-app-smartdns
   git_clone https://github.com/pymumu/openwrt-smartdns smartdns
   git_clone https://github.com/ximiTech/luci-app-msd_lite
   git_clone https://github.com/ximiTech/msd_lite
    # 科学上网插件
   # 【已禁用】helloworld 已是 LEDE feeds.conf.default 的默认 feed，
   # 再次克隆会造成同名包重复覆盖
   # clone_all https://github.com/fw876/helloworld
   clone_all https://github.com/Openwrt-Passwall/openwrt-passwall-packages
   clone_all https://github.com/Openwrt-Passwall/openwrt-passwall
   clone_all https://github.com/Openwrt-Passwall/openwrt-passwall2
   clone_dir https://github.com/vernesong/OpenClash luci-app-openclash
    # Themes
    git_clone 18.06 https://github.com/kiddin9/luci-theme-edge
    git_clone 18.06 https://github.com/jerrykuku/luci-theme-argon
    git_clone 18.06 https://github.com/jerrykuku/luci-app-argon-config
    clone_dir https://github.com/xiaoqingfengATGH/luci-theme-infinityfreedom luci-theme-infinityfreedom-ng
    clone_dir https://github.com/haiibo/packages luci-theme-opentomcat
    # 晶晨宝盒
    clone_all lua https://github.com/ophub/luci-app-amlogic
    sed -i "s|firmware_repo.*|firmware_repo 'https://github.com/$GITHUB_REPOSITORY'|g" $destination_dir/luci-app-amlogic/root/etc/config/amlogic
    sed -i "s|ARMv8|$RELEASE_TAG|g" $destination_dir/luci-app-amlogic/root/etc/config/amlogic
    # 修复Makefile路径
    find "$destination_dir" -type f -name "Makefile" | xargs sed -i \
        -e 's?\.\./\.\./\(lang\|devel\)?$(TOPDIR)/feeds/packages/\1?' \
        -e 's?\.\./\.\./luci.mk?$(TOPDIR)/feeds/luci/luci.mk?'
    # 转换插件语言翻译
    for e in $(ls -d $destination_dir/luci-*/po feeds/luci/applications/luci-*/po); do
        if [[ -d $e/zh-cn && ! -d $e/zh_Hans ]]; then
            ln -s zh-cn $e/zh_Hans 2>/dev/null
        elif [[ -d $e/zh_Hans && ! -d $e/zh-cn ]]; then
            ln -s zh_Hans $e/zh-cn 2>/dev/null
        fi
    done
}

# 校正 Xray 的 Go 版本依赖
# LEDE 的 feeds/packages/lang/golang 只有单个 golang 包（1.27.4），
# 不存在 golang1.26 / golang1.27 版本化目录，因此必须保持 golang/host
ensure_xray_uses_default_golang() {
    local mk
    mk=$(find package feeds -maxdepth 5 -path "*xray-core/Makefile" -print -quit 2>/dev/null)
    if [[ -z "$mk" ]]; then
        echo "ℹ️  未找到 xray-core/Makefile，跳过"
        return 0
    fi
    if grep -q "golang1\.[0-9]*/host" "$mk"; then
        sed -i 's|golang1\.[0-9]*/host|golang/host|g' "$mk"
        echo "🔧 已把 $mk 的 golang1.x/host 改回 golang/host"
    fi
    echo "📌 $(grep -oP 'PKG_BUILD_DEPENDS:=.*' "$mk" | head -1)"
}

# 加载个人设置
apply_custom_settings() {
    local orig_version
    [ -e "$GITHUB_WORKSPACE/files" ] && mv "$GITHUB_WORKSPACE/files" files
    # 设置固件rootfs大小
    if [ "$PART_SIZE" ]; then
        sed -i '/ROOTFS_PARTSIZE/d' "$GITHUB_WORKSPACE/$CONFIG_FILE"
        echo "CONFIG_TARGET_ROOTFS_PARTSIZE=$PART_SIZE" >> "$GITHUB_WORKSPACE/$CONFIG_FILE"
    fi
    # 修改默认ip地址
    [ "$IP_ADDRESS" ] && sed -i '/lan) ipad/s/".*"/"'"$IP_ADDRESS"'"/' package/base-files/*/bin/config_generate
    # ttyd免登录
    sed -i 's|/bin/login|/bin/login -f root|g' feeds/packages/utils/ttyd/files/ttyd.config
    # 更改argon主题背景
    [ -e "$GITHUB_WORKSPACE/images/bg1.jpg" ] && \
        cp -f $GITHUB_WORKSPACE/images/bg1.jpg feeds/luci/themes/luci-theme-argon/htdocs/luci-static/argon/img/bg1.jpg
    # 修改版本为编译日期
    orig_version=$(awk -F "'" '/DISTRIB_REVISION=/{print $2}' package/lean/default-settings/files/zzz-default-settings)
    sed -i "s/$orig_version/R$(date +%y.%-m.%-d)/g" package/lean/default-settings/files/zzz-default-settings
    # 修改NAS菜单名称
    for lang in zh-cn zh_Hans; do
        file="feeds/luci/applications/luci-app-samba4/po/$lang/samba4.po"
        if [ -f "$file" ]; then
            echo "" >> "$file"
            echo 'msgid "NAS"' >> "$file"
            echo 'msgstr "网络存储"' >> "$file"
        fi
    done
}

# 更新配置文件
update_config_file() {
    [ -e "$GITHUB_WORKSPACE/$CONFIG_FILE" ] && cp -f "$GITHUB_WORKSPACE/$CONFIG_FILE" .config
    # 不再静默，保留末 30 行，便于发现"包找不到"被丢弃的问题
    make defconfig 2>&1 | tail -n 30
}

# 检测指令集架构
detect_openwrt_arch() {
    local config="${1:-.config}"
    local arch_pkgs=$(grep '^CONFIG_TARGET_ARCH_PACKAGES=' "$config" | cut -d'"' -f2)
    [ -n "$arch_pkgs" ] || return 1
    case "$arch_pkgs" in
        x86_64) echo "amd64" ;; i386*) echo "386" ;; aarch64*) echo "arm64" ;;
        arm_cortex-a*) echo "armv7" ;; arm_arm1176*|arm_mpcore*) echo "armv6" ;;
        arm_arm926*|arm_fa526|arm*xscale) echo "armv5" ;;
        mips64el_*) echo "mips64le" ;; mips64_*) echo "mips64" ;;
        mipsel_*) echo "mipsle" ;; mips_*) echo "mips" ;;
        riscv64*) echo "riscv64" ;; loongarch64*) echo "loong64" ;;
        powerpc64_*) echo "ppc64" ;; powerpc_*) echo "ppc" ;;
        arc_*) echo "arc" ;; *) echo "unknown" ;;
    esac
}

# 下载openclash运行内核
preset_openclash_core() {
    CPU_ARCH=$(detect_openwrt_arch ".config")
    if [[ "$CPU_ARCH" =~ ^(amd64|arm64|armv7|armv6|armv5|386|mips64|mips64le|riscv64)$ ]] && grep -q "luci-app-openclash=y" .config; then
        chmod +x $GITHUB_WORKSPACE/scripts/preset-clash-core.sh
        $GITHUB_WORKSPACE/scripts/preset-clash-core.sh $CPU_ARCH
    else
        return 99
    fi
}

# 下载zsh终端工具
preset_shell_tools() {
    if grep -q "zsh=y" .config; then
        chmod +x $GITHUB_WORKSPACE/scripts/preset-terminal-tools.sh
        $GITHUB_WORKSPACE/scripts/preset-terminal-tools.sh
    else
        return 99
    fi
}

# 显示 Go 版本信息（便于排查 Xray 编译问题）
show_go_build_info() {
    echo "$(color cy "📊 Go 版本信息")"
    echo "========================================"
    local gmk="feeds/packages/lang/golang/golang/Makefile"
    if [[ -f "$gmk" ]]; then
        echo "Go 主版本: $(grep -oP 'GO_VERSION_MAJOR_MINOR:=\K[\d.]+' "$gmk" | head -1)"
        echo "Go 补丁版: $(grep -oP 'GO_VERSION_PATCH:=\K[\d.]+' "$gmk" | head -1)"
        ls -d feeds/packages/lang/golang1.* 2>/dev/null || echo "版本化 Go 目录: 无（仅单一 golang 包）"
    else
        echo "未找到 $gmk"
    fi
    local xmk=$(find package feeds -maxdepth 5 -path "*xray-core/Makefile" -print -quit 2>/dev/null)
    [[ -n "$xmk" ]] && echo "Xray 依赖: $(grep -oP 'PKG_BUILD_DEPENDS:=.*' "$xmk" | head -1)"
    echo "========================================"
}

# 显示编译信息
show_build_info() {
    echo -e "$(color cy "📊 当前编译信息")"
    echo "========================================"
    echo "🔷 固件源码: $(color cc "$SOURCE_REPO")"
    echo "🔷 源码分支: $(color cc "$REPO_BRANCH")"
    echo "🔷 目标设备: $(color cc "$DEVICE_TARGET")"
    echo "🔷 内核版本: $(color cc "$KERNEL_VERSION")"
    echo "🔷 编译架构: $(color cc "$CPU_ARCH")"
    echo "========================================"
}

main "$@"
