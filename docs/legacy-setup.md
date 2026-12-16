# KotobaNote / ことばノート · 0.3.0
安卓和 iOS 共用 Flutter 源码，蓝色 Material 3。个人使用原型，非正式生产服务。

## 功能
- 发现、学习源、单词本、复习：本地保存，添加/删除博主、收藏、搜索、手动导入、间隔复习。
- 中日文图片识别：一次选择最多十张图片，支持横排/竖排模式；通过自有 HTTPS 后端调用开源 Tesseract。OCR 结果可以修改后再生成学习卡片。
- AI：默认使用本地 Ollama + Qwen2.5 7B，提取日语词汇、假名、中文释义、原创例句；可在卡片上选择日常、职场、医院、朋友聊天，生成三条例句及翻译。可切换为 OpenAI API（单独计费）。不内置密钥，不通过 ChatGPT 网页绕过收费。
- 同步：两端输入相同 HTTPS 地址和个人密钥；前台每五分钟或手动同步，SQLite 最后修改时间合并、删除墓碑。没有正式多用户登录；设备时钟差异或同时修改同一记录可能覆盖。密钥保存在本机偏好设置，仅用于个人测试。
- 小红书学习源：目前仅订阅保存和合法手动导入；未取得自动抓取授权，不提供虚假同步结果。只有获得合规数据访问方式后才能实现自动拉取及后台通知。

## Windows 运行与云编译
安装 Flutter、Python 3.10+、Android SDK，项目根目录执行：
```
python bootstrap.py
flutter pub get
flutter run
```
苹果编译需要 macOS/Xcode；GitHub Actions 配置同时构建 APK 和未签名 iOS IPA 安装包。未签名包无法直接安装，需要签名。

## OCR + 免费本地 AI 后端
1. 安装 [Ollama](https://ollama.com/download) 并运行 `ollama pull qwen2.5:7b`。模型运行需要内存和算力；没有按 token 计费，但主机、电力、托管不一定免费。Ollama 应只监听本地。
2. 安装 Tesseract 及语言包 `jpn`, `jpn_vert`, `chi_sim`, `chi_sim_vert`, `eng`，确保 `tesseract` 在 PATH。Debian/Ubuntu 可用：
```
sudo apt install tesseract-ocr tesseract-ocr-jpn tesseract-ocr-jpn-vert tesseract-ocr-chi-sim tesseract-ocr-chi-sim-vert tesseract-ocr-eng
```
3. Windows PowerShell 中设置一个随机的个人同步密钥，并启动服务：
```powershell
$env:KOTOBA_TOKEN = (python -c "import secrets; print(secrets.token_urlsafe(48))")
$env:KOTOBA_TOKEN
python backend/server.py
```
保存好密钥，下次启动使用相同密钥。Linux/macOS 使用 `export KOTOBA_TOKEN=...`。默认监听 127.0.0.1:8080。为手机配置可信 HTTPS 反向代理，限制请求频率及访问；不要直接暴露 Python 或 Ollama 端口。模型慢时代理超时应适当延长。服务可配置 `KOTOBA_DB`、`PORT`、`OLLAMA_URL`、`OLLAMA_MODEL`。保持数据库备份。
4. 手机云朵按钮输入 HTTPS 地址与同步密钥；从发现页导入图片并检查 OCR，勾选 AI 提取，生成卡片。卡片上的 AI 场景造句可继续生成例句。仅导入自己有权处理的内容。

切换 OpenAI：服务端设置 `AI_PROVIDER=openai`、`OPENAI_API_KEY`、`OPENAI_MODEL`（支持 JSON mode 的模型）。API 密钥不应进入手机或 Git 仓库。此时文本会发给 OpenAI，API 费用与 ChatGPT 订阅独立。默认 Ollama 模式无需 OpenAI 密钥。

Dockerfile 可构建 OCR 服务容器；容器运行时需设置 `KOTOBA_BIND=0.0.0.0`、映射到主机回环地址、配置可达的私有 Ollama 地址与持久化数据库，另配 HTTPS 代理。

## 构建
Actions → Build mobile prototype → Run workflow；下载 Artifacts。请勿将个人密钥、数据库提交到公开仓库。

## 验证范围
`python -m unittest discover -s backend -v`：四项后端单元测试（同步合并、Ollama 响应解析、例句解析、输入校验）；AI 测试使用模拟响应。交付环境已实际用 Tesseract 成功识别一张合成中日文图片，尚未测复杂真实截图和竖排质量。未安装 Flutter/Ollama，未编译或运行手机端、未实测 AI 模型、未部署 HTTPS 服务或验证双端联网。不要把源码当成已上线的应用。

## 直接 Gemini 接口（个人测试）
右上角 AI 图标 → 输入自己的 Gemini API Key 和账号支持的模型名称 → 保存并测试。可在 https://aistudio.google.com/apikey 创建密钥。密钥仅保留在当前进程内，重启后需重新输入，不提交到 GitHub。图片和文本会发送至 Google，请勿上传敏感资料。免费额度及模型权限由 Google 决定，不能保证永久免费。正式分发应通过自己的安全后端代理。此模式无需自建后端即可使用 AI 识图、释义与造句；跨设备同步仍需部署原有后端，小红书自动获取仍未接通。安卓构建使用 JDK 21 修正第三方插件 Lint 对 Java 21 List.removeLast 的依赖，保留 Lint 检查。尚需实际构建及真实 API 密钥测试。

## 国内 AI 接口（0.2.2）
右上角 AI 设置可选豆包（火山方舟）、DeepSeek、Gemini。填写自己的 API Key 及模型/接入点 ID 后测试。豆包使用 https://ark.cn-beijing.volces.com/api/v3/chat/completions ，请在 https://console.volcengine.com/ark/region:cn-beijing/overview 开通具有图片理解能力的模型，建议开启安心体验模式。DeepSeek 使用 https://api.deepseek.com/chat/completions ，推荐 deepseek-flash（支持图像），官方按量计费，密钥在 https://platform.deepseek.com/ 。三者均可用于文字提取、释义、例句；图片需所选模型支持，国内接口目前使用 JPG/PNG/WebP。密钥不持久化、不上传仓库、不跨端同步；免费额度和可用性取决于服务商，不自动跨服务商回退，防止意外费用或数据传输。连接测试仅验证文字，实际 OCR 与 API 调用尚待用户凭据实测。小红书自动同步仍待授权，双端同步仍需自有后端。

## 0.3.0 辞书和本地 EPUB
构建前运行 `python3 tools/build_dictionary.py`（Windows: `python tools/build_dictionary.py`），生成 SQLite 中日离线词库，目前内置 60 条原创日中常用词，不再打包英文 JMdict。日中扩展可自行导入 UTF-8 JSON（`{"日語":"中文释义"}` 或 `[{"word":"日語","reading":"にほんご","meaning":"日语"}]`）、TSV（单词、假名、释义）或手动新增。词库按文件名称分组，可删自建词库；不支持 MDX/MDD。在线查询按钮打开浏览器的搜索结果，不抓取收费辞书。书架可导入无 DRM 的 EPUB，文件解析为本地章节文本，不联网，保存章节和字体大小，选择文字后查词并收藏。首版不还原原始 CSS、插图、竖排、ruby 注音或复杂版式；不支持 DRM。书籍和词库仅本机保存，不上传服务器；收藏进入已有同步机制。新功能尚未手机实测。


## Tomoshi 中日词库
数据来源：Tomoshi (Y1Z) / EDRDG，https://github.com/tomoshi-app/tomoshi-dict-data/releases/tag/v2026-11-16 。许可 CC BY-SA 4.0：https://creativecommons.org/licenses/by-sa/4.0/ 。上游声明：https://github.com/tomoshi-app/tomoshi-dict-data/blob/main/NOTICE.md 。本项目提取简体中文释义及日语词形，转换为 SQLite 查询结构，衍生词库同许可；不含英文词库、专有例句或重音数据。源转换脚本见 tools/build_dictionary.py。网页版翻译使用外部浏览器及手动复制粘贴；API 翻译需要配置密钥。
