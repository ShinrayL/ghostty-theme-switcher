# Ghostty Theme Switcher (优化版)

高性能的 Ghostty 终端交互式主题快速切换器，支持防抖预览和智能模糊搜索。

## 性能优化

| 优化项 | 效果 |
|--------|------|
| **防抖预览** | 停止移动 250ms 后才触发预览，告别卡顿 |
| **文件锁** | 避免并发 AppleScript 调用 |
| **主题缓存** | 每日自动刷新，启动更快 |
| **历史置顶** | 最近使用的主题优先显示 |
| **模糊匹配** | 任意字符组合搜索，快速定位 |

## 安装

### 一键安装（推荐）

```bash
curl -fsSL https://raw.githubusercontent.com/ShinrayL/ghostty-theme-switcher/main/install.sh | bash
```

或

```bash
wget -qO- https://raw.githubusercontent.com/ShinrayL/ghostty-theme-switcher/main/install.sh | bash
```

一键安装脚本会自动：
- 检测操作系统（macOS/Linux）
- 检测并安装缺失的依赖（fzf、Ghostty）
- 下载并安装 gstheme 到 `~/.local/bin`
- 自动配置 PATH（可选）

### 手动安装

#### 依赖

```bash
brew install fzf
```

#### 安装

```bash
chmod +x ghostty-theme-switcher.sh
./ghostty-theme-switcher.sh --install
```

## 使用方法

### 交互模式（推荐 - 默认流畅模式）

```bash
gstheme
```

**交互快捷键（默认模式 - 筛选零卡顿）:**
| 按键 | 功能 |
|------|------|
| 输入文字 | **模糊搜索**主题，实时过滤 463+ 个主题 |
| `↑` / `↓` | 移动选择（**不预览**，最流畅） |
| `空格` | **预览**当前选中的主题 |
| `Enter` | 确认保存选中主题 |
| `ESC` / `Ctrl+C` | 取消并恢复原主题 |
| `Ctrl+R` | 刷新主题列表 |

**交互快捷键（实时预览模式 - 可能卡顿）:**
```bash
gstheme --live-preview
```
| 按键 | 功能 |
|------|------|
| 输入文字 | **模糊搜索**主题 |
| `↑` / `↓` | 移动选择（**实时预览**，可能卡顿） |
| `空格` | 强制预览当前主题 |
| `Enter` | 确认保存选中主题 |

### 快速切换

```bash
# 快速切换到第一个匹配的主题（无需交互）
gstheme -q dracula
gstheme --quick "solarized"

# 直接传递关键词（等效于 -q）
gstheme dark
```

### 搜索主题

```bash
# 搜索但不切换，显示所有匹配结果
gstheme -s "dark"
gstheme --search "light"
```

### 随机主题

```bash
gstheme -r
gstheme --random
```

### 列出所有主题

```bash
gstheme -l
gstheme --list
```

### 命令行选项

```bash
gstheme -h, --help              # 显示帮助信息
gstheme -d, --diagnose          # 诊断 reload 状态
gstheme --live-preview          # 开启实时预览（筛选时可能卡顿）
gstheme -i, --install           # 安装到 ~/.local/bin/gstheme
gstheme -l, --list              # 列出所有 463+ 个主题
gstheme -s, --search <关键词>    # 搜索主题（不切换）
gstheme -q, --quick <关键词>     # 快速切换到第一个匹配的主题
gstheme -r, --random            # 随机切换一个主题
```

## 模糊匹配说明

交互模式下，直接输入关键词即可模糊匹配：

```
输入: "drac"
匹配: "Dracula", "Dracula+", "Dracula (Official)" ...

输入: "sol dark"
匹配: "Solarized Dark", "Solarized Dark Higher Contrast" ...

输入: "mon oce"
匹配: "Monokai Ocean" ...
```

**匹配规则:**
- 不区分大小写
- 任意字符组合都能匹配
- 按使用频率和历史置顶排序

## 工作原理

### 预览模式

**默认模式（推荐）：**
- 移动选择时**不预览**，筛选零卡顿
- 按**空格键**才触发预览
- 适合快速浏览和筛选主题

**实时预览模式（`--live-preview`）：**
```
用户移动 ↓
  ↓
等待 250ms（无新输入）
  ↓
修改配置文件 → 触发 Ghostty 重载
```

### 模糊匹配算法

fzf 的 `--exact` 模式配合 `--tiebreak=begin,index`，确保：
1. 前缀匹配优先
2. 历史使用过的主题置顶（★ 标记）
3. 实时过滤 463+ 主题无延迟

### 智能缓存

| 缓存类型 | 位置 | 有效期 |
|----------|------|--------|
| 主题列表 | `~/.cache/ghostty-theme-switcher/themes.list` | 1 天 |
| 使用历史 | `~/.cache/ghostty-theme-switcher/history` | 永久（最近 20 个） |

## 文件结构

```
~/.cache/ghostty-theme-switcher/
├── themes.list       # 主题列表缓存
├── history           # 最近使用记录（20个）
└── preview.lock      # 预览文件锁

~/.config/ghostty/
└── config            # Ghostty 配置文件
```

## 诊断 Reload 问题

如果主题切换后 Ghostty 没有自动 reload，可以使用诊断命令：

```bash
gstheme -d
gstheme --diagnose
```

诊断会检查以下内容：
1. Ghostty 是否安装
2. Ghostty 是否正在运行
3. 配置文件和 reload 快捷键配置
4. 辅助功能权限 (Accessibility)
5. AppleScript 是否能控制 System Events
6. 实际测试 reload 是否生效

### 启动慢

```bash
# 手动刷新缓存
rm ~/.cache/ghostty-theme-switcher/themes.list
gstheme
```

### 预览不工作

1. 确保 Ghostty 正在运行
2. 检查是否有 `cmd+shift+r=reload_config` 配置：
   ```bash
   grep reload_config ~/.config/ghostty/config
   ```

### 模糊匹配不准确

fzf 默认使用智能匹配，如需精确匹配：
- 使用 `'word` 前缀精确匹配
- 使用 `^word` 匹配开头
- 使用 `word$` 匹配结尾

## 系统要求

- macOS（使用 AppleScript 触发重载）
- Ghostty 终端
- fzf (`brew install fzf`)
- Bash

## 许可证

MIT
