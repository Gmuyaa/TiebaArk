<div align="center">

<img src="AppScope/resources/base/media/app_icon.png" width="88" height="88" alt="TiebaArk Logo" />

# TiebaArk（贴吧Ark）

面向 **HarmonyOS NEXT** 的原生第三方贴吧客户端，基于 ArkTS 与 ArkUI 开发。  
本项目全部代码由 AI 编写，仍在持续开发中，与百度官方无关联。

![HarmonyOS](https://img.shields.io/badge/HarmonyOS-SDK%2026-0A59F7?style=flat-square)
![ArkTS](https://img.shields.io/badge/ArkTS-ArkUI-3178C6?style=flat-square)
![License](https://img.shields.io/badge/License-Apache--2.0-2EA44F?style=flat-square)

[更新日志](CHANGELOG.md) · [发布版本](https://github.com/Gm0201/TiebaArk/releases) · [第三方声明](THIRD_PARTY_NOTICES.md)

</div>

---

## 主要功能

| 模块 | 说明 |
| --- | --- |
| **浏览与搜索** | 首页推荐 / 关注 / 热榜、我的关注与吧广场、吧内分类与排序、全站及吧内搜索 |
| **发帖与互动** | 图文发帖、主帖与楼中楼回复、点赞、收藏、关注、逐吧签到、吧友互助 |
| **图片与视频** | 大图浏览与图像超分、视频瀑布流、全屏播放与评论 |
| **消息与个人** | 私信、系统消息、点赞 / 回复 / @ 提醒；个人主页、我的点赞 / 帖子 / 收藏与本地历史 |
| **外观与多形态** | 直板 / 阔直板 / 折叠屏 / 平板自适应布局、主题图库与深浅色、玻璃材质、字号与动效 |
| **账号与安全** | 网页 / Cookie 登录、缓存清理、评论风险提示与发帖风控验证 |

## 安装包与源码构建

### 安装包
- [Releases](https://github.com/Gm0201/TiebaArk/releases) 仅提供未签名的 `TiebaArk-<version>-unsigned.hap`（应用包名：`com.Gmuyaa.TiebaArk`）。
- 接收者需**自行签名并匹配目标设备的 Profile** 后方可安装；本机签名包与签名材料不上传。

### 源码构建
公开源码仅包含应用、正式资源及必要工程配置，需使用 **DevEco Studio 26**（目标 SDK **26.0.0**）：

1. 将 `build-profile.example.json5` 复制为 `build-profile.json5`，用 DevEco Studio 打开项目。
2. 同步工程依赖，选择 `entry` 模块的 `default` 目标构建 HAP。
3. 安装到设备前在本机配置签名与匹配设备的 Profile，切勿将签名配置与材料提交到仓库。

## 隐私与免责声明

> [!NOTE]
> **登录与隐私**：支持网页登录与手动 Cookie 登录。登录凭据由系统安全存储保存，退出登录即可清除；浏览历史等数据仅保存在本机。Cookie 包含账号凭据，请勿分享给他人或提交到仓库。

> [!WARNING]
> **免责声明**：本软件及源码仅供个人学习与技术交流，严禁用于商业用途。本项目与百度官方无关，贴吧相关 API 与数据版权归百度所有。使用第三方客户端可能触发平台风控，产生的一切风险与后果由使用者自行承担。

## 开源致谢

- [aiotieba](https://github.com/Starry-OvO/aiotieba)（Unlicense）：提供贴吧接口端点、请求参数签名与数据结构等协议参考。
- [tbclient.protobuf](https://github.com/clb-128258/tbclient.protobuf)：提供贴吧移动端 Protobuf 消息字段号与结构定义参考。
- [TiebaLite](https://github.com/HuanCheng65/TiebaLite)（GPL-3.0）：提供第三方贴吧客户端功能组织与交互流程参考。
- [@ohos/hypium](https://ohpm.openharmony.cn/#/cn/detail/@ohos%2Fhypium)（Apache-2.0）：HarmonyOS 原生单元测试框架，用于开发与测试阶段断言校验。

## 开源协议

本项目基于 [Apache-2.0](LICENSE) 协议开源。
