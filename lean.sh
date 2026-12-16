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

# 颜色输出
color() {
    case "$1" in
        cr) echo -e "\e[1;31m${2}\e[0m" ;;  # 红色
        cg) echo -e "\e[1;32m${2}\e[0m" ;;  # 绿色
        cy) echo -e "\e[1;33m${2}\e[0m" ;;  # 黄色
        cb) echo -e "\e[1;34m${2}\e[0m" ;;  # 蓝色
        cp) echo -e "\e[1;35m${2}\e[0m" ;;  # 紫色
        cc) echo -e "\e[1;36m${2}\e[0m" ;;  # 青色
        cw) echo -e "\e[1;37m${2}\e[0m" ;;  # 白色
    esac
}

# 状态显示和时间统计
status_info() {
    local task_name="$1" begin_time=$(date +%s) exit_code time_info
    shift
    "$@"
    exit_code=$?
    [[ "$exit_code" -eq 99 ]] && return 0
    if [[ -n "$begin_time" ]]; then
        time_info="==> 用时 $(($(date +%s) - begin_time)) 秒"
    else
        time_info=""
    fi
    if [[ "$exit_code" -eq 0 ]]; then
        printf "%s %-52s %s %s %s %s %s %s %s\n" \
        $(color cy "⏳ $task_name") [ $(color cg ✔) ] $(color cw "$time_info")
    else
        printf "%s %-52s %s %s %s %s %s %s %s\n" \
        $(color cy "⏳ $task_name") [ $(color cr ✖) ] $(color cw "$time_info")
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
        print_info $(color cr 拉取) "$repo_url" [ $(color cr ✖) ]
        return 1
    }
    rm -rf $target_dir/{.git*,README*.md,LICENSE}
    current_dir=$(find_dir "package/ feeds/ target/" "$target_dir")
    if [[ -d "$current_dir" ]]; then
        rm -rf "$current_dir"
        mv -f "$target_dir" "${current_dir%/*}"
        print_info $(color cg 替换) "$target_dir" [ $(color cg ✔) ]
    else
        mv -f "$target_dir" "$destination_dir"
        print_info $(color cb 添加) "$target_dir" [ $(color cb ✔) ]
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
        print_info $(color cr 拉取) "$repo_url" [ $(color cr ✖) ]
        rm -rf "$temp_dir"
        return 1
    }
    local target_dir source_dir current_dir
    for target_dir in "$@"; do
        source_dir=$(find_dir "$temp_dir" "$target_dir")
        [[ -d "$source_dir" ]] || \
        source_dir=$(find "$temp_dir" -maxdepth 4 -type d -name "$target_dir" -print -quit) && \
        [[ -d "$source_dir" ]] || {
            print_info $(color cr 查找) "$target_dir" [ $(color cr ✖) ]
            continue
        }
        current_dir=$(find_dir "package/ feeds/ target/" "$target_dir")
        if [[ -d "$current_dir" ]]; then
            rm -rf "$current_dir"
            mv -f "$source_dir" "${current_dir%/*}"
            print_info $(color cg 替换) "$target_dir" [ $(color cg ✔) ]
        else
            mv -f "$source_dir" "$destination_dir"
            print_info $(color cb 添加) "$target_dir" [ $(color cb ✔) ]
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
        print_info $(color cr 拉取) "$repo_url" [ $(color cr ✖) ]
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
                print_info $(color cg 替换) "$target_dir" [ $(color cg ✔) ]
            else
                mv -f "$source_dir" "$destination_dir"
                print_info $(color cb 添加) "$target_dir" [ $(color cb ✔) ]
            fi
        done < <(find "$1" -maxdepth 1 -mindepth 1 -type d ! -name '.*')
    }
    if [[ $# -eq 0 ]]; then
        process_dir "$temp_dir"
    else
        for dir_name in "$@"; do
            [[ -d "$temp_dir/$dir_name" ]] && process_dir "$temp_dir/$dir_name" || \
            print_info $(color cr 目录) "$dir_name" [ $(color cr ✖) ]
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

    # 更新&安装插件
    status_info "更新&安装插件" update_install_feeds

    # 添加额外插件
    status_info "添加额外插件" add_custom_packages

    # 加载个人设置
    status_info "加载个人设置" apply_custom_settings

    # 更新配置文件
    status_info "更新配置文件" update_config_file

    # 下载openclash运行内核
    status_info "下载openclash运行内核" preset_openclash_core

    # 下载zsh终端工具
    status_info "下载zsh终端工具" preset_shell_tools

    # 显示编译信息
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

    # 锁定 luci feed 为 openwrt-25.12 分支，与 lede master 及新防火墙栈对齐。
    # 旧写法强制 ;master（旧栈 3af75fc）会让旧 luci-app-firewall 硬依赖 legacy firewall、
    # collections/luci 依赖已不匹配的 luci-mod-admin-full，rootfs 安装阶段报 Error 9
    # （firewall4/firewall 冲突、luci-mod-admin-full no such package，见 step11_compile.txt 29405-29415）。
    # 保留 sed 替换机制：先删除 feeds.conf.default 中生效的 luci 源行，再在首行后插入锁定行。
    sed -i '/^src-git luci /d' feeds.conf.default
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

    # 源码更新信息
    echo "COMMIT_AUTHOR=$(git show -s --date=short --format="作者: %an")" >> $GITHUB_ENV
    echo "COMMIT_DATE=$(git show -s --date=short --format="时间: %ci")" >> $GITHUB_ENV
    echo "COMMIT_MESSAGE=$(git show -s --date=short --format="内容: %s")" >> $GITHUB_ENV
    echo "COMMIT_HASH=$(git show -s --date=short --format="hash: %H")" >> $GITHUB_ENV
}

# 下载部署toolchain缓存
download_toolchain() {
    local cache_xa cache_xc
    if [[ "$TOOLCHAIN" = 'true' ]]; then
        cache_xa=$(curl -sL "https://api.github.com/repos/$GITHUB_REPOSITORY/releases" | awk -F '"' '/download_url/{print $4}' | grep "$CACHE_NAME")
        cache_xc=$(curl -sL "https://api.github.com/repos/haiibo/toolchain-cache/releases" | awk -F '"' '/download_url/{print $4}' | grep "$CACHE_NAME")
        if [[ "$cache_xa" || "$cache_xc" ]]; then
            wget -qc -t=3 "${cache_xa:-$cache_xc}"
            if [ -e *.tzst ]; then
                tar -I unzstd -xf *.tzst || tar -xf *.tzst
                [ "$cache_xa" ] || (cp *.tzst $GITHUB_WORKSPACE/output && echo "OUTPUT_RELEASE=true" >> $GITHUB_ENV)
                [ -d staging_dir ] && sed -i 's/ $(tool.*\/stamp-compile)//' Makefile
            fi
        else
            echo "REBUILD_TOOLCHAIN=true" >> $GITHUB_ENV
            echo "⚠️ 未找到最新工具链"
            return 99
        fi
    else
        echo "REBUILD_TOOLCHAIN=true" >> $GITHUB_ENV
        return 99
    fi
}

# 更新&安装插件
update_install_feeds() {
    ./scripts/feeds update -a 1>/dev/null 2>&1
    ./scripts/feeds install -a 1>/dev/null 2>&1
    fix_luci_apk_version
}

# 修复 coolsnowwolf/luci master 旧版 luci.mk 生成的 PKG_VERSION 带前导 git-：
fix_luci_apk_version() {
    local mk="feeds/luci/luci.mk"
    if [ ! -f "$mk" ]; then
        echo "⚠️ 未找到 $mk，跳过 luci APK 版本修复（feeds 可能未安装成功）"
        return 0
    fi
    if grep -q "printf 'git-%s.%05d-%s'" "$mk"; then
        sed -i "s/printf 'git-%s\.%05d-%s'/printf '%s.%05d~%s'/" "$mk"
        echo "✅ 已规范化 feeds/luci/luci.mk 版本生成器：去除前导 git-，末段 -hash 改为 ~hash"
    else
        echo "ℹ️ feeds/luci/luci.mk 未发现旧版 git- 生成器（可能上游已修复），跳过"
    fi
}

# Argon v3 集成：清理 feed 中与 v3 主题冲突的同名/同源包扫描入口。
# feeds install 后 package/feeds/luci/<pkg> 是指向 feeds/luci/<feed>/<pkg> 的相对软链
# （lede scripts/feeds: ln -sf ../../../$path ./package/feeds/$feed/）。
# 构建扫描 package/feeds/<feed>/* 软链；rm -rf 对软链只删除链接、不删除目标目录，安全。
# 本函数只删除固定路径的软链，绝不触碰 package/feeds/luci/ 下其他包；幂等、缺失不报错。
cleanup_argon_feed_packages() {
    local theme_link cfg_link
    # 1) 主题包：仅当 git_clone 未替换 feed 目录、v3 实体落在 package/A/luci-theme-argon 时，
    #    才删除 feed 主题软链，避免 feed 自带 v2.4.3 与 package/A 的 v3 同时被扫描。
    #    正常替换路径（feeds/luci/themes/luci-theme-argon 已是 v3）保留软链。
    theme_link="package/feeds/luci/luci-theme-argon"
    if [ -f "package/A/luci-theme-argon/Makefile" ] && { [ -e "$theme_link" ] || [ -L "$theme_link" ]; }; then
        rm -rf "$theme_link"
        echo "✅ 已移除 feed 主题软链 $theme_link（v3 实体位于 package/A，避免 v2 重复定义）"
    fi
    # 2) 旧配置插件：25.12 feed 自带 applications/luci-app-argon-config 完整插件
    #    （含 rpcd/menu/acl/uci-defaults 与 /etc/config/argon），与 v3 主题内置配置重叠。
    #    移除其扫描软链，由 v3 主题接管配置；feed 源目录 feeds/luci/applications/ 下的实体保留不动。
    cfg_link="package/feeds/luci/luci-app-argon-config"
    if [ -e "$cfg_link" ] || [ -L "$cfg_link" ]; then
        rm -rf "$cfg_link"
        echo "✅ 已移除 feed 配置插件软链 $cfg_link（Argon v3 主题已内置配置，避免 APK 覆盖冲突）"
    fi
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
    git_clone https://github.com/sbwml/packages_lang_golang golang
    git_clone lede https://github.com/pymumu/luci-app-smartdns
    git_clone https://github.com/pymumu/openwrt-smartdns smartdns
    git_clone https://github.com/ximiTech/luci-app-msd_lite
    git_clone https://github.com/ximiTech/msd_lite
    clone_all https://github.com/linkease/istore-ui
    clone_all https://github.com/linkease/istore luci

    # 科学上网插件
    clone_all https://github.com/fw876/helloworld
    clone_all https://github.com/Openwrt-Passwall/openwrt-passwall-packages
    clone_all https://github.com/Openwrt-Passwall/openwrt-passwall
    clone_all https://github.com/Openwrt-Passwall/openwrt-passwall2
    clone_dir https://github.com/vernesong/OpenClash luci-app-openclash

    # Themes
    git_clone 18.06 https://github.com/kiddin9/luci-theme-edge
    # Argon v3：克隆 jerrykuku/luci-theme-argon 的 master 分支（v3.2.2，主题已内置配置页/RPC/设置）。
    # git_clone 会按目录名在 package/ feeds/ target/ 中查找同名目录并替换：
    # 正常情况下替换 feeds/luci/themes/luci-theme-argon（feed 自带 v2.4.3），
    # 此时 package/feeds/luci/luci-theme-argon 软链仍指向替换后的 v3，无需删除；
    # 若未命中 feed 目录则落到 package/A/luci-theme-argon，由 cleanup_argon_feed_packages 处理软链。
    git_clone master https://github.com/jerrykuku/luci-theme-argon
    # 旧独立 luci-app-argon-config 仓库（1.0-r20261008）停止克隆：
    # 它与 v3 主题内置的配置/RPC/设置页/图标重复，APK 安装会报
    # "trying to overwrite ... owned by luci-theme-argon"。
    # 若必须保留旧包名，请改用主题仓库 compat/luci-app-argon-config 空迁移包，
    # 且构建树中只保留一个定义；本轮默认不引入。
    # git_clone 18.06 https://github.com/jerrykuku/luci-app-argon-config
    clone_dir https://github.com/xiaoqingfengATGH/luci-theme-infinityfreedom luci-theme-infinityfreedom-ng
    clone_dir https://github.com/haiibo/packages luci-theme-opentomcat

    # 晶晨宝盒
    clone_all lua https://github.com/ophub/luci-app-amlogic
    sed -i "s|firmware_repo.*|firmware_repo 'https://github.com/$GITHUB_REPOSITORY'|g" $destination_dir/luci-app-amlogic/root/etc/config/amlogic
    # sed -i "s|kernel_path.*|kernel_path 'https://github.com/ophub/kernel'|g" $destination_dir/luci-app-amlogic/root/etc/config/amlogic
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

    # 清理 Argon v3 与 feed 自带包的冲突扫描入口（须在 feeds install 之后、make defconfig/编译之前）
    cleanup_argon_feed_packages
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

    # 更改默认shell为zsh
    # sed -i 's/\/bin\/ash/\/usr\/bin\/zsh/g' package/base-files/files/etc/passwd

    # ttyd免登录
    sed -i 's|/bin/login|/bin/login -f root|g' feeds/packages/utils/ttyd/files/ttyd.config

    # 设置root用户密码为空
    # sed -i '/CYXluq4wUazHjmCDBCqXF/d' package/lean/default-settings/files/zzz-default-settings 
    
    # 更改 Argon 主题背景（容错，不致脚本失败）。
    # v3 主题默认背景为 htdocs/luci-static/argon/img/bg1.webp（旧版 v2 为 bg1.jpg，路径与格式均已变化）。
    # 仅当用户提供 images/bg1.jpg 且目标主题图片目录存在时才复制；源缺失/目标缺失均跳过并提示。
    # 注意：v3 默认引用 bg1.webp，直接放入 bg1.jpg 需主题 CSS/JS 引用才会生效；
    #       更推荐在 /etc/config/argon 中用 main_background/online_wallpaper 配置背景（见集成说明）。
    argon_theme_dir=""
    for d in feeds/luci/themes/luci-theme-argon package/A/luci-theme-argon; do
        if [ -f "$d/Makefile" ]; then
            argon_theme_dir="$d"
            break
        fi
    done
    if [ -n "$argon_theme_dir" ] && [ -f "$GITHUB_WORKSPACE/images/bg1.jpg" ]; then
        argon_img_dir="$argon_theme_dir/htdocs/luci-static/argon/img"
        if [ -d "$argon_img_dir" ]; then
            cp -f "$GITHUB_WORKSPACE/images/bg1.jpg" "$argon_img_dir/bg1.jpg" && \
                echo "✅ 已复制自定义背景到 $argon_img_dir/bg1.jpg（v3 默认背景为 bg1.webp，jpg 需被引用才生效）"
        else
            echo "⚠️ 未找到 Argon 图片目录 $argon_img_dir，跳过背景替换"
        fi
    else
        echo "ℹ️ 未提供 images/bg1.jpg 或未找到 Argon 主题目录，跳过背景替换（v3 默认使用 bg1.webp）"
    fi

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

    # 删除主题默认设置
    # find $destination_dir/luci-theme-*/ -type f -name '*luci-theme-*' -exec sed -i '/set luci.main.mediaurlbase/d' {} +

    # 调整docker到"服务"菜单
    # sed -i 's/"admin"/"admin", "services"/g' feeds/luci/applications/luci-app-dockerman/luasrc/controller/*.lua
    # sed -i 's/"admin"/"admin", "services"/g; s/admin\//admin\/services\//g' feeds/luci/applications/luci-app-dockerman/luasrc/model/cbi/dockerman/*.lua
    # sed -i 's/admin\//admin\/services\//g' feeds/luci/applications/luci-app-dockerman/luasrc/view/dockerman/*.htm
    # sed -i 's|admin\\|admin\\/services\\|g' feeds/luci/applications/luci-app-dockerman/luasrc/view/dockerman/container.htm

    # 取消对samba4的菜单调整
    # sed -i '/samba4/s/^/#/' package/lean/default-settings/files/zzz-default-settings
}

# 更新配置文件
update_config_file() {
    [ -e "$GITHUB_WORKSPACE/$CONFIG_FILE" ] && cp -f "$GITHUB_WORKSPACE/$CONFIG_FILE" .config
    make defconfig 1>/dev/null 2>&1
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
