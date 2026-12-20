/**
 * 个人成长等级与吧内等级的双体系纯逻辑设计令牌：
 * - 阶梯划分（个人 5 阶金属/玉质；吧内 4 阶经典色）
 * - 默认主题 / 敦煌纸境 × 浅色 / 深色四态色板
 * - 吧等级贝塞尔圆角宝石矢量路径生成（按物理像素坐标输出供 ArkUI Path 使用）
 */

export interface UserGrowthColorToken {
  tier: number;
  /** 仿小黑盒扁平实底白字微标牌色板（90° 横向实色/渐变底 + 纯白正体粗字，无边框） */
  capsuleBgStart: string;
  capsuleBgEnd: string;
  capsuleText: string;
}

export interface ForumLevelColorToken {
  tier: number;
  isTopTier: boolean;
  /** 经典宝石三切面色（左上高光 / 中调主色 / 右下微深） */
  badgeLight: string;
  badgeBase: string;
  badgeDeep: string;
  /** 宝石柔和内高光边与背影 */
  badgeRim: string;
  badgeShadow: string;
  /** 宝石内数字与头衔胶囊色 */
  numeralColor: string;
  textColor: string;
  pillBg: string;
  pillBorder: string;
  /** 吧头大图（onHero）专用磨砂底与文字色 */
  heroPillBg: string;
  heroPillBorder: string;
  heroTextColor: string;
  heroMiniGem: string;
}

/** 个人成长等级 5 阶映射：0=素灰、1=暖铜(1-4)、2=苍银蓝(5-9)、3=鎏金(10-14)、4=紫晶(15+)。 */
export function userGrowthTierOf(level: number): number {
  if (level <= 0) {
    return 0;
  }
  if (level <= 4) {
    return 1;
  }
  if (level <= 9) {
    return 2;
  }
  if (level <= 14) {
    return 3;
  }
  return 4;
}

/** 吧内等级 4 阶映射：0=绿(1-3)、1=蓝(4-9)、2=金黄(10-15)、3=炽橙顶阶(16-18)。 */
export function forumLevelTierOf(level: number): number {
  if (level <= 3) {
    return 0;
  }
  if (level <= 9) {
    return 1;
  }
  if (level <= 15) {
    return 2;
  }
  return 3;
}

export function getUserGrowthToken(level: number, isDark: boolean, isPaper: boolean): UserGrowthColorToken {
  const tier: number = userGrowthTierOf(level);
  if (isPaper) {
    const text: string = '#FFFDF9';
    if (tier === 0) {
      return isDark
        ? { tier, capsuleBgStart: '#6E685E', capsuleBgEnd: '#615C53', capsuleText: text }
        : { tier, capsuleBgStart: '#999286', capsuleBgEnd: '#8A8377', capsuleText: text };
    }
    if (tier === 1) {
      return isDark
        ? { tier, capsuleBgStart: '#4D82B3', capsuleBgEnd: '#3E72A3', capsuleText: text }
        : { tier, capsuleBgStart: '#558EC2', capsuleBgEnd: '#457EB3', capsuleText: text };
    }
    if (tier === 2) {
      return isDark
        ? { tier, capsuleBgStart: '#85639E', capsuleBgEnd: '#72518A', capsuleText: text }
        : { tier, capsuleBgStart: '#8F6BA8', capsuleBgEnd: '#7D5996', capsuleText: text };
    }
    if (tier === 3) {
      return isDark
        ? { tier, capsuleBgStart: '#CF7138', capsuleBgEnd: '#BD4E36', capsuleText: text }
        : { tier, capsuleBgStart: '#DE7A3C', capsuleBgEnd: '#CC563B', capsuleText: text };
    }
    return isDark
      ? { tier, capsuleBgStart: '#BA557F', capsuleBgEnd: '#CF8244', capsuleText: text }
      : { tier, capsuleBgStart: '#C95D8A', capsuleBgEnd: '#DE8D4B', capsuleText: text };
  }

  // 默认主题（CLASSIC）：仿小黑盒实测样式（无边框扁平实底白字：灰 → 天蓝 → 亮紫 → 橙红 → 粉橙渐变）
  const text: string = '#FFFFFF';
  if (tier === 0) {
    return isDark
      ? { tier, capsuleBgStart: '#6C7380', capsuleBgEnd: '#5F6673', capsuleText: text }
      : { tier, capsuleBgStart: '#A3AAB5', capsuleBgEnd: '#949CA8', capsuleText: text };
  }
  if (tier === 1) {
    return isDark
      ? { tier, capsuleBgStart: '#4295EB', capsuleBgEnd: '#3182DB', capsuleText: text }
      : { tier, capsuleBgStart: '#4DA3FF', capsuleBgEnd: '#3B92F5', capsuleText: text };
  }
  if (tier === 2) {
    return isDark
      ? { tier, capsuleBgStart: '#8F63EB', capsuleBgEnd: '#7A4CD9', capsuleText: text }
      : { tier, capsuleBgStart: '#9B6EFF', capsuleBgEnd: '#8656F0', capsuleText: text };
  }
  if (tier === 3) {
    return isDark
      ? { tier, capsuleBgStart: '#EB7C26', capsuleBgEnd: '#E05238', capsuleText: text }
      : { tier, capsuleBgStart: '#FF8A2B', capsuleBgEnd: '#F55D3E', capsuleText: text };
  }
  return isDark
    ? { tier, capsuleBgStart: '#E04F9B', capsuleBgEnd: '#F0823C', capsuleText: text }
    : { tier, capsuleBgStart: '#EC54A4', capsuleBgEnd: '#FF8C42', capsuleText: text };
}

export function getForumLevelToken(level: number, isDark: boolean, isPaper: boolean): ForumLevelColorToken {
  const tier: number = forumLevelTierOf(level);
  const isTopTier: boolean = tier === 3;
  const shadowColor: string = isDark ? '#47000000' : '#24000000';
  const heroBg: string = '#66000000';
  const heroBorder: string = '#47FFFFFF';

  if (isPaper) {
    if (tier === 0) {
      return isDark
        ? {
            tier, isTopTier,
            badgeLight: '#6EC49C', badgeBase: '#439F75', badgeDeep: '#2E7B59',
            badgeRim: '#47FFFFFF', badgeShadow: shadowColor, numeralColor: '#FFFFFF',
            textColor: '#7FD1AC', pillBg: '#2E4A9E78', pillBorder: '#456BC29B',
            heroPillBg: heroBg, heroPillBorder: heroBorder, heroTextColor: '#E8FFF4', heroMiniGem: '#6EC49C'
          }
        : {
            tier, isTopTier,
            badgeLight: '#68BF96', badgeBase: '#3D9A70', badgeDeep: '#2A7D58',
            badgeRim: '#52FFFFFF', badgeShadow: shadowColor, numeralColor: '#FFFFFF',
            textColor: '#2B7D5A', pillBg: '#E5F0E7', pillBorder: '#C1DBC6',
            heroPillBg: heroBg, heroPillBorder: heroBorder, heroTextColor: '#E8FFF4', heroMiniGem: '#6EC49C'
          };
    }
    if (tier === 1) {
      return isDark
        ? {
            tier, isTopTier,
            badgeLight: '#7AAEE0', badgeBase: '#4E82BA', badgeDeep: '#386699',
            badgeRim: '#47FFFFFF', badgeShadow: shadowColor, numeralColor: '#FFFFFF',
            textColor: '#91C0EC', pillBg: '#2E4E86C2', pillBorder: '#4776ADD9',
            heroPillBg: heroBg, heroPillBorder: heroBorder, heroTextColor: '#EBF5FF', heroMiniGem: '#7AAEE0'
          }
        : {
            tier, isTopTier,
            badgeLight: '#72A6D9', badgeBase: '#467CB5', badgeDeep: '#326094',
            badgeRim: '#52FFFFFF', badgeShadow: shadowColor, numeralColor: '#FFFFFF',
            textColor: '#36689E', pillBg: '#E5EDF3', pillBorder: '#C0D2E3',
            heroPillBg: heroBg, heroPillBorder: heroBorder, heroTextColor: '#EBF5FF', heroMiniGem: '#7AAEE0'
          };
    }
    if (tier === 2) {
      return isDark
        ? {
            tier, isTopTier,
            badgeLight: '#EDC661', badgeBase: '#C98E26', badgeDeep: '#A36E13',
            badgeRim: '#52FFF2C2', badgeShadow: shadowColor, numeralColor: '#FFFFFF',
            textColor: '#E8C56B', pillBg: '#30D49B30', pillBorder: '#4DE0B552',
            heroPillBg: heroBg, heroPillBorder: heroBorder, heroTextColor: '#FFF7E0', heroMiniGem: '#EDC661'
          }
        : {
            tier, isTopTier,
            badgeLight: '#EBC054', badgeBase: '#C7891C', badgeDeep: '#A36B0E',
            badgeRim: '#59FFF5CC', badgeShadow: shadowColor, numeralColor: '#FFFFFF',
            textColor: '#A16E12', pillBg: '#F6EED9', pillBorder: '#E3CFA0',
            heroPillBg: heroBg, heroPillBorder: heroBorder, heroTextColor: '#FFF7E0', heroMiniGem: '#EDC661'
          };
    }
    return isDark
      ? {
          tier, isTopTier,
          badgeLight: '#EA9B59', badgeBase: '#CA632D', badgeDeep: '#A1461A',
          badgeRim: '#80FFE3A6', badgeShadow: shadowColor, numeralColor: '#FFFFFF',
          textColor: '#EDA974', pillBg: '#33D47338', pillBorder: '#57E8965E',
          heroPillBg: heroBg, heroPillBorder: '#66FFE0A3', heroTextColor: '#FFF0DE', heroMiniGem: '#EEA464'
        }
      : {
          tier, isTopTier,
          badgeLight: '#E69450', badgeBase: '#C75B24', badgeDeep: '#A14114',
          badgeRim: '#8CFFE6B0', badgeShadow: shadowColor, numeralColor: '#FFFFFF',
          textColor: '#B54E1A', pillBg: '#F5E7DB', pillBorder: '#E3C3A8',
          heroPillBg: heroBg, heroPillBorder: '#66FFE0A3', heroTextColor: '#FFF0DE', heroMiniGem: '#EEA464'
        };
  }

  // 默认主题（CLASSIC）：贴合百度贴吧官方 4 阶清透明亮色系（绿 1-3 / 蓝 4-9 / 金黄 10-15 / 亮橙 16-18）
  if (tier === 0) {
    return isDark
      ? {
          tier, isTopTier,
          badgeLight: '#6AE6AE', badgeBase: '#38C988', badgeDeep: '#22A36B',
          badgeRim: '#4DFFFFFF', badgeShadow: shadowColor, numeralColor: '#FFFFFF',
          textColor: '#6BE3AC', pillBg: '#2B3BD490', pillBorder: '#3D5EE0A8',
          heroPillBg: heroBg, heroPillBorder: heroBorder, heroTextColor: '#E8FFF5', heroMiniGem: '#6AE6AE'
        }
      : {
          tier, isTopTier,
          badgeLight: '#68E8AD', badgeBase: '#3DD491', badgeDeep: '#24B878',
          badgeRim: '#59FFFFFF', badgeShadow: shadowColor, numeralColor: '#FFFFFF',
          textColor: '#20B274', pillBg: '#E8FAF1', pillBorder: '#BEEBD4',
          heroPillBg: heroBg, heroPillBorder: heroBorder, heroTextColor: '#E8FFF5', heroMiniGem: '#6AE6AE'
        };
  }
  if (tier === 1) {
    return isDark
      ? {
          tier, isTopTier,
          badgeLight: '#7CC4FF', badgeBase: '#4598F7', badgeDeep: '#2875E0',
          badgeRim: '#4DFFFFFF', badgeShadow: shadowColor, numeralColor: '#FFFFFF',
          textColor: '#82C2FF', pillBg: '#2E4598FF', pillBorder: '#4078B8FF',
          heroPillBg: heroBg, heroPillBorder: heroBorder, heroTextColor: '#EBF4FF', heroMiniGem: '#7CC4FF'
        }
      : {
          tier, isTopTier,
          badgeLight: '#78C2FF', badgeBase: '#489EFF', badgeDeep: '#2B7FF0',
          badgeRim: '#59FFFFFF', badgeShadow: shadowColor, numeralColor: '#FFFFFF',
          textColor: '#3588F5', pillBg: '#EBF4FF', pillBorder: '#C0DBFF',
          heroPillBg: heroBg, heroPillBorder: heroBorder, heroTextColor: '#EBF4FF', heroMiniGem: '#7CC4FF'
        };
  }
  if (tier === 2) {
    return isDark
      ? {
          tier, isTopTier,
          badgeLight: '#FFE566', badgeBase: '#F7B81E', badgeDeep: '#E09200',
          badgeRim: '#61FFF5C7', badgeShadow: shadowColor, numeralColor: '#FFFFFF',
          textColor: '#FFD257', pillBg: '#2EFFBD1F', pillBorder: '#47FFC642',
          heroPillBg: heroBg, heroPillBorder: heroBorder, heroTextColor: '#FFF7E0', heroMiniGem: '#FFE566'
        }
      : {
          tier, isTopTier,
          badgeLight: '#FFE45E', badgeBase: '#FFC024', badgeDeep: '#F29C00',
          badgeRim: '#66FFF7D1', badgeShadow: shadowColor, numeralColor: '#FFFFFF',
          textColor: '#DF940E', pillBg: '#FFF6DE', pillBorder: '#F5DBA0',
          heroPillBg: heroBg, heroPillBorder: heroBorder, heroTextColor: '#FFF7E0', heroMiniGem: '#FFE566'
        };
  }
  return isDark
    ? {
        tier, isTopTier,
        badgeLight: '#FFBC5C', badgeBase: '#F78122', badgeDeep: '#DE5E09',
        badgeRim: '#8CFFE8B3', badgeShadow: shadowColor, numeralColor: '#FFFFFF',
        textColor: '#FFB061', pillBg: '#30FF8424', pillBorder: '#57FFA24D',
        heroPillBg: heroBg, heroPillBorder: '#6BFFE3A3', heroTextColor: '#FFF1E0', heroMiniGem: '#FFBC5C'
      }
    : {
        tier, isTopTier,
        badgeLight: '#FFB854', badgeBase: '#FF8424', badgeDeep: '#F0620A',
        badgeRim: '#99FFEAC2', badgeShadow: shadowColor, numeralColor: '#FFFFFF',
        textColor: '#E87216', pillBg: '#FFF0E2', pillBorder: '#F7C9A6',
        heroPillBg: heroBg, heroPillBorder: '#6BFFE3A3', heroTextColor: '#FFF1E0', heroMiniGem: '#FFBC5C'
      };
}

function fmt(n: number): string {
  return (Math.round(n * 100) / 100).toString();
}

/** 吧等级官方宽肩平顶倒五边圆角钻石主轮廓（基准 100×94，腰线偏上约 37%，上下边界严格贴齐 0 与 94）。 */
export function buildForumDiamondPath(widthPx: number, heightPx: number): string {
  const sx: number = widthPx / 100;
  const sy: number = heightPx / 94;
  const x = (v: number): string => fmt(v * sx);
  const y = (v: number): string => fmt(v * sy);
  return `M ${x(25)} ${y(0)} L ${x(75)} ${y(0)} Q ${x(83)} ${y(0)} ${x(87)} ${y(7)}` +
    ` L ${x(97.5)} ${y(29)} Q ${x(100)} ${y(36.5)} ${x(95)} ${y(44)}` +
    ` L ${x(55.5)} ${y(90)} Q ${x(50)} ${y(98)} ${x(44.5)} ${y(90)}` +
    ` L ${x(5)} ${y(44)} Q ${x(0)} ${y(36.5)} ${x(2.5)} ${y(29)}` +
    ` L ${x(13)} ${y(7)} Q ${x(17)} ${y(0)} ${x(25)} ${y(0)} Z`;
}

/** 吧等级官方钻石左上通透晶面柔光切面（配合低透明度白色叠在主渐变上，还原官方水晶光泽且无硬边界割裂感）。 */
export function buildForumDiamondFacetPath(widthPx: number, heightPx: number): string {
  const sx: number = widthPx / 100;
  const sy: number = heightPx / 94;
  const x = (v: number): string => fmt(v * sx);
  const y = (v: number): string => fmt(v * sy);
  return `M ${x(25)} ${y(0)} L ${x(62)} ${y(0)} L ${x(24)} ${y(65)}` +
    ` L ${x(5)} ${y(44)} Q ${x(0)} ${y(36.5)} ${x(2.5)} ${y(29)}` +
    ` L ${x(13)} ${y(7)} Q ${x(17)} ${y(0)} ${x(25)} ${y(0)} Z`;
}

/** 吧等级宝石顶部微高光缘线（16–18 顶阶叠加暖金高光，普通阶呈轻柔反光）。 */
export function buildForumDiamondRimPath(widthPx: number, heightPx: number): string {
  const sx: number = widthPx / 100;
  const sy: number = heightPx / 94;
  const x = (v: number): string => fmt(v * sx);
  const y = (v: number): string => fmt(v * sy);
  return `M ${x(14.5)} ${y(11)} L ${x(18)} ${y(6.5)} Q ${x(21)} ${y(3.5)} ${x(27)} ${y(3.5)}` +
    ` L ${x(73)} ${y(3.5)} Q ${x(79)} ${y(3.5)} ${x(82)} ${y(6.5)} L ${x(85.5)} ${y(11)}`;
}

/** 吧等级简约态左侧微菱钻（基准 100×100），呼应经典宝石身份并与个人等级胶囊区隔。 */
export function buildForumMiniDiamondPath(sizePx: number): string {
  const s: number = sizePx / 100;
  const p = (v: number): string => fmt(v * s);
  return `M ${p(50)} ${p(10)} Q ${p(55)} ${p(10)} ${p(59)} ${p(14)} L ${p(86)} ${p(41)}` +
    ` Q ${p(90)} ${p(45)} ${p(90)} ${p(50)} Q ${p(90)} ${p(55)} ${p(86)} ${p(59)}` +
    ` L ${p(59)} ${p(86)} Q ${p(55)} ${p(90)} ${p(50)} ${p(90)}` +
    ` Q ${p(45)} ${p(90)} ${p(41)} ${p(86)} L ${p(14)} ${p(59)}` +
    ` Q ${p(10)} ${p(55)} ${p(10)} ${p(50)} Q ${p(10)} ${p(45)} ${p(14)} ${p(41)}` +
    ` L ${p(41)} ${p(14)} Q ${p(45)} ${p(10)} ${p(50)} ${p(10)} Z`;
}
