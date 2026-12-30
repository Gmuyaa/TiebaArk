# 第三方开源说明

本文区分实际依赖、协议字段取证、技术参考、应用内资源和开发工具。第三方内容保留各自许可证；TiebaArk 自有代码的许可见根目录 [LICENSE](LICENSE)（GPL-3.0），本文件及其许可副本只说明第三方内容，也不把无许可证的项目视为已授权。

## 一、实际依赖与开源参考

| 项目 | 本项目用途 | 许可及声明 |
| --- | --- | --- |
| [aiotieba](https://github.com/lumina37/aiotieba) | 贴吧协议、字段和网页搜索签名参考 | [Unlicense](LICENSES/aiotieba-Unlicense.txt) |

公开源码仅包含生产应用，未引入第三方运行时包。原生测试、开发脚本及测试依赖留在本机，不随最小源码包分发；其中原生测试依赖 `@ohos/hypium` 仅用于本机 `entry/src/ohosTest/`，不随公开最小源码与生产 HAP 分发。

生产代码中的 aiotieba 参考主要位于 `net/WebPcSign.ets`、`net/TiebaParams.ets`、`api/TiebaApi.ets` 与相关响应模型；原有来源注释继续保留。

此前已移除 `@ohos/hamock` 开发依赖及已作废的 CUID 实验移植，后者随附的 xxHash、Google Base32、CRC32 声明也已移除。生产 CUID 使用系统 MD5（`entry/src/main/ets/utils/DeviceIdentity.ets`）；上述实验不列为当前使用内容。

## 二、协议字段依据

协议字段编号、`cmd` 与接口路径的依据分为三类：本项目对固定基准官方客户端 APK 的反编译取证、已登记的开源协议参考，以及真实响应和请求的实测记录。具体依据以对应模型、参数类和取证记录为准；不将部分接口的复核概括为全部字段均已完成官方取证。

官方基准包为 `baidutieba_AndroidPhone_1015363f.apk`（22.11.1.0，SHA-256 `c48f80b86a6b6083095be403bcf24438f054e3c126ef83569560dcd3da06ba08`）。2026-10-13 从该 APK 的原始 DEX 提取 23 个消息结构的 `ProtoField` 注解，核对个人资料、我的帖子、推荐请求/响应及其 `User`、`PostInfoList`、`CommonReq` 等嵌套结构中的 107 项代码及注释涉及的字段映射，全部相符；同时核对了 59 个源码常量和三组请求写入位置。字段号与结构已经有直接官方证据，具体取值、行为语义及历史参考来源另行判断。`MyContent.ets` 保留 aiotieba 参考事实；2026-10-13 从原始项目备份找回个人资料探针：其明确标注请求字段参考 aiotieba，同文件按 `User.proto` 解析响应，且与本项目初次提交逐字节一致。早期个人资料链路的参考记录已找回，最初使用的 aiotieba 版本与提交仍未记录；不将后来官方复核的来源当作历史来源。原始取证和核对记录保存在本机资料中。

本项目未引入 protobuf 运行库，`entry/src/main/ets/proto/ProtoWire.ets` 是项目自己的 ArkTS wire 读写实现；参考协议字段不等于引入其运行库，也不据此证明相关代码与数据表的全部来源均已核清。

## 三、技术参考与历史来源

aiotieba 是当前仍明确使用的开源参考，范围包括 PC 搜索签名、客户端公共参数与端点、protobuf 请求打包形态、部分响应字段及诊断探针。对应生产文件包括 `net/WebPcSign.ets`、`net/TiebaParams.ets`、`api/TiebaApi.ets`、`model/MyContent.ets` 等，许可见上方 Unlicense 副本。协议事实、参考思路与代码复制应分别判断。

本项目早期曾对照其他客户端实现及公开 proto 文本。此前已移除其当前参考登记和专用对照工具；历史用途、来源名称及处理过程保留在本机审查记录中。已能独立复核的端点与字段注明官方取证；尚未复核的 host、客户端版本、Cookie、`_client_id` 格式、收藏 fid 占位及其他参数取值保留待定状态。后续取得独立证据只补充当前依据，不抹去历史参考事实；删除来源注释也不改变来源或许可适用情况。

已删除的 `tools/verify/diag-excellent.ts` 与 `diag-excellent-mini.ts` 曾自述参数表照抄 GPL-3.0 的 HuanCheng65/TiebaLite，且随源码仓库分发。两者已从当前树移除（删除于发布 1.0.41 的 `3565857`，2026-10-13；重写后远端 `v1.0.41` 为 `39ebdb17`）；当前主分支与公开源码快照均已不含这两个文件，公开快照亦不含 `tools/`。但历史提交 `0b7732c3`（“TiebaArk：上传精简源码与资源”，2026-09-28）的树仍可按该提交 SHA 在 GitHub 公开取得这两个文件（2026-12-08 复核仍可取到），该提交树没有 GPL 许可副本或根许可证；对象是否已由平台回收无法从本机确认。CUID 实验、mini JSON 推荐探针和第三方请求日志归约工具的本地删除同样不代表远端历史已同步。文本相似性检查不能单独判定参数表的选择与组织是否构成受保护表达；当前没有把历史分发义务记为已履行。

应用内「关于 → 第三方库」致谢页所列 `TiebaLite`（GPL-3.0）与 `tbclient.protobuf` 属行为与协议字段参考致谢；当前公开源码未引入其代码文件或参数表。

既有相似性审查未在其检查口径下发现产品代码的实质复制证据；文本比对不能排除思路参考、参数取值参考或语义层面的改编，也不能证明所有源码均为原创。当前说明是来源与用途记录，不构成全部授权或许可义务已核清的结论。无明确许可证的代码或资源不能仅因公开可读、标注来源或替换了注释而视为已授权。

## 四、应用内资源

| 项目 | 本项目用途 | 上游许可状态 |
| --- | --- | --- |
| 官方安卓版 APK（`baidutieba_AndroidPhone_1015363f.apk`，22.11.1.0） | `entry/src/main/resources/rawfile/emoji/` 下 121 张表情 PNG（60×60 68 张 + 90×90 53 张），由本机提取脚本解析该 APK 的 `resources.arsc` 提取，运行时经 `entry/src/main/ets/common/emoji/EmojiSrc.ets` 读取；图片随源码/HAP 分发，提取工具留在本机 | 与上方协议字段取证同源同基准：图片为百度贴吧官方资源，非开源项目，权利归原权利人 |
| 官方安卓版 APK（同上，同一 SHA-256） | 吧等级标签素材 36 张：`entry/src/main/resources/base/media/forum_level_1..18.png` 对应该 APK 的 `icon_forum_level_full_N`（86×39，含九宫格数据，逐像素一致），`forum_level_simple_1..18.webp` 逐字节等于该 APK 的 `icon_forum_level_N`（45×39 纯等级图形）；由共享组件 `entry/src/main/ets/components/ForumLevelBadge.ets` 绘制，随源码/HAP 分发。等级称号文字不由客户端内置，取服务端返回的 `level_name` | 同源同基准：百度贴吧官方资源，非开源项目，权利归原权利人；使用受官方服务条款约束 |

2026-10-12 之前，上表曾以 [microlong666/Tieba_mobile_emotions](https://github.com/microlong666/Tieba_mobile_emotions)（经 jsDelivr 镜像，`tools/emoji/fetch-emoji-assets.mjs`，112 张 90×90）作为内置表情来源。该仓库经核查未发现明确开源许可证，且其内容经逐像素比对确认与本机基准 APK 的 xhdpi 表情资源一致（49 个重叠编号 alpha IoU ≥ 0.9961），已按"优先自提取"的原则整体替换为本机基准 APK 提取，脚本与该依赖一并移除。

内置包之外的图像资源均来自**官方来源**（百度贴吧官方服务，非开源项目，不适用本文件列出的开源许可证）。本项目只在运行时按 URL 在线读取，未把这些图片收进源码包或 HAP，其权利归官方，使用受官方服务条款约束：

| 官方来源 | 本项目用途 |
| --- | --- |
| 官方图片 CDN `https://tb3.bdstatic.com/emoji/image_emoticon<N>@2x.png` | 内置包外的 132–137（APK 内置只有 60×60，CDN 更大：132=64×64、133=168×172、134–137=90×90），在线加载 |
| 官方旧式表情目录 `https://tb3.bdstatic.com/tb/editor/images/face/i_f<NN>.{png,gif}`（编号两位补零） | 51–60 段表情，在线加载（51–55 为 PNG、56–60 为 GIF） |
| 官方表情 CDN `https://tb3.bdstatic.com/shoubai_emoji/shoubai_emoji_face_<NN>.webp` | 表情面板中的官方表情，在线加载 |
| 官方接口返回的图片地址（头像、帖子配图等） | 浏览时按接口返回的地址在线加载 |

另有一处官方数据表来源与上表不同：表情发帖使用的 token 与顺序（`REPLY_EMOTICON_CODES`、`REPLY_EMOTICON_TOKENS`，见 `entry/src/main/ets/model/ThreadDetail.ets`）取自官方网页版脚本 `https://tb3.bdstatic.com/tb/wise/wise-main-common/static/js/base.ab642a45.js`（2026-09-28 对照，发送格式为 `#(中文名)`）。该表以常量形式写在本项目源码中，不是运行时在线读取。

内置的 121 张表情及 36 张等级素材取自百度贴吧官方客户端安装包（22.11.1.0），未获得授权。2026-10-13 已将这 157 张图片与同哈希基准 APK 逐字节核对，全部一致。图片权利归原权利人，不适用本项目自有代码的 GPL-3.0 许可。

百度贴吧官方客户端、官方 CDN 与官方服务均不适用上述开源许可证，也不构成本项目与官方之间的授权、认可或背书关系；标注官方不等于已获授权。

应用图标资源（`AppScope/resources/base/media/app_icon.png`、`background.png`、`foreground.png`）与启动窗口图标（`entry/src/main/resources/base/media/start_window_icon.png`）均由开发者本人用 AI 工具生成的图形（工作区根目录 `贴吧.png`）经 `tools/icon/make-app-icon.py` 转换而来，随源码与 HAP 分发；不使用第三方开源素材。图标只在 `AppScope` 存一份：构建时 `AppScope/resources` 会合入模块资源且重名以它为准，`entry` 侧不保留同名副本。`entry/src/main/module.json5` 的 `startWindowIcon` 指向上述自产图标，DevEco 工程模板自带的图标资源已从仓库与安装包中删除。

另有 5 套可切换应用图标（`AppScope/app.json5` 的 `alternateIcons`）：`icon_script_green`、`icon_italic_green`、`icon_clean_green`、`icon_pine_white`、`icon_azure_white`。每套由 `AppScope/resources/base/media/layered_<slug>.json` 引用 `icon_<slug>_bg.png`（1024² 无噪背景层）与 `icon_<slug>_fg.png`（透明前景层），另配设置页与关于页展示用的 256² 单层合成图 `app_icon_<slug>.png`；全部由开发者本人的候选图经 `tools/icon/make-alternate-icons.py` 拆分生成，随源码与 HAP 分发，不使用第三方开源素材。`entry` 侧不保留同名应用图标副本。

## 五、构建环境与许可分发

- 公开源码使用 DevEco Studio 配套的 hvigor、HarmonyOS SDK 与系统 Kit 构建，不包含工具链二进制。本机测试与分析工具的来源说明留在项目资料中。
- aiotieba 许可来自其 [master 源码树](https://github.com/lumina37/aiotieba)；许可在线复核日期为 2026-10-13，不代表已定位历史引入时的精确提交。
- 再分发相关源码或二进制时保留对应许可、版权及免责声明；修改的第三方内容应标记改动。若后续发现上游 NOTICE，须一并保留适用内容。
- HarmonyOS SDK、HDS 及系统 Kit（华为官方）不因被调用而统一归入上述开源许可，其使用与分发遵循各自条款。

TiebaArk 自有代码以 [GPL-3.0](LICENSE) 发布（根目录 `LICENSE`）；历史已发布版本（1.3.2 及之前）维持其发布时的 Apache-2.0 许可，部分按 Apache-2.0 提交并合入的外部贡献代码在 GPL-3.0 下兼容分发（副本见 [LICENSES/Apache-2.0.txt](LICENSES/Apache-2.0.txt)）。该许可只覆盖开发者自己编写的源码，**不覆盖**本文件列出的第三方内容、百度贴吧官方客户端素材（含内置表情与吧等级标签图片）、官方 CDN 资源，以及「百度」「贴吧」等名称与商标 —— 这些内容的权利和使用条件仍归各自权利人，也不因此形成与官方的授权、认可或背书关系。第三方许可副本不授予自有代码额外权利；再分发时保留各自的许可、版权与免责声明。
