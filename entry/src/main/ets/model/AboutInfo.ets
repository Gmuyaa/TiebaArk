/** 关于页的第三方库致谢与反馈渠道纯逻辑数据。 */

export const GITHUB_REPO_URL: string = 'https://github.com/Gm0201/TiebaArk';
export const GITHUB_ISSUES_URL: string = 'https://github.com/Gm0201/TiebaArk/issues';
export const QQ_GROUP_URL: string = 'https://qm.qq.com/q/BbZHnivdza';

export function qqGroupSchemeUrl(groupNumber: string): string {
  return `mqqapi://card/show_pslcard?src_type=internal&version=1&card_type=group&uin=${groupNumber}`;
}

export interface ThirdPartyLibrary {
  id: string;
  name: string;
  version: string;
  description: string;
  author: string;
  license: string;
  url: string;
}

export interface DeveloperContact {
  id: string;
  label: string;
  url: string;
}

export interface SupportGroup {
  id: string;
  label: string;
  schemeUrl: string;
  url: string;
}

export type ChangelogCategory = 'feature' | 'improve' | 'fix';

export interface ChangelogSection {
  category: ChangelogCategory;
  title: string;
  items: string[];
}

export interface ChangelogRelease {
  version: string;
  date: string;
  highlight: string;
  sections: ChangelogSection[];
}

export function changelogReleases(): ChangelogRelease[] {
  return [
    {
      version: '1.0.275',
      date: '最新版本',
      highlight: '设置系统重构、顶栏模糊调节、吧名胶囊标题与长胶囊分类栏',
      sections: [
        {
          category: 'feature',
          title: '新增功能',
          items: [
            '设置系统全面重构：顶部居中头像与顶栏设置搜索、分组首页卡片、「反馈与联系」一级入口，以及外观、布局与浏览实时预览舞台。',
            '新增「顶栏模糊」统一设置，支持自定义进吧、吧页、帖子详情、私信与设置页的模糊样式、触发方式、灵敏度、强度与渐隐长度。',
            '吧页与帖子详情页新增自适应吧名胶囊标题，可在「设置 → 界面与布局」开关。',
            '吧页分类栏新增「长胶囊」样式，支持在「经典 / 胶囊 / 长胶囊 / 悬浮」四种样式间切换。',
            '新增「显示我的足迹」开关，可隐藏进吧页「我的足迹」区块而不清空浏览历史。',
            '关于页新增「更新日志」子页，支持随时查阅各版本更新记录。'
          ]
        },
        {
          category: 'improve',
          title: '优化改进',
          items: [
            '重构账号与资料、消息与互动、系统权限、细分动效（含快捷预设与分组折叠）及缓存清理总览页，选项菜单不再压暗原页面。',
            '优化反馈页 QQ 群入口，增加跳转确认弹窗并支持优先直跳 QQ 客户端。',
            '优化帖子预览卡片底部操作栏留白与点击热区。'
          ]
        },
        {
          category: 'fix',
          title: '修复问题',
          items: [
            '修复帖子详情页评论列表在快速滑动复用时可能出现评论正文错位的问题。',
            '修复全屏看图器底部操作菜单在部分场景下的位置偏移问题。'
          ]
        }
      ]
    },
    {
      version: '1.0.274',
      date: '',
      highlight: '多账号切换、5 套应用图标、原生投票、私信图片与大屏分栏',
      sections: [
        {
          category: 'feature',
          title: '新增功能',
          items: [
            '设置新增多账号管理与切换，支持在「我的」页右上角快速切号；浏览历史与网页登录按账号隔离。',
            '新增应用图标动态切换，内置 5 套备用图标。',
            '新增原生投票卡片展示与投票功能。',
            '私信支持图片消息、向上加载历史记录及角标未读数合并。',
            '新增帖子阅读进度记忆与发帖／回复草稿自动保存。',
            '发帖支持选择吧内分区与调整图片顺序，吧页卡片展示分区标签。',
            '搜帖子新增排序与筛选；新增平板与折叠屏宽屏分栏布局。',
            '看图器新增长图定位条，支持双击自适应宽屏与惯性滑动。',
            '补齐黑名单拉黑范围、全局隐私设置、私信接收范围与「第三方库」致谢页。'
          ]
        },
        {
          category: 'improve',
          title: '优化改进',
          items: [
            '优化登录页设计，提升进吧页「我的关注」与吧页首帧及滑动流畅度。',
            '长列表接入组件复用，看图器支持相邻图片预加载与长图预览优化。',
            '微调帖子卡片圆角、回复栏尺寸与敦煌纸境悬浮底栏前景色。'
          ]
        },
        {
          category: 'fix',
          title: '修复问题',
          items: [
            '修复楼中楼与评论预览中双向控制字符导致排版错乱。',
            '修复看图器单指拖动与滑页抢占双指缩放。',
            '修复楼主标识、卡片复用与搜索帖子计数异常。'
          ]
        }
      ]
    },
    {
      version: '1.0.273',
      date: '',
      highlight: '我的足迹、语音条 3 种样式、单帖评论权限与免责声明',
      sections: [
        {
          category: 'feature',
          title: '新增功能',
          items: [
            '进吧页新增「我的足迹」与关注胶囊布局；「我的」页新增发帖入口。',
            '本人帖子支持在详情页右上角菜单切换单帖评论权限。',
            '语音播放器支持拖动进度、多条互斥及 3 种播放样式（滑块／波形／气泡）。',
            '全屏看图支持上下拖动返回；黑名单接入官方同步与多选管理。',
            '新增首次启动免责声明弹窗，关于页支持随时查看。'
          ]
        },
        {
          category: 'improve',
          title: '优化改进',
          items: [
            '优化进吧页滑动流畅度与帖子页楼层跳楼异常提示。',
            '优化设置页分组间距，精简冗余描述；屏蔽吧列表改用独立卡片与左滑删除。'
          ]
        },
        {
          category: 'fix',
          title: '修复问题',
          items: [
            '修复「动图自动播放」关闭后动图仍自动播放，关闭时展示首帧静态图与 GIF 角标。',
            '修复首页发帖按钮偏移出屏、消息聊天页无法滑动及楼中楼通知定位异常。'
          ]
        }
      ]
    },
    {
      version: '1.0.272',
      date: '',
      highlight: '私信聊天、分网络图片画质与查看原图',
      sections: [
        {
          category: 'feature',
          title: '新增功能',
          items: [
            '新增私信聊天功能。',
            '设置新增 Wi-Fi / 移动数据图片画质与动图自动播放分档策略。',
            '看图器非原图模式新增底部「查看原图（含文件大小）」按钮。'
          ]
        },
        {
          category: 'improve',
          title: '优化改进',
          items: [
            '优化主页签与吧页分类切换动画，进吧页顶栏改为滚动渐变模糊。',
            '优化个人主页信息卡片（性别、贴吧 ID、吧龄、IP 属地及私信关注入口）与包体积。'
          ]
        },
        {
          category: 'fix',
          title: '修复问题',
          items: [
            '修复楼中楼翻页页码不一致、楼中楼图片退化为文字及贴吧 ID 字段偏差。'
          ]
        }
      ]
    },
    {
      version: '1.0.271',
      date: '',
      highlight: '吧页分类栏样式、首页发帖开关与虚拟化列表提速',
      sections: [
        {
          category: 'feature',
          title: '新增功能',
          items: [
            '新增吧页分类栏样式切换与「显示首页发帖按钮」开关。',
            '吧头像以共享元素转场飞入顶栏，吧名同帧淡入。'
          ]
        },
        {
          category: 'improve',
          title: '优化改进',
          items: [
            '首页、热榜话题、吧页与收藏改为虚拟化列表，提升吧头像加载与浏览流畅度。',
            '统一关注、签到、等级状态同步与时间文案格式，深化深色模式卡片分层。'
          ]
        },
        {
          category: 'fix',
          title: '修复问题',
          items: [
            '修复首页与吧页下拉刷新后界面仍显示旧帖的问题。'
          ]
        }
      ]
    },
    {
      version: '1.0.222',
      date: '',
      highlight: '深色分层强化、评论区流畅度与收藏全量拉取',
      sections: [
        {
          category: 'improve',
          title: '优化改进',
          items: [
            '压深深色模式页面底色并统一卡片间距，移除首页残留渐隐蒙层。',
            '优化发帖与刷新按钮按压反馈，吧页刷新改为先回顶再刷新。'
          ]
        },
        {
          category: 'fix',
          title: '修复问题',
          items: [
            '修复我的收藏只显示最近 20 条、评论区滑动卡顿及按钮交互形变范围异常。'
          ]
        }
      ]
    },
    {
      version: '1.0.206',
      date: '2026-11-07',
      highlight: '新版紧凑图片排布与连续过渡顶栏',
      sections: [
        {
          category: 'feature',
          title: '新增功能',
          items: [
            '新增「帖子图片排布」切换，默认新版紧凑预览与正文纵排，支持长图展开收起。',
            '看图共享转场适配首页、热榜与个人主页。'
          ]
        },
        {
          category: 'improve',
          title: '优化改进',
          items: [
            '首页顶栏收起与展开改为连续进度过渡；帖子普通回复改为按需渲染减少卡顿。'
          ]
        }
      ]
    },
    {
      version: '1.0.203',
      date: '2026-11-06',
      highlight: '原生热榜话题、本人内容删除与消息未读体系',
      sections: [
        {
          category: 'feature',
          title: '新增功能',
          items: [
            '帖子详情支持删除本人主帖、评论与楼中楼。',
            '完善赞、回复、@我与粉丝未读数字及全部已读；热榜话题改为原生页面。'
          ]
        },
        {
          category: 'improve',
          title: '优化改进',
          items: [
            '优化首页关注轮换与分页、我的关注下拉刷新、吧广场导航及设置分类结构。'
          ]
        },
        {
          category: 'fix',
          title: '修复问题',
          items: [
            '修复我的收藏全选闪退、表情面板键盘切换异常及动效与页面返回时序问题。'
          ]
        }
      ]
    },
    {
      version: '1.0.177',
      date: '2026-11-05',
      highlight: '发评保留当前排序与阅读位置',
      sections: [
        {
          category: 'fix',
          title: '修复问题',
          items: [
            '修复发布评论后帖子自动切换为倒序并跳回顶部的问题。'
          ]
        }
      ]
    },
    {
      version: '1.0.176',
      date: '2026-11-05',
      highlight: '精细动效控制与官方沉浸材质',
      sections: [
        {
          category: 'feature',
          title: '新增功能',
          items: [
            '新增界面动效总开关、分组与 15 项细分控制；「我的帖子」新增可见性切换与删除菜单。'
          ]
        },
        {
          category: 'improve',
          title: '优化改进',
          items: [
            '优先采用官方沉浸材质，优化我的帖子卡片、发帖页、楼中楼与设置界面。'
          ]
        },
        {
          category: 'fix',
          title: '修复问题',
          items: [
            '修复楼中楼回复目标错误及回复后预览区未及时更新的问题。'
          ]
        }
      ]
    },
    {
      version: '1.0.152',
      date: '2026-11-03',
      highlight: '首页发帖、收藏表情管理与混合签到',
      sections: [
        {
          category: 'feature',
          title: '新增功能',
          items: [
            '新增首页发帖入口、收藏表情管理、看图共享元素转场与吧页悬浮分类模式。',
            '新增混合签到（低等级逐个签到、7 级及以上官方批量签到）与屏蔽吧多选管理。'
          ]
        },
        {
          category: 'improve',
          title: '优化改进',
          items: [
            '精修敦煌纸境配色、帖子卡片间距与圆角，压缩启动资源并修复信息流状态问题。'
          ]
        }
      ]
    },
    {
      version: '1.0.88',
      date: '2026-10-21',
      highlight: '吧广场与通知摘要排版升级',
      sections: [
        {
          category: 'feature',
          title: '新增功能',
          items: [
            '新增吧广场；吧内支持回复／发布排序与置顶帖展开收起。'
          ]
        },
        {
          category: 'improve',
          title: '优化改进',
          items: [
            '优化互助标签定位、通知卡片排版与个人主页帖子卡片；修复吧头遮挡与通知分页。'
          ]
        }
      ]
    },
    {
      version: '1.0.66',
      date: '2026-10-17',
      highlight: '官方批量签到与弹出式帖子操作栏',
      sections: [
        {
          category: 'feature',
          title: '新增功能',
          items: [
            '新增官方批量签到入口与弹出式帖子底部操作按钮；返回前台自动刷新头像与关注。'
          ]
        },
        {
          category: 'fix',
          title: '修复问题',
          items: [
            '修复推荐流屏蔽吧未隐藏、回复贴跳转报错与搜帖头像缺失，优化看图与拖动刷新体验。'
          ]
        }
      ]
    },
    {
      version: '1.0.60',
      date: '2026-10-15',
      highlight: '搜人、吧内视频瀑布流与智感握姿',
      sections: [
        {
          category: 'feature',
          title: '新增功能',
          items: [
            '新增搜人、吧内视频瀑布流沉浸播放、智感握姿与可拖动刷新按钮。'
          ]
        },
        {
          category: 'improve',
          title: '优化改进',
          items: [
            '改善缓存统计清理容量控制，统一等级与作者排版样式。'
          ]
        }
      ]
    },
    {
      version: '1.0.41',
      date: '2026-10-13',
      highlight: '首个公开版本：原生浏览、图片超分与头像裁剪',
      sections: [
        {
          category: 'feature',
          title: '新增功能',
          items: [
            '完善贴吧资料、个人主页、通知、收藏、浏览历史与吧内搜索。',
            '支持图片保存、分享、图像超分、头像裁剪上传与外观设置。'
          ]
        }
      ]
    }
  ];
}

export function thirdPartyLibraries(): ThirdPartyLibrary[] {
  return [
    {
      id: 'aiotieba',
      name: 'aiotieba',
      version: '协议参考',
      description: '提供贴吧接口端点、请求参数签名与数据结构等协议参考。',
      author: '维护者：Starry-OvO 及社区贡献者',
      license: 'Unlicense',
      url: 'https://github.com/Starry-OvO/aiotieba'
    },
    {
      id: 'tbclient-protobuf',
      name: 'tbclient.protobuf',
      version: '字段参考',
      description: '提供贴吧移动端 Protobuf 消息字段号与结构定义参考。',
      author: '维护者：clb-128258 / n0099',
      license: '仓库随附协议为准',
      url: 'https://github.com/clb-128258/tbclient.protobuf'
    },
    {
      id: 'tiebalite',
      name: 'TiebaLite',
      version: '行为参考',
      description: '提供第三方贴吧客户端功能组织与交互流程参考。',
      author: '作者：HuanCheng65 及社区贡献者',
      license: 'GNU General Public License v3.0',
      url: 'https://github.com/HuanCheng65/TiebaLite'
    },
    {
      id: 'ohos-hypium',
      name: '@ohos/hypium',
      version: '1.0.25',
      description: 'HarmonyOS 原生单元测试框架，用于开发与测试阶段断言校验。',
      author: '维护者：OpenHarmony',
      license: 'Apache License 2.0',
      url: 'https://ohpm.openharmony.cn/#/cn/detail/@ohos%2Fhypium'
    }
  ];
}

export function developerContacts(): DeveloperContact[] {
  return [
    {
      id: 'github_issues',
      label: 'GitHub Issues',
      url: GITHUB_ISSUES_URL
    }
  ];
}

export function supportGroups(): SupportGroup[] {
  return [
    {
      id: 'qq_group_1',
      label: 'QQ 群',
      schemeUrl: qqGroupSchemeUrl('1137959522'),
      url: QQ_GROUP_URL
    }
  ];
}
