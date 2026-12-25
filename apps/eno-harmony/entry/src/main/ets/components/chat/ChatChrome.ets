import { UiActionButton, UiIconButton } from '../common/UiActions';
import { UiSegmented } from '../common/UiSegmented';

@Component
export struct ChatIconButton {
  @Prop symbol: Resource = $r('sys.symbol.chevron_left');
  @Prop label: string = '';
  @Prop enable: boolean = true;
  onTap: () => void = (): void => {};

  build() {
    UiIconButton({ glyph: this.symbol, label: this.label, actionEnabled: this.enable, onAction: this.onTap })
  }
}

@Component
export struct ChatTextButton {
  @Prop label: string = '';
  @Prop enable: boolean = true;
  onTap: () => void = (): void => {};

  build() {
    UiActionButton({ label: this.label, actionEnabled: this.enable, onAction: this.onTap })
  }
}

@Component
export struct ChatSegmented {
  @Prop labels: string[] = [];
  @Prop selected: number = 0;
  @Prop disabledIndexes: number[] = [];
  onSelect: (index: number) => void = (_index: number): void => {};

  build() {
    UiSegmented({ labels: this.labels, selectedIndex: this.selected, disabledIndexes: this.disabledIndexes,
      onSelectionChange: this.onSelect })
  }
}
