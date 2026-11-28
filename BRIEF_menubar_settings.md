# 任务书：权限分级进菜单栏

## 背景与目标

铭培不想每次在 OpenCode 里敲 `/permission-classes`。他要一个常驻菜单栏的图标，点开就能进设置。插件现在的设置窗口已经有一个原生程序 `bin/permission-settings`（Objective-C，六行三档，可 `--print` 打印 JSON），本任务就是给它加一个菜单栏入口。

## 形态

一个轻量的菜单栏常驻项，属于这个插件自己，不依附案头（Docket）的状态栏。

菜单内容三项，顺序如下。

1. 权限分级设置… —— 打开现有的设置窗口，等价于 `bin/permission-settings`。
2. 打开台账 —— 用默认程序打开 `~/Library/Application Support/opencode/permission-notify/ledger.jsonl`；文件不存在时置灰并在菜单里写「台账尚未生成」。
3. 退出 —— 关掉这个菜单栏进程，不影响 OpenCode 与插件本体。

点击图标本身也直接打开设置窗口，菜单只在右键或长按时出来。图标用模板图（template image），深浅色主题都自适应，不要用彩色。

## 进程与启动

- 菜单栏进程必须是独立常驻的，不能依赖 OpenCode 是否在运行。
- 用 LaunchAgent 在登录时启动，`RunAtLoad`，`KeepAlive` 关闭（用户点「退出」后不再自动拉起，直到下次登录）。
- 提供 `scripts/install-menubar.sh` 与 `scripts/uninstall-menubar.sh`，前者写 plist 到 `~/Library/LaunchAgents/` 并 `launchctl bootstrap`，后者 `bootout` 并删 plist。安装脚本可重复执行。
- 安装脚本不要静默改动系统：执行后打印它做了什么，卸载脚本同理。
- 不改动 OpenCode 的配置文件，不动宿主应用包。

## 实现建议（可按实际情况调整）

复用 `native/permission-settings.m` 里的窗口代码，抽成可被两种入口调用的形式，或者在菜单栏进程里 fork/exec 现有二进制。不要复制一份窗口实现出来，两份会分叉。

## 验收（真机，逐条）

1. 跑安装脚本后，菜单栏出现图标，重启后仍在。
2. 点图标，设置窗口弹出，六行三档可见可改，改完落盘到 settings.json。
3. 右键菜单三项顺序正确，台账项能打开文件。
4. 台账不存在时，该项置灰并有提示文案。
5. 点「退出」，图标消失，OpenCode 与插件功能不受影响；再登录后自动回来。
6. 跑卸载脚本，图标消失，LaunchAgent 记录清除，`launchctl list` 里看不到残留。
7. 深色与浅色主题下图标都清楚可辨。
8. 构建通过，贴输出。

## 边界

只改 permission-notify 仓库。不碰 docket、openclaw-inbox、OpenCode 宿主包。可以本地提交，不推送，版本号不动。安装与卸载脚本要能在不改任何全局配置的情况下完成。

## 交付

更新 `HANDOFF.md`，写清安装、卸载、菜单项、以及它和设置窗口共用同一份代码的实现位置。
