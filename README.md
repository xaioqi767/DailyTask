# 我的小世界 — My Little World

个人效率工具 iOS App，SwiftUI 开发。

## 功能

- **看板** — 每日名言、问候与小太阳统计、待办/习惯快捷操作、语音输入、自定义背景
- **待办** — 优先级（急/较急/不急）、小太阳奖励、专注计时
- **习惯** — 频率（每天/每周/每月）、打卡奖励、归档
- **统计** — 当天/本周/本月专注统计、月历网格
- **励志名言** — 快速语音记录
- **我的** — 界面管理、数据导入导出

## 技术栈

- SwiftUI + NavigationStack + TabView
- MVVM（Store 类管理数据）
- UserDefaults + JSONEncoder/Decoder 本地存储
- SFSpeechRecognizer 语音输入
- 自定义字体：霞鹜文楷（LXGW WenKai）

## 要求

- iOS 17.0+
- Xcode 16.0+

## 构建

```bash
cd SwiftApp
xcodebuild build -project MyLittleWorld.xcodeproj -scheme MyLittleWorld
```
