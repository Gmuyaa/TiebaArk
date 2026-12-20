import {
  ROLE_BADGE_FONT_SIZE_VP, ROLE_BADGE_HEIGHT_VP, ROLE_BADGE_RADIUS_VP
} from '../common/appearance/RoleBadgeDesign';

interface ThreadBawuBadgeParams {
  text: string;
  textColor: ResourceColor;
  backgroundColor: ResourceColor;
  borderColor?: ResourceColor;
}

/** 兼容层：保留旧接口签名的吧务轻胶囊，几何与 RoleBadge 14vp 对齐；新调用方请优先使用 `UserBawuBadge`。 */
@Builder
export function ThreadBawuBadge($$: ThreadBawuBadgeParams) {
  Row() {
    Text($$.text)
      .fontSize(ROLE_BADGE_FONT_SIZE_VP)
      .maxFontScale(1)
      .fontWeight(FontWeight.Medium)
      .fontColor($$.textColor)
      .letterSpacing(0.15)
      .maxLines(1)
  }
  .height(ROLE_BADGE_HEIGHT_VP)
  .padding({ left: 4.8, right: 4.8 })
  .borderRadius(ROLE_BADGE_RADIUS_VP)
  .backgroundColor($$.backgroundColor)
  .border({ width: $$.borderColor !== undefined ? 0.65 : 0, color: $$.borderColor ?? Color.Transparent })
  .alignItems(VerticalAlign.Center)
  .flexShrink(0)
}
