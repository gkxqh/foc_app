<a href="https://foc.feiyang.ac.cn">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/banner.webp">
    <source media="(prefers-color-scheme: light)" srcset="assets/banner-light.webp">
    <img src="assets/banner-light.webp" alt="云上飞扬：四川大学飞扬俱乐部的设备报修服务平台客户端">
  </picture>
</a>

![version](https://img.shields.io/badge/version-2.0.0-FF5340)

![platform](https://img.shields.io/badge/platform-Android%20%7C%20iOS%20%7C%20Web-blue)

![flutter](https://img.shields.io/badge/Flutter-3.x-02569B?logo=flutter)

![dart](https://img.shields.io/badge/Dart-3.x-0175C2?logo=dart)

![license](https://img.shields.io/badge/license-private-lightgrey)

**云上飞扬（Feiyang on Cloud）** 是四川大学飞扬俱乐部为全校师生打造的一体化设备服务平台客户端，包括报修、技术员接单维修、查阅维修知识库、参与社团活动等功能。**2.0.0 正式版已上线**——界面与交互全面升级，并新增飞扬统一身份认证、内置 Wiki 知识库、维修工具箱，以及“飞扬娘”。

- 正式网页版：<https://app.feiyang.ac.cn>
- 项目介绍页：<https://foc.feiyang.ac.cn>
- 知识库：<https://wiki.feiyang.ac.cn>（App 中亦内置 Wiki）
- 统一身份认证：<https://account.feiyang.ac.cn>

## 功能

### 🛠 报修与工单

- 引导式报修表单：设备信息、故障描述与图片上传
- 工单全流程可视：报修 → 接单 → 维修 → 双向确认 → 完成 / 取消
- **接单广场**：待接单工单加急置顶，按校区筛选、按等待时长或发布时间排序，直接接单
- 扫码接单 / 转单码接单，转单二维码动态生成，凭据用后轮换
- 维修凭证拍照上传、异常工单强制关闭，状态变更短信 / 邮件通知

### 🧰 技术员工作台

- 工作台按身份聚合：普通用户看报修进度，技术员看待接单与在修单
- 接单意愿、跨校区接单、同时接单上限管理
- 技术员英雄榜（总榜 / 月榜）、年度维修总结、可翻转的技术员证

### 📚 Wiki 知识库

- 内置[飞扬 Wiki](https://wiki.feiyang.ac.cn)：栏目浏览、标签索引、阅读路径、全文检索
- 正文按 Markdown 源渲染，上下篇翻页，跟随深色模式
- 索引与页面清单落盘，**离线可搜**，数据可能滞后时会明确提示

### 🏭 大修模块

- 对接线下集中维修系统（独立后端）：**值班台 / 技术员 / 管理员**三种身份
- 领机码扫码绑定，工单状态机：待接机 → 已分配 → 维修中 → 待通知 → 待取机 → 完成
- 主 App 已登录时自动绑定身份进入，未登录则登录后自动继续

### 🧰 维修工具箱

- 显卡驱动、系统镜像等常用维修资源速查与官网直达
- 网络诊断：多目标连通性探测与常用网络命令参考

### 🔐 账号与安全

- **飞扬账号登录**（飞扬统一身份认证）：系统浏览器 OIDC 授权码 + PKCE，支持通行密钥 / 扫码 / 邮箱验证码 / 短信验证码四通道，未注册手机号登录时自动建号
- 15 分钟 JWT access + 30 天轮换 refresh，静默续期，旧 refresh 用后作废
- 过渡兜底：原本的短信验证码登录、已登录设备扫码授权
- 账号中心原生内嵌：资料、头像、邮箱绑定、通行密钥管理、登录设备管理
- 「记住此设备」多账号一键切换、换绑手机号、账号注销

### 🎀 飞扬娘

- 全新「飞扬娘」上线：登录迎宾、空态、完成、报错、深夜等场景对应不同姿态与台词
- 两种语气人设可自行探索
- 点击有互动台词，连点有彩蛋；深浅色各有一套资产变体
- 每个展示位可单独关闭

### 🎨 界面与系统集成

- 自研 **fy 设计系统**：切角形状、三色条动效、40px 网格底纹、深浅双主题
- 全局文字大小调节、应用内切换桌面图标（多款图标即时生效）
- Android 桌面小组件：「接单工作台」与「我的报修」，点击直达对应页面
- 应用内检查更新并下载安装（Android）

## 使用

| 渠道                      | 地址                                                     |
| ----------------------- | ------------------------------------------------------ |
| 网页版（2.0.0）              | <https://app.feiyang.ac.cn>                            |
| Android / macOS（v2.0.0） | <https://github.com/gkxqh/foc_app/releases/tag/v2.0.0> |
| 安卓镜像（arm64，始终指向最新正式版）   | <https://app.feiyang.ac.cn/apk/foc_app_arm64.apk>      |
| 项目介绍页                   | <https://foc.feiyang.ac.cn>                            |

## 技术栈

| 类别          | 选型                                          |
| ----------- | ------------------------------------------- |
| 框架          | Flutter 3.x / Dart 3.x                      |
| 状态管理        | Provider（`ChangeNotifier`）                  |
| 网络层         | Dio 5.x（Bearer 注入、401 自动登出、错误防御）            |
| 统一身份认证      | flutter_web_auth_2（系统浏览器 OIDC + PKCE S256）  |
| 扫码 / 二维码    | mobile_scanner · qr_flutter                 |
| Markdown 渲染 | flutter_markdown_plus（公告、Wiki 正文、条款）        |
| 图片          | image_picker + 七牛云直传 · cached_network_image |
| 桌面小组件       | home_widget（原生 RemoteViews 快照模式）            |
| 应用内更新       | package_info_plus + GitHub Release API      |
| 动态图标        | flutter_dynamic_icon_plus                   |
| 本地存储        | shared_preferences                          |

## 项目结构

```text
lib/
├── core/          # 网络层、接口常量、响应式断点、主题
├── fy/            # 设计系统：令牌、深浅主题、切角形状、动效与基础组件
├── mascot/        # 飞扬娘：姿态库、台词库、互动与展示位配置
├── models/        # 数据实体与序列化
├── services/      # REST 封装：工单 / Wiki / 大修 / OIDC / 账号中心 / 更新 / 小组件
├── providers/     # 业务状态管理
├── shell/         # 应用骨架：工作台 / 服务 / 我的
└── views/         # auth · tickets · overhaul · wiki · toolbox · account · activity · profile …
```

## 快速开始

```bash
git clone -b v2 https://github.com/gkxqh/foc_app.git
cd foc_app
flutter pub get

flutter run -d chrome            # 浏览器预览
flutter run                      # iOS / Android 真机或模拟器
```

> 登录使用飞扬账号（未注册手机号在登录时自动建号），过渡期也可用短信验证码或扫码授权。后端接口基址：`https://focapi.feiyang.ac.cn`。

## 开发与质量

提交前确保静态分析与测试全绿：

```bash
flutter analyze     # 静态分析（应无 error / warning）
flutter test        # 单元 + Widget 测试（大修状态机、通行密钥、吉祥物资产与互动、Wiki、扫码登录等 31 个文件）
```

设计预览与本地 Web 服务：

```bash
# 把关键界面在深浅主题、各种尺寸下渲染成图片（build/design_preview/）
flutter test test/design_preview_test.dart --dart-define=FY_PREVIEW=true --update-goldens

# 本地 Web 预览：构建后由静态服务提供（no-store，刷新即最新）
flutter build web --release --base-href=/ --pwa-strategy=none   # Git Bash 需先 export MSYS2_ARG_CONV_EXCL='*'
python tool/preview_server.py   # http://127.0.0.1:8123
```

资源生成脚本（图标、Logo、吉祥物、小组件色板）：

```bash
dart run tool/gen_icon.dart            # 主图标与 Android 自适应前景
dart run tool/gen_logo.dart            # Logo 备用图标（黑/白底）
dart run tool/gen_preview_icons.dart   # 设置页预览缩略图
dart run tool/gen_widget_colors.dart   # 桌面小组件色板（改工单状态色后必须重跑）
python tool/gen_mascot.py              # 飞扬娘姿态/表情/立绘管线（裁边、缩放、深色变体）
```

## 文档

> ⚠️ 本仓库为**公开仓库**。架构、接口真实行为、部署路径与服务端补丁清单等运维细节均**不入库**，只在本地工作区维护。需要请向维护者索取。对外措辞用「源码公开」而非「开源」。

## 相关项目

- [fyscu/wiki](https://github.com/fyscu/wiki) — 飞扬 Wiki，App 内置知识库的源站点
- [gkxqh/foc\_fe](https://github.com/gkxqh/foc_fe) — 微信小程序「云上飞扬」（原版生产前端）
- `gkxqh/fy_auth` — 统一身份认证与账号中心（account.feiyang.ac.cn）

---

Powered By [四川大学飞扬俱乐部研发部](https://lab.feiyang.ac.cn/)
