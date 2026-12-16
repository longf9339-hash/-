# KotobaNote / ことばノート

**日语学习 · 中日离线辞书 · Android / iOS**

当前源码版本：**v0.5.0+26**（构建待验证）；最近成功安装包为 v0.5.0+25。

[![Build mobile prototype](https://github.com/longf9339-hash/-/actions/workflows/build.yml/badge.svg)](https://github.com/longf9339-hash/-/actions/workflows/build.yml)

面向日常生活、JLPT 备考与日本职场的个人日语学习工具。蓝色 Material 3 界面，支持深色模式、离线查词和本地学习记录。

## 下载与安装

最近一次已验证成功的构建：[v0.5.0+25 · GitHub Actions #49671138883](https://github.com/longf9339-hash/-/actions/runs/49671138883)。

| 平台 | 安装包 | 安装方式 |
| --- | --- | --- |
| Android | [KotobaNote-APK](https://github.com/longf9339-hash/-/actions/runs/49671138883/artifacts/16941462088) | 解压后安装 APK；使用固定发布签名，保留原有应用标识 |
| iOS | [KotobaNote-iOS-unsigned](https://github.com/longf9339-hash/-/actions/runs/49671138883/artifacts/16941973781) | 未签名 IPA，需使用兼容的签名或安装方式 |

GitHub Artifacts 下载可能需要登录，且有保留期限。若上述构建产物过期，请前往 [Actions](https://github.com/longf9339-hash/-/actions) 查找最新成功构建。不要卸载旧版再升级，以免丢失本地记录；建议先在软件设置导出 JSON 备份。

## 功能概览

| 模块 | 内容 |
| --- | --- |
| 离线辞书 | 日语、假名、中文及罗马字查询；Tomoshi 中日词库、词条清理、释义编号、读音去重、来源显示 |
| 词条学习 | 东京式音调参考、动词形容词活用、例句高亮、逐词查词、原形识别、部分词汇近义辨析和口语标注 |
| 词汇专题 | N1–N5 本地参考词汇，旧版1–4级在线资料，医疗护理日语 |
| 单词本 | 自定义分类、收藏、侧滑操作、批量管理、FSRS 间隔复习、学习热力图 |
| 阅读 | 本地 EPUB、剪贴板快速查词、图片 OCR、离线句子分析及振假名、SRT/VTT/TXT 字幕导入 |
| 语音 | 系统日语朗读、语速调节、跟读语音识别与文本匹配参考 |
| 扩展 | Yomitan 文本词典导入、Anki TSV 导入/导出、NHK 简明日语新闻入口 |
| AI | ChatGPT / DeepSeek 网页入口及可配置的 AI 接口；需用户自行配置相关服务 |
| 数据 | 本地保存，JSON 备份恢复，可选自建 HTTPS 同步服务 |

## JLPT 补充资料

保留本地 N1–N5 参考词汇，同时提供以下原网页。旧等级不等同于现代 JLPT 官方词汇表，N3 使用过渡参考资料，不直接改变本地词条等级。

| 现行等级 | 旧版参考 |
| --- | --- |
| N1 | [旧1级](https://www7a.biglobe.ne.jp/nifongo/data/noryoku_1.html) |
| N2 | [旧2级](https://www7a.biglobe.ne.jp/nifongo/data/noryoku_2.html) |
| N3 | 旧2级、旧3级（过渡参考） |
| N4 | [旧3级](https://www7a.biglobe.ne.jp/nifongo/data/noryoku_3.html) |
| N5 | [旧4级](https://www7a.biglobe.ne.jp/nifongo/data/noryoku_4.html) |

在线资料保留原网页的汉字、假名、音调和繁体中文释义。支持选词后查本地辞书、在词条详情中尝试定位原表。未确认再分发授权，不将完整网页数据打包到应用中。页面内完全相同的行尝试自动隐藏；不同网页之间尚未进行统一词条合并。

## 版本更新

- **v0.5.0+26**：考级词汇合集联网解析旧版表格并原生显示，合并本地词条、搜索、朗读和收藏，未打包网页数据。

完整记录见 [CHANGELOG.md](CHANGELOG.md)。

- **v0.5.0+25**：修复旧版 JLPT 词条详情跳转的括号语法错误；Android 与 iOS 构建成功。
- **v0.5.0+24**：搜索和 JLPT 列表重复词条合并显示，保留不同读音及不同释义；原始资料和用户收藏不删除。
- **v0.5.0+22–23**：加入旧1–4级在线参考资料，按 N1–N5 对应关系提供补充入口及词条定位。
- **v0.5.0+21**：沉浸学习、逐词查词、字幕、护理日语、跟读、Anki TSV、学习热力图，增加安装包体积报告及回归测试。
- **v0.4.9**：重新设计主题、每日一词、学习卡片、词条详情与单词本侧滑操作。
- **v0.4.8**：清理辞书编码、假名去重、音调参考、Yomitan 导入及学习源整理。

## 轻量化与隐私

优先复用 SQLite、Kuromoji、FSRS 和系统语音服务，不内置大型 AI、额外分词模型或语音模型。翻译语言包可按需下载。在线词表及新闻无需打包。构建产物附有安装包大小分析报告（android-size.txt / ios-size.txt）；实际大小以报告为准。

系统跟读识别可能联网，主动点击后才请求麦克风权限，不保存录音；文本匹配并非音素级发音评分。AI 请求及在线网页可能发送用户选择的内容至对应服务，请勿导入患者可识别信息或其他敏感资料。护理专区仅用于语言学习，不代替临床指示。

## 开发与构建

Windows：安装 Flutter、Python 3.10+、Android SDK 及 JDK 21。在项目根目录运行：

```bash
python bootstrap.py
python tools/build_dictionary.py
python tools/prepare_morphology.py
python tools/prepare_learning_data.py
python tools/prepare_examples.py
flutter pub get
flutter run
```

iOS 需要 macOS/Xcode。GitHub Actions 使用 Flutter stable 分别构建 Android APK 和未签名 IPA，运行后端测试、Flutter analyze 和辞书回归测试。Android 固定发布证书通过 SHA-256 核验；不要替换现有签名密钥。不要提交密钥或个人数据库。

自建同步/OCR 后端及旧版操作说明见 [历史开发说明](docs/legacy-setup.md)，旧版功能描述仅供参考，以当前源码为准。

## 开源来源与许可

- [Tomoshi 中日词库](https://github.com/tomoshi-app/tomoshi-dict-data) / EDRDG，CC BY-SA 4.0；转换脚本及上游声明见仓库工具和构建生成的 OPEN_DATA_NOTICE.md。
- JMdict / Tatoeba 例句索引及关联译文，按上游声明和 CC BY 2.0 FR 等适用许可注明来源。
- Kanjium 音调参考，CC BY-SA 4.0。
- Kuromoji / IPADIC、FSRS、Yomitan 导入格式、Flutter Slidable、Flutter Staggered Grid View 等依赖及学习数据见应用内开源许可和各自上游项目。
- 在线旧版能力试验资料来自原网站，保留来源并通过原页面访问，不声明其为本项目原创或现行官方清单。

## 当前限制

完整 APKG、桌面小组件、全词库近义辨析、音素级发音评估、自动下载 YouTube 字幕与完整词汇知识图谱尚未完成。最新版已通过云端构建；手机端全部交互、语音服务及在线页面定位仍需实际设备验证。
