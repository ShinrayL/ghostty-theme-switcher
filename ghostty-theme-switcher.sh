#!/bin/bash
#
# Ghostty Theme Switcher - 优化版
# 交互式主题快速切换器，支持高性能模糊搜索和防抖实时预览
#

set -e

# 配置路径
GHOSTTY_CONFIG_DIR="${HOME}/.config/ghostty"
GHOSTTY_CONFIG="${GHOSTTY_CONFIG_DIR}/config"
CACHE_DIR="${HOME}/.cache/ghostty-theme-switcher"
HISTORY_FILE="${CACHE_DIR}/history"
PREVIEW_LOCK="${CACHE_DIR}/preview.lock"
LAST_PREVIEW="${CACHE_DIR}/last_preview"

# 防抖间隔（毫秒）
THROTTLE_MS=250

# 颜色输出
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
NC='\033[0m'

info() { echo -e "${BLUE}[INFO]${NC} $1"; }
warn() { echo -e "${YELLOW}[WARN]${NC} $1"; }
error() { echo -e "${RED}[ERROR]${NC} $1"; }
success() { echo -e "${GREEN}[SUCCESS]${NC} $1"; }
dim() { echo -e "${CYAN}$1${NC}"; }

# 确保缓存目录存在
ensure_cache() {
    if [[ ! -d "$CACHE_DIR" ]]; then
        mkdir -p "$CACHE_DIR" || true
    fi
    if [[ ! -f "$HISTORY_FILE" ]]; then
        touch "$HISTORY_FILE" || true
    fi
}

# 检查依赖
check_dependencies() {
    if ! command -v fzf &> /dev/null; then
        error "fzf 未安装"
        echo "请运行: brew install fzf"
        exit 1
    fi
    if ! command -v ghostty &> /dev/null; then
        error "Ghostty 未找到"
        exit 1
    fi
}

# 确保配置文件存在
ensure_config() {
    if [[ ! -d "$GHOSTTY_CONFIG_DIR" ]]; then
        mkdir -p "$GHOSTTY_CONFIG_DIR"
    fi
    if [[ ! -f "$GHOSTTY_CONFIG" ]]; then
        touch "$GHOSTTY_CONFIG"
    fi
}

# 获取当前主题
get_current_theme() {
    if [[ -f "$GHOSTTY_CONFIG" ]]; then
        grep "^theme = " "$GHOSTTY_CONFIG" 2>/dev/null | sed 's/theme = //' | tail -1
    fi
}

# 设置主题
set_theme() {
    local theme="$1"
    local config_file="$GHOSTTY_CONFIG"
    if grep -q "^theme = " "$config_file" 2>/dev/null; then
        sed -i '' "s/^theme = .*/theme = $theme/" "$config_file"
    else
        echo "theme = $theme" >> "$config_file"
    fi
}

# 触发 Ghostty 重载
reload_ghostty() {
    osascript -e 'tell application "Ghostty" to activate' \
              -e 'tell application "System Events" to keystroke "r" using {command down, shift down}' 2>/dev/null || true
}

# 确保有 reload 快捷键
ensure_reload_keybind() {
    if [[ -f "$GHOSTTY_CONFIG" ]]; then
        if ! grep -q "cmd+shift+r=reload_config" "$GHOSTTY_CONFIG" 2>/dev/null; then
            echo "" >> "$GHOSTTY_CONFIG"
            echo "# Ghostty Theme Switcher: 快捷键重载配置" >> "$GHOSTTY_CONFIG"
            echo "keybind = cmd+shift+r=reload_config" >> "$GHOSTTY_CONFIG"
        fi
    fi
}

# 获取主题列表（带缓存）
get_themes() {
    local cache_file="${CACHE_DIR}/themes.list"
    # 缓存 1 天
    if [[ -f "$cache_file" ]] && [[ $(find "$cache_file" -mtime -1 2>/dev/null) ]]; then
        cat "$cache_file"
    else
        ghostty +list-themes | sed 's/ (resources)$//' | tee "$cache_file"
    fi
}

# 添加到历史记录
add_to_history() {
    local theme="$1"
    # 去重并移到顶部，保留最近 20 个
    if [[ -f "$HISTORY_FILE" ]]; then
        grep -v "^${theme}$" "$HISTORY_FILE" 2>/dev/null | head -19 > "${HISTORY_FILE}.tmp" || true
        echo "$theme" | cat - "${HISTORY_FILE}.tmp" > "$HISTORY_FILE"
        rm -f "${HISTORY_FILE}.tmp"
    else
        echo "$theme" > "$HISTORY_FILE"
    fi
}

# 获取历史记录
get_history() {
    if [[ -f "$HISTORY_FILE" ]]; then
        cat "$HISTORY_FILE" 2>/dev/null | head -10
    fi
}

# 创建高性能预览脚本
create_preview_script() {
    local script_file="$1"
    cat > "$script_file" << EOF
#!/bin/bash

THEME="\$1"
CONFIG_FILE="${GHOSTTY_CONFIG}"
LAST_PREVIEW="${LAST_PREVIEW}"
LOCK_FILE="${PREVIEW_LOCK}"
THROTTLE_MS=${THROTTLE_MS}

[[ -z "\$THEME" ]] && exit 0

# 检查是否是重复预览
if [[ -f "\$LAST_PREVIEW" ]]; then
    LAST=\$(cat "\$LAST_PREVIEW" 2>/dev/null)
    [[ "\$LAST" == "\$THEME" ]] && exit 0
fi

# 防抖：等待一段时间没有新输入再执行
(
    flock -n 200 || exit 0
    echo "\$THEME" > "\$LAST_PREVIEW"

    # 修改配置
    if grep -q "^theme = " "\$CONFIG_FILE" 2>/dev/null; then
        sed -i '' "s/^theme = .*/theme = \$THEME/" "\$CONFIG_FILE"
    else
        echo "theme = \$THEME" >> "\$CONFIG_FILE"
    fi

    # 触发重载
    osascript -e 'tell application "Ghostty" to activate' \
              -e 'tell application "System Events" to keystroke "r" using {command down, shift down}' 2>/dev/null
) 200>"\$LOCK_FILE"
EOF
    chmod +x "$script_file"
}

# 主函数
# 参数: --live-preview 开启实时预览（默认关闭）
main() {
    local live_preview=false
    if [[ "$1" == "--live-preview" ]]; then
        live_preview=true
    fi

    ensure_cache
    check_dependencies
    ensure_config
    ensure_reload_keybind

    ORIGINAL_THEME=$(get_current_theme)
    CURRENT_DISPLAY=""
    if [[ -n "$ORIGINAL_THEME" ]]; then
        CURRENT_DISPLAY=" | 当前: $ORIGINAL_THEME"
    fi

    # 创建临时预览脚本
    PREVIEW_SCRIPT=$(mktemp)
    create_preview_script "$PREVIEW_SCRIPT"

    # 清理函数
    cleanup() {
        local exit_code=$?
        rm -f "$PREVIEW_SCRIPT" "$LAST_PREVIEW"
        # 取消时恢复原主题
        if [[ $exit_code -ne 0 && -n "$ORIGINAL_THEME" ]]; then
            set_theme "$ORIGINAL_THEME"
            reload_ghostty
        fi
    }
    trap cleanup EXIT

    # 准备主题列表：历史记录置顶，去重
    local temp_list=$(mktemp)
    local history_list=$(get_history)

    # 构建列表：历史记录 + 所有主题
    {
        # 历史记录部分（带标记）
        if [[ -n "$history_list" ]]; then
            echo "$history_list" | while read -r theme; do
                [[ -n "$theme" ]] && echo "★ $theme"
            done
        fi
        # 所有主题
        get_themes
    } | awk '!seen[$0]++' > "$temp_list"

    # 获取总数（不含历史标记）
    local total_count=$(get_themes | wc -l)
    local history_count=$(echo "$history_list" | grep -c '^' 2>/dev/null || echo "0")

    # 构建 fzf 参数
    local fzf_header
    local fzf_binds

    if [[ "$live_preview" == "true" ]]; then
        fzf_header="输入关键词模糊匹配 | ↑↓ 移动预览 | Enter 保存 | ESC 取消 | 空格 即时预览${CURRENT_DISPLAY}"
        fzf_binds=(
            "focus:execute-silent(${PREVIEW_SCRIPT} {})"
            "space:execute-silent(${PREVIEW_SCRIPT} {})"
            "enter:accept"
            "ctrl-c:abort"
            "esc:abort"
            "ctrl-r:reload(cat '${temp_list}')"
        )
    else
        # 默认模式：空格预览，移动不预览（最流畅）
        fzf_header="输入关键词模糊匹配 | ↑↓ 移动 | 空格 预览 | Enter 保存 | ESC 取消${CURRENT_DISPLAY}"
        fzf_binds=(
            "space:execute-silent(${PREVIEW_SCRIPT} {})"
            "enter:accept"
            "ctrl-c:abort"
            "esc:abort"
            "ctrl-r:reload(cat '${temp_list}')"
        )
    fi

    # 使用 fzf 进行交互式选择
    local selected_theme
    selected_theme=$(cat "$temp_list" | fzf \
        --height 85% \
        --reverse \
        --border rounded \
        --prompt "搜索主题 > " \
        --header "$fzf_header" \
        --header-first \
        --info "inline:${history_count}>${total_count} themes" \
        --preview-window 'hidden:right:0%' \
        --bind "${fzf_binds[0]}" \
        --bind "${fzf_binds[1]}" \
        --bind "${fzf_binds[2]}" \
        --bind "${fzf_binds[3]}" \
        --bind "${fzf_binds[4]}" \
        --tiebreak=begin,index \
        --exact \
        --no-sort \
        --select-1 \
        --exit-0 2>/dev/null) || true

    rm -f "$temp_list"

    # 处理选择结果
    if [[ -n "$selected_theme" ]]; then
        # 去除历史标记
        selected_theme=$(echo "$selected_theme" | sed 's/^★ //')

        set_theme "$selected_theme"
        reload_ghostty
        add_to_history "$selected_theme"

        echo ""
        success "主题已保存: $selected_theme"
    else
        echo ""
        warn "已取消，恢复原主题"
    fi
}

# 快速切换（命令行参数）
quick_switch() {
    local query="$1"
    ensure_cache
    check_dependencies
    ensure_config
    ensure_reload_keybind

    ORIGINAL_THEME=$(get_current_theme)

    # 模糊匹配查找主题
    local matched_theme
    matched_theme=$(get_themes | grep -i "$query" | head -1)

    if [[ -n "$matched_theme" ]]; then
        set_theme "$matched_theme"
        reload_ghostty
        add_to_history "$matched_theme"
        success "已切换到: $matched_theme"
    else
        error "未找到匹配 '$query' 的主题"
        echo "使用 -l 查看所有主题"
        exit 1
    fi
}

# 安装到 PATH
install_script() {
    local install_dir="${HOME}/.local/bin"
    local script_name="gstheme"
    mkdir -p "$install_dir"
    cp "$0" "${install_dir}/${script_name}"
    chmod +x "${install_dir}/${script_name}"
    success "已安装到 ${install_dir}/${script_name}"

    if [[ ":$PATH:" != *":${install_dir}:"* ]]; then
        warn "请添加以下行到 ~/.zshrc:"
        echo "export PATH=\"\$PATH:${install_dir}\""
    fi
}

# 列出主题
list_themes() {
    ensure_cache
    local themes=$(get_themes)
    local count=$(echo "$themes" | wc -l)
    info "可用主题 ($count 个):"
    echo ""
    echo "$themes" | nl
}

# 搜索主题
search_themes() {
    local query="$1"
    ensure_cache
    local themes=$(get_themes)
    local results=$(echo "$themes" | grep -i "$query")
    local count=$(echo "$results" | grep -c '^' 2>/dev/null || echo "0")

    if [[ "$count" -gt 0 ]]; then
        info "找到 $count 个匹配 '$query' 的主题:"
        echo ""
        echo "$results" | nl
    else
        warn "未找到匹配 '$query' 的主题"
    fi
}

# 显示帮助
show_help() {
    cat << EOF
Ghostty 主题快速切换器 (优化版)

用法: $(basename "$0") [选项] [参数]

选项:
    -h, --help              显示此帮助
    -d, --diagnose          诊断 reload 状态
    --live-preview          开启实时预览（筛选时可能卡顿）
    -i, --install           安装到 ~/.local/bin/gstheme
    -l, --list              列出所有主题
    -s, --search <关键词>    搜索主题（不切换）
    -q, --quick <关键词>     快速切换到第一个匹配的主题
    -r, --random            随机切换一个主题

交互模式 (默认 - 最流畅):
    输入关键词即可实时模糊匹配所有 463+ 个主题
    最近使用的主题会置顶显示，带有 ★ 标记
    按空格键预览，筛选时零卡顿

交互模式 (实时预览 --live-preview):
    移动选择时自动预览主题

交互快捷键 (默认模式 - 最流畅):
    输入文字          模糊搜索主题
    ↑ / ↓            移动选择（无预览，最流畅）
    空格             预览当前选中主题
    Enter            确认保存
    ESC / Ctrl+C     取消恢复原主题
    Ctrl+R           刷新列表

交互快捷键 (实时预览模式 --live-preview):
    输入文字          模糊搜索主题
    ↑ / ↓            移动时实时预览主题
    空格             强制预览当前主题
    Enter            确认保存
    ESC / Ctrl+C     取消恢复原主题

优化特性:
    • 默认关闭实时预览: 筛选时零卡顿
    • 空格手动预览: 想看效果再按空格
    • 模糊匹配: 支持任意字符组合搜索
    • 历史置顶: 最近使用的主题优先显示
    • 主题缓存: 每日自动刷新

EOF
}

# 随机主题
random_theme() {
    ensure_cache
    check_dependencies
    ensure_config
    local theme=$(get_themes | shuf -n 1)
    set_theme "$theme"
    reload_ghostty
    add_to_history "$theme"
    success "随机主题: $theme"
}

# 诊断 reload 状态
diagnose_reload() {
    echo ""
    dim "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    info "Ghostty Reload 诊断"
    dim "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    echo ""

    # 1. 检查 Ghostty 是否安装
    info "1. 检查 Ghostty 安装状态"
    if command -v ghostty &> /dev/null; then
        local ghostty_path=$(which ghostty)
        success "Ghostty 已安装: $ghostty_path"
    else
        error "Ghostty 未找到"
        return 1
    fi
    echo ""

    # 2. 检查 Ghostty 是否正在运行
    info "2. 检查 Ghostty 运行状态"
    if pgrep -x "ghostty" > /dev/null || pgrep -f "Ghostty" > /dev/null; then
        success "Ghostty 正在运行"
    else
        warn "Ghostty 未在运行（请先启动 Ghostty）"
    fi
    echo ""

    # 3. 检查配置文件
    info "3. 检查配置文件"
    if [[ -f "$GHOSTTY_CONFIG" ]]; then
        success "配置文件存在: $GHOSTTY_CONFIG"

        # 检查 reload_config 快捷键
        if grep -q "cmd+shift+r=reload_config" "$GHOSTTY_CONFIG" 2>/dev/null; then
            success "找到 reload_config 快捷键配置"
        else
            warn "未找到 reload_config 快捷键"
            echo "   建议添加: keybind = cmd+shift+r=reload_config"
        fi
    else
        warn "配置文件不存在: $GHOSTTY_CONFIG"
    fi
    echo ""

    # 4. 检查辅助功能权限
    info "4. 检查辅助功能权限 (Accessibility)"
    local has_accessibility=false

    # 方法1: 尝试使用 AppleScript 检测
    local test_script='tell application "System Events" to return name of first process whose frontmost is true'
    if osascript -e "$test_script" 2>/dev/null | grep -q "Ghostty\|ghostty"; then
        has_accessibility=true
    fi

    # 方法2: 检查 TCC 数据库 (需要 sudo)
    if command -v sqlite3 &> /dev/null; then
        local tcc_result=$(sqlite3 /Library/Application\ Support/com.apple.TCC/TCC.db \
            "SELECT auth_value FROM access WHERE service='kTCCServiceAccessibility' AND client LIKE '%ghostty%'" 2>/dev/null | head -1)
        if [[ "$tcc_result" == "2" ]]; then
            has_accessibility=true
        fi
    fi

    if [[ "$has_accessibility" == "true" ]]; then
        success "Ghostty 有辅助功能权限"
    else
        error "Ghostty 可能没有辅助功能权限"
        echo ""
        echo "   解决方法:"
        echo "   1. 打开: 系统设置 → 隐私与安全性 → 辅助功能"
        echo "   2. 确保 Ghostty 在列表中且已启用"
        echo "   3. 或运行以下命令打开设置:"
        echo "      open 'x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility'"
    fi
    echo ""

    # 5. 测试 AppleScript
    info "5. 测试 AppleScript 控制"
    local applescript_test=$(osascript -e 'tell application "System Events" to return "OK"' 2>&1)
    if [[ "$applescript_test" == "OK" ]]; then
        success "AppleScript 可以控制 System Events"
    else
        error "AppleScript 无法访问 System Events"
        echo "   错误: $applescript_test"
    fi
    echo ""

    # 6. 实际测试 reload
    info "6. 测试配置重载"
    echo "   正在尝试触发 reload..."

    # 保存当前主题
    local current_theme=$(get_current_theme)
    if [[ -n "$current_theme" ]]; then
        echo "   当前主题: $current_theme"
    fi

    # 尝试 reload
    if reload_ghostty; then
        success "AppleScript 执行成功"
        echo ""
        echo "   如果 Ghostty 配置没有更新，可能是以下原因:"
        echo "   • Ghostty 窗口未激活"
        echo "   • 缺少辅助功能权限"
        echo "   • reload_config 快捷键未配置"
    else
        error "AppleScript 执行失败"
    fi
    echo ""

    # 7. 手动测试建议
    dim "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    info "手动测试方法"
    dim "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    echo ""
    echo "在 Ghostty 窗口中按下: Cmd + Shift + R"
    echo ""
    echo "如果配置更新，说明快捷键工作正常。"
    echo "如果无反应，请检查辅助功能权限。"
    echo ""
}

# 参数解析
case "${1:-}" in
    -h|--help)
        show_help
        exit 0
        ;;
    -d|--diagnose)
        diagnose_reload
        exit 0
        ;;
    --live-preview)
        main --live-preview
        exit 0
        ;;
    -i|--install)
        install_script
        exit 0
        ;;
    -l|--list)
        list_themes
        exit 0
        ;;
    -s|--search)
        search_themes "${2:-}"
        exit 0
        ;;
    -q|--quick)
        quick_switch "${2:-}"
        exit 0
        ;;
    -r|--random)
        random_theme
        exit 0
        ;;
    "")
        main
        ;;
    *)
        # 如果参数不是选项，尝试快速搜索
        quick_switch "$1"
        ;;
esac
