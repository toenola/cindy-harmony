import { MdBlock } from '../../core/messages/MarkdownParser';
import { UI_FONT_BODY, UI_FONT_TITLE_S } from '../UiKit';

@Component
export struct MarkdownBlockList {
  @Require @Prop blocks: MdBlock[];
  onLayout: () => void = (): void => {};
  onSelect: () => void = (): void => {};

  private blockText(block: MdBlock): string {
    if (block.type === 'code') return block.code;
    if (block.type === 'list') return block.items.join('\n');
    if (block.type === 'table') {
      return [block.headers.join(' · ')].concat(block.rows.map((row: string[]): string => row.join(' · '))).join('\n');
    }
    return block.text;
  }

  build() {
    Column({ space: 10 }) {
      ForEach(this.blocks, (block: MdBlock) => {
        Text(this.blockText(block))
          .width('100%').fontSize(block.type === 'heading' ? UI_FONT_TITLE_S : UI_FONT_BODY)
          .fontWeight(block.type === 'heading' ? FontWeight.Medium : FontWeight.Regular)
          .fontFamily(block.type === 'code' ? 'monospace' : 'sans-serif')
          .fontColor($r('app.color.text_primary')).copyOption(CopyOptions.LocalDevice)
          .onTextSelectionChange((): void => this.onSelect())
      }, (block: MdBlock): string => String(block.seq))
    }.width('100%').onSizeChange(() => this.onLayout())
  }
}
