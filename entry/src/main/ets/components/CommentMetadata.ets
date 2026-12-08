import { DetailTheme } from '../theme/Theme';

/** 昵称下方的楼层（可选）、评论时间与 IP；缺失字段不补占位内容。 */
@ComponentV2
export struct CommentMetadata {
  @Param floor: number = 0;
  @Param timeText: string = '';
  @Param ipLocation: string = '';

  private text(): string {
    const parts: string[] = [];
    if (this.floor > 0) {
      parts.push(`${this.floor}楼`);
    }
    if (this.timeText.length > 0) {
      parts.push(this.timeText);
    }
    if (this.ipLocation.length > 0) {
      parts.push(this.ipLocation);
    }
    return parts.join('  ');
  }

  build() {
    if (this.text().length > 0) {
      Text(this.text())
        .fontSize(12)
        .lineHeight('15fp')
        .fontFeature('"tnum" 1')
        .fontColor(DetailTheme.COMMENT_META)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')
    }
  }
}
