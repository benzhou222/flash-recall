# FlashRecall

基于间隔重复算法的智能复习应用，帮助你高效记忆学习中的重点内容。

![Version](https://img.shields.io/badge/version-1.0.0-blue)
![Flutter](https://img.shields.io/badge/Flutter-%E2%99%A5-red)
![Platform](https://img.shields.io/badge/platform-Android%20%7C%20iOS%20%7C%20Windows%20%7C%20macOS-green)

## 目录

- [功能特性](#功能特性)
- [技术栈](#技术栈)
- [快速开始](#快速开始)
- [项目结构](#项目结构)
- [核心算法](#核心算法)
- [使用指南](#使用指南)
- [数据兼容与升级](#数据兼容与升级)
- [打包发布](#打包发布)
- [常见问题](#常见问题)

---

## 功能特性

### 笔记管理
- **多格式内容**：支持纯文字、图片（拍照/相册选择）混合笔记
- **标签系统**：为笔记添加自定义标签，支持创建时自动补全已有标签
- **搜索过滤**：按关键词或标签快速查找笔记
- **编辑与删除**：完整的 CRUD 操作

### 智能复习
- **阶段制间隔重复算法**：每条笔记维护一个记忆阶段（1-31），根据评分（1-5）升降阶段，间隔随阶段增长
- **两种调度模式**：
  - *精确 24 小时*：从上次复习时刻起算固定时长
  - *日历日模式*：以午夜为边界，按日期计算到期
- **每日目标封顶**：候选复习数超过每日目标时，记忆最强的笔记自动顺延约 24 小时，优先复习薄弱内容
- **记忆质量记录**：每次复习记录评分历史，可在笔记详情中查看

### 用户体验
- **深色 / 浅色主题切换**与多种强调色
- **每日复习统计**：显示今日已完成复习数量与目标进度
- **图片预览**：全屏查看笔记中的图片
- **ZIP 备份导出/导入**：笔记与图片一并打包，支持合并/覆盖两种导入模式

---

## 技术栈

| 类别       | 选型                                  |
| ---------- | ------------------------------------- |
| 框架       | Flutter 3.x (Dart)                    |
| 本地存储   | Hive + hive_flutter                   |
| 状态管理   | Riverpod (flutter_riverpod)           |
| 路由       | Navigator + 自定义滑动路由（无第三方路由库） |
| 图片处理   | image_picker + file_picker            |
| ZIP 压缩   | archive                               |
| UUID       | uuid                                  |
| 日期格式化 | intl                                  |

---

## 快速开始

### 环境要求

- Flutter SDK >= 3.32（对应 Dart >= 3.8）
- Dart SDK >= 3.8.0 < 4.0.0
- Android Studio / VS Code + Flutter 插件
- （可选）Xcode for iOS 构建

### 安装与运行

```bash
# 克隆仓库
git clone <repository-url>
cd flash_recall

# 安装依赖
flutter pub get

# 生成 Hive adapter（修改模型后需重新运行）
dart run build_runner build --delete-conflicting-outputs

# 启动应用
flutter run

# 运行测试
flutter test
```

### 指定设备运行

```bash
# 查看可用设备
flutter devices

# 在特定设备上运行
flutter run -d <device-id>
```

---

## 项目结构

```
flash_recall/
├── lib/
│   ├── main.dart                    # 应用入口
│   ├── models/
│   │   ├── note.dart                # Note / ReviewRecord 数据模型
│   │   └── note.g.dart              # Hive adapter（自动生成）
│   ├── providers/
│   │   ├── notes_provider.dart      # 笔记状态管理 (Riverpod)
│   │   ├── theme_provider.dart      # 主题状态管理
│   │   └── export_provider.dart     # 导出/导入状态管理
│   ├── routes/
│   │   └── sliding_route.dart       # 自定义滑动页面路由
│   ├── screens/
│   │   ├── home_screen.dart         # 首页（复习面板 + 全部笔记）
│   │   ├── create_note_screen.dart  # 创建笔记
│   │   ├── note_detail_screen.dart  # 笔记详情 / 编辑
│   │   ├── review_screen.dart       # 复习界面
│   │   └── settings_screen.dart     # 设置页面
│   ├── services/
│   │   ├── storage_service.dart     # Hive 存储层
│   │   ├── review_algorithm.dart    # 阶段制间隔重复算法
│   │   ├── image_service.dart       # 图片选择与本地存储
│   │   └── export_import_service.dart # 数据导出/导入 (ZIP)
│   ├── utils/
│   │   ├── constants.dart           # 常量定义
│   │   ├── navigation_observer.dart # 全局导航观察器（搜索框失焦）
│   │   └── theme.dart               # 主题配置
│   └── widgets/
│       ├── note_card.dart           # 笔记卡片组件
│       ├── review_button_group.dart # 复习评分按钮组
│       ├── image_preview.dart       # 图片预览组件
│       └── image_full_screen_viewer.dart # 图片全屏查看
├── test/
│   ├── widget_test.dart             # 应用 smoke 测试
│   ├── legacy_adapter.dart          # 旧版 Hive schema 模拟器（迁移测试用）
│   ├── migration_test.dart          # 数据迁移兼容性测试
│   ├── review_algorithm_test.dart   # 复习算法测试
│   ├── storage_service_test.dart    # 存储层测试
│   └── export_import_test.dart      # 导出/导入测试
├── assets/                          # 静态资源
├── pubspec.yaml                     # 依赖配置
├── LICENSE
└── README.md
```

---

## 核心算法

### 阶段制间隔重复

本应用采用阶段制（stage-based）间隔重复算法，不依赖经典 SM-2 的 easiness factor。每条笔记维护：

- **stage（阶段，1-31）**：当前记忆强度等级
- **totalQ（累计质量分）**：所有历史评分之和，用于每日目标封顶时的优先级排序
- **reviewHistory**：每次复习的评分与时间记录

**评分含义（1-5）：**

| 评分 | 含义     |
| ---- | -------- |
| 1    | 完全忘记 |
| 2    | 很模糊   |
| 3    | 部分记得 |
| 4    | 较容易   |
| 5    | 完全记住 |

**阶段转移：**

```
newStage = clamp(stage + quality - 3, 1, 31)
```

即评分 5 升 2 级、评分 4 升 1 级、评分 3 不变、评分 2 降 1 级、评分 1 降 2 级（最低为 1）。

**间隔计算：**

```
stage == 1  -> 间隔 = 1 天
stage >= 2  -> 间隔 = growthMultiplier^(stage - 1) 天，上限 3650 天
```

倍增系数（growthMultiplier）可在设置中调整，默认 2.0（即每升一级间隔翻倍）。

**每日目标封顶（精确 24 小时模式）：** 未来 24 小时内到期的笔记若多于每日目标，则按 totalQ 升序排序，最强的若干条顺延至约 24 小时后，保证薄弱内容优先复习。

**日历日模式：** 下次复习时间取目标日期的午夜零点，而非精确 24 小时偏移。

---

## 使用指南

### 创建笔记
1. 点击底部「+」按钮进入创建页面
2. 输入文字内容，可选择添加图片
3. 添加标签（支持从已有标签中选择）
4. 保存后笔记将自动加入复习队列

### 复习流程
1. 首页显示待复习数量
2. 点击进入复习界面
3. 查看笔记内容后选择记忆质量评分（1-5）
4. 系统自动计算下次复习时间并跳转下一条

### 设置项
- **每日复习目标**：控制每日待复习队列的容量
- **倍增系数**：控制复习间隔的增长速度（默认 2.0）
- **日历日模式**：切换为按日期边界计算到期时间
- **深色模式**：切换应用主题
- **强调色**：选择应用主题色
- **导出/导入备份**：将全部笔记与图片打包为 ZIP 备份文件

---

## 数据兼容与升级

应用升级时**旧数据自动兼容，无需手动迁移，不会丢失数据**：

- 存储基于 Hive 的「字段索引-值」二进制格式：升级后模型新增字段自动取默认值，删除的旧字段在读取时被忽略，其余字段（内容、图片、标签、阶段、累计质量分、复习历史、下次复习时间）原样保留。
- 早期版本使用 SM-2 字段（easeFactor / interval / status），升级后这些字段不再写入，但历史笔记的阶段与复习记录完整迁移到新的阶段制算法。
- 该兼容性由 `test/migration_test.dart` 持续验证：测试用旧版 schema 写入数据，再用新版 adapter 读取并逐字段断言。

---

## 打包发布

### Android

```bash
# Release APK
flutter build apk --release
# 输出: build/app/outputs/flutter-apk/app-release.apk

# Split APKs（按 ABI 拆分，减小包体积）
flutter build apk --release --split-per-abi

# App Bundle（Google Play 上架）
flutter build appbundle --release
```

### iOS

```bash
# 编译（需 macOS + Xcode）
flutter build ios --release

# 生成 IPA：打开 Runner.xcworkspace → Product → Archive → Distribute App
```

> **注意：** iOS 无法直接安装 IPA，需通过 TestFlight、App Store 或 Ad Hoc 分发。详见 [Apple Developer Documentation](https://developer.apple.com/distribute/)。

### Windows / macOS

```bash
flutter build windows --release
flutter build macos --release
```

---

## 常见问题

### Q: 修改数据模型后如何更新？

修改 `models/note.dart` 中的字段后，需重新生成 Hive adapter：

```bash
dart run build_runner build --delete-conflicting-outputs
```

注意：Hive 按字段索引序列化数据，**不要重排已有字段的 `@HiveField` 索引**，否则旧数据会错位；删除字段时保留索引空洞即可。

### Q: 应用数据存储在哪里？

所有笔记和设置存储在设备本地的 Hive 数据库中。图片文件保存在应用的 Documents/images/ 目录下。**删除笔记或移除图片引用时会自动清理关联的图片文件**。

### Q: 存储空间会无限增长吗？

文本数据占用极小（10,000 篇笔记约 5-10 MB）。主要存储消耗来自图片附件，建议合理控制每篇笔记的图片数量和大小。设置中的每日复习计数键会自动清理 30 天前的旧记录，不会无限增长。

### Q: 如何备份和恢复数据？

使用设置页面中的「导出备份」将全部笔记与图片打包为 ZIP 文件（含 data.json 元数据与 images/ 目录）。导入时可选择**合并模式**（保留现有笔记，按最近复习时间取较新版本）或**覆盖模式**（清空现有数据后导入）。旧版本导出的备份也可被新版应用宽容解析导入。

---

## License

MIT License. See [LICENSE](LICENSE) for details.