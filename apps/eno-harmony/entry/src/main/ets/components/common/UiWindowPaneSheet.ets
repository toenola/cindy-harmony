import { UI_CURVE_EXIT, UI_MOTION_FAST } from '../UiKit';
import { UiPaneSheet } from './UiPaneSheet';
import { PaneSheetScrollConnection } from './PaneSheetScroll';

export function uiWindowPaneSheetOptions(requestClose: () => void, dismissed?: () => void): ContentCoverOptions {
  return {
    modalTransition: ModalTransition.NONE,
    backgroundColor: Color.Transparent,
    enableSafeArea: true,
    onWillDismiss: (_action: DismissContentCoverAction): void => requestClose(),
    onDisappear: dismissed,
  };
}

@Component
export struct UiWindowPaneSheet {
  @Prop heading: ResourceStr = '';
  @Prop initiallyExpanded: boolean = false;
  @Prop ownHeader: boolean = false;
  @Prop scrollBody: boolean = true;
  @Prop bodyUnderSystemBar: boolean = false;
  @Prop fitContent: boolean = false;
  @Prop hasFooter: boolean = false;
  @Prop focusedInputId: string = '';
  @Prop independentContent: boolean = false;
  @BuilderParam headerLeading: () => void = this.empty;
  @BuilderParam content: () => void = this.empty;
  @BuilderParam nestedContent: (scroll: PaneSheetScrollConnection) => void = this.emptyNested;
  @BuilderParam footer: () => void = this.empty;
  onRequestClose: () => void = (): void => {};
  onExitFinished: () => void = (): void => {};
  @Builder
  private empty() {}

  @Builder
  private emptyNested(_scroll: PaneSheetScrollConnection) {}

  build() {
    Column() {
      UiPaneSheet({ heading: this.heading, headerLeading: (): void => this.headerLeading(), initiallyExpanded: this.initiallyExpanded, ownHeader: this.ownHeader, hasFooter: this.hasFooter,
        scrollBody: this.scrollBody, bodyUnderSystemBar: this.bodyUnderSystemBar, fitContent: this.fitContent, independentContent: this.independentContent, useWindowKeyboardInset: true,
        alignToKeyboardTop: true, windowScrim: true, focusedInputId: this.focusedInputId,
        content: (): void => { this.content(); }, footer: (): void => { this.footer(); },
        nestedContent: (scroll: PaneSheetScrollConnection): void => { this.nestedContent(scroll); },
        onRequestClose: this.onRequestClose })
    }.width('100%').height('100%')
      .transition(TransitionEffect.asymmetric(TransitionEffect.IDENTITY,
        TransitionEffect.OPACITY.animation({ duration: UI_MOTION_FAST, curve: UI_CURVE_EXIT })),
        (transitionIn: boolean): void => {
          if (!transitionIn) this.onExitFinished();
        })
  }
}
