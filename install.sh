#!/bin/bash
#
# Ghostty Theme Switcher - 一键安装脚本
# 支持 macOS 和 Linux，自动检测并安装依赖
#

set -e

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

# 检测操作系统
detect_os() {
    if [[ "$OSTYPE" == "darwin"* ]]; then
        echo "macos"
    elif [[ "$OSTYPE" == "linux-gnu"* ]] || [[ "$OSTYPE" == "linux"* ]]; then
        echo "linux"
    else
        echo "unknown"
    fi
}

# 检测包管理器
detect_package_manager() {
    if command -v brew &> /dev/null; then
        echo "brew"
    elif command -v apt-get &> /dev/null; then
        echo "apt"
    elif command -v yum &> /dev/null; then
        echo "yum"
    elif command -v dnf &> /dev/null; then
        echo "dnf"
    elif command -v pacman &> /dev/null; then
        echo "pacman"
    else
        echo "none"
    fi
}

# 检查命令是否存在
check_command() {
    command -v "$1" &> /dev/null
}

# 安装 fzf
install_fzf() {
    local os="$1"
    local pkg_manager="$2"

    info "正在安装 fzf..."

    case "$pkg_manager" in
        brew)
            brew install fzf
            ;;
        apt)
            sudo apt-get update && sudo apt-get install -y fzf
            ;;
        yum)
            sudo yum install -y fzf || {
                # 从源码安装
                git clone --depth 1 https://github.com/junegunn/fzf.git ~/.fzf
                ~/.fzf/install --all
            }
            ;;
        dnf)
            sudo dnf install -y fzf
            ;;
        pacman)
            sudo pacman -S --noconfirm fzf
            ;;
        *)
            # 通用安装方式
            if [[ ! -d ~/.fzf ]]; then
                git clone --depth 1 https://github.com/junegunn/fzf.git ~/.fzf
            fi
            ~/.fzf/install --all
            ;;
    esac
}

# 安装 Ghostty (仅限 macOS)
install_ghostty_macos() {
    info "正在安装 Ghostty..."

    if check_command brew; then
        brew install --cask ghostty
    else
        error "需要 Homebrew 来安装 Ghostty"
        echo "请先安装 Homebrew: https://brew.sh"
        return 1
    fi
}

# 检查并安装依赖
check_and_install_dependencies() {
    local os="$1"
    local pkg_manager="$2"
    local missing_deps=()

    echo ""
    dim "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    info "检测依赖"
    dim "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    echo ""

    # 检查 fzf
    if check_command fzf; then
        local fzf_version=$(fzf --version | head -1)
        success "fzf 已安装 ($fzf_version)"
    else
        warn "fzf 未安装"
        missing_deps+=("fzf")
    fi

    # 检查 Ghostty
    if check_command ghostty; then
        success "Ghostty 已安装"
    else
        warn "Ghostty 未安装"
        if [[ "$os" == "macos" ]]; then
            missing_deps+=("ghostty")
        else
            error "Ghostty 暂不支持自动安装（仅支持 macOS）"
            echo "请手动安装 Ghostty: https://ghostty.org/download"
            return 1
        fi
    fi

    # 检查 git（用于下载）
    if check_command git; then
        success "git 已安装"
    else
        warn "git 未安装"
        missing_deps+=("git")
    fi

    echo ""

    # 安装缺失的依赖
    if [[ ${#missing_deps[@]} -gt 0 ]]; then
        info "需要安装以下依赖: ${missing_deps[*]}"
        echo ""

        for dep in "${missing_deps[@]}"; do
            case "$dep" in
                fzf)
                    install_fzf "$os" "$pkg_manager"
                    ;;
                ghostty)
                    if [[ "$os" == "macos" ]]; then
                        install_ghostty_macos
                    fi
                    ;;
                git)
                    error "请先安装 git"
                    exit 1
                    ;;
            esac
        done
    else
        success "所有依赖已安装"
    fi
}

# 下载并安装 gstheme
install_gstheme() {
    local install_dir="${HOME}/.local/bin"
    local script_name="gstheme"

    echo ""
    dim "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    info "安装 gstheme"
    dim "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    echo ""

    # 创建安装目录
    if [[ ! -d "$install_dir" ]]; then
        info "创建目录: $install_dir"
        mkdir -p "$install_dir"
    fi

    # 下载脚本
    local repo_url="https://raw.githubusercontent.com/ShinrayL/ghostty-theme-switcher/main/ghostty-theme-switcher.sh"
    local temp_file=$(mktemp)

    info "正在下载 gstheme..."
    if check_command curl; then
        curl -fsSL "$repo_url" -o "$temp_file"
    elif check_command wget; then
        wget -q "$repo_url" -O "$temp_file"
    else
        error "需要 curl 或 wget 来下载"
        exit 1
    fi

    # 验证下载
    if [[ ! -s "$temp_file" ]]; then
        error "下载失败"
        rm -f "$temp_file"
        exit 1
    fi

    # 安装
    cp "$temp_file" "${install_dir}/${script_name}"
    chmod +x "${install_dir}/${script_name}"
    rm -f "$temp_file"

    success "已安装到 ${install_dir}/${script_name}"

    # 检查 PATH
    echo ""
    if [[ ":$PATH:" != *":${install_dir}:"* ]]; then
        warn "${install_dir} 不在 PATH 中"
        echo ""
        echo "请添加以下行到你的 shell 配置文件:"
        echo ""
        echo "  export PATH=\"\$PATH:${install_dir}\""
        echo ""

        # 自动添加
        local shell_rc=""
        if [[ "$SHELL" == */zsh ]]; then
            shell_rc="${HOME}/.zshrc"
        elif [[ "$SHELL" == */bash ]]; then
            shell_rc="${HOME}/.bashrc"
        else
            shell_rc="${HOME}/.profile"
        fi

        read -p "是否自动添加到 ${shell_rc}? (y/N) " -n 1 -r
        echo ""
        if [[ $REPLY =~ ^[Yy]$ ]]; then
            echo "export PATH=\"\$PATH:${install_dir}\"" >> "$shell_rc"
            success "已添加到 ${shell_rc}"
            info "请运行: source ${shell_rc}"
        fi
    else
        success "${install_dir} 已在 PATH 中"
    fi
}

# 验证安装
verify_installation() {
    echo ""
    dim "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    info "验证安装"
    dim "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    echo ""

    export PATH="$PATH:${HOME}/.local/bin"

    if check_command gstheme; then
        success "gstheme 安装成功"
        echo ""
        gstheme --help | head -20
    else
        error "gstheme 安装失败"
        return 1
    fi
}

# 主函数
main() {
    clear
    echo ""
    dim "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    echo "  Ghostty Theme Switcher - 一键安装"
    dim "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    echo ""

    # 检测系统
    local os=$(detect_os)
    local pkg_manager=$(detect_package_manager)

    info "操作系统: $os"
    info "包管理器: $pkg_manager"

    if [[ "$os" == "unknown" ]]; then
        error "不支持的操作系统: $OSTYPE"
        exit 1
    fi

    if [[ "$os" != "macos" ]]; then
        warn "当前仅完整支持 macOS"
        echo "Ghostty 目前主要为 macOS 应用"
        read -p "是否继续? (y/N) " -n 1 -r
        echo ""
        if [[ ! $REPLY =~ ^[Yy]$ ]]; then
            exit 0
        fi
    fi

    # 检查并安装依赖
    check_and_install_dependencies "$os" "$pkg_manager"

    # 安装 gstheme
    install_gstheme

    # 验证安装
    verify_installation

    echo ""
    dim "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    success "安装完成!"
    dim "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    echo ""
    echo "使用方法:"
    echo "  gstheme                    # 启动交互式选择"
    echo "  gstheme --help             # 查看帮助"
    echo "  gstheme --diagnose         # 诊断 reload"
    echo ""
}

# 处理参数
case "${1:-}" in
    -h|--help)
        echo "Ghostty Theme Switcher - 一键安装脚本"
        echo ""
        echo "用法:"
        echo "  curl -fsSL https://raw.githubusercontent.com/ShinrayL/ghostty-theme-switcher/main/install.sh | bash"
        echo ""
        echo "或本地运行:"
        echo "  ./install.sh"
        echo ""
        exit 0
        ;;
esac

main
