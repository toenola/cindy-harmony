import { ChatJoinRequest, ChatJoinRequestPage } from '../../core/chat/ChatJoinControl';
import { ChatHttpError, ChatJoinDecision } from '../../core/chat/ChatModels';
import { chatErrorText } from '../../core/chat/ChatStrings';
import { harmonyV12String, localDateLabel } from '../../core/HarmonyStrings';
import { LengthMetrics } from '@kit.ArkUI';
import { UiCard } from '../common/UiList';
import { UiActionButton, UiActionKind } from '../common/UiActions';
import { UiInlineError } from '../common/UiStatus';
import { GlassListDivider } from '../common/GlassListDivider';
import { UI_FONT_LIST_TITLE, UI_FONT_SECONDARY, UI_ICON_SIZE_STANDARD, UI_SPACE_GROUP, UI_SPACE_INLINE, UI_SPACE_PAGE, UI_SPACE_SECTION } from '../UiKit';

@Component
export struct ChatJoinRequestsPanel {
  @Prop locale: string = 'zh-CN';
  @Prop writable: boolean = true;
  load: () => Promise<ChatJoinRequestPage> = async (): Promise<ChatJoinRequestPage> => ({ requests: [], hasMore: false });
  decide: (requestId: string, decision: ChatJoinDecision) => Promise<void> = async () => {};
  @State private requests: ChatJoinRequest[] = [];
  @State private loading: boolean = true;
  @State private deciding: boolean = false;
  @State private error: string = '';
  private active: boolean = false;

  aboutToAppear(): void { this.active = true; void this.read(); }
  aboutToDisappear(): void { this.active = false; }

  private async read(): Promise<void> {
    try {
      const page = await this.load();
      if (this.active) this.requests = page.requests.filter((request: ChatJoinRequest): boolean => !!request.id && !!request.actorId);
    } catch (error) {
      if (this.active) this.error = error instanceof Error ? error.message : 'CHAT_UNAVAILABLE';
    } finally {
      if (this.active) this.loading = false;
    }
  }

  private async resolve(requestId: string, decision: ChatJoinDecision): Promise<void> {
    if (this.deciding || !this.writable) return;
    this.deciding = true;
    this.error = '';
    try {
      await this.decide(requestId, decision);
      if (this.active) this.remove(requestId);
    } catch (error) {
      if (!this.active) return;
      const message = error instanceof Error ? error.message : 'CHAT_UNAVAILABLE';
      const code = error instanceof ChatHttpError ? error.code : message;
      if (code.includes('JOIN_REQUEST_ALREADY_DECIDED')) {
        this.remove(requestId);
        this.error = 'JOIN_REQUEST_ALREADY_DECIDED';
      } else if (code.includes('ORG_MEMBERSHIP_REQUIRED')) {
        this.error = 'ORG_MEMBERSHIP_REQUIRED';
      } else this.error = message;
    } finally {
      if (this.active) this.deciding = false;
    }
  }

  private remove(id: string): void {
    this.requests = this.requests.filter((item: ChatJoinRequest): boolean => item.id !== id);
  }

  private metadata(request: ChatJoinRequest): string {
    const context = getContext(this);
    const source = request.sourceKind === 'public_address' ? harmonyV12String(context, 'v166_join_source_public') :
      request.inviterName ? harmonyV12String(context, 'v166_join_source_inviter', request.inviterName) : '';
    return [request.department || request.orgName || '', source, localDateLabel(Date.parse(request.createdAt), true)]
      .filter((value: string): boolean => value.length > 0).join(' · ');
  }

  @Builder
  private requestCard(request: ChatJoinRequest) {
    UiCard({ inset: 0 }) {
      Column({ space: UI_SPACE_INLINE }) {
        Row({ space: UI_SPACE_INLINE }) {
          Text(request.displayName).fontSize(UI_FONT_LIST_TITLE).fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_primary')).layoutWeight(1)
          if (request.external) {
            Text($r('app.string.v166_join_external')).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary'))
          }
        }.width('100%')
        if (this.metadata(request)) {
          Text(this.metadata(request)).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary')).width('100%')
        }
        if (request.note) {
          Text(request.note).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_primary')).width('100%')
        }
      }.padding(UI_SPACE_PAGE).width('100%')
      GlassListDivider({ start: UI_SPACE_PAGE })
      Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.End, alignItems: ItemAlign.Center, space: { main: LengthMetrics.vp(UI_SPACE_INLINE) } }) {
        UiActionButton({ label: $r('app.string.v166_join_reject_ban'), kind: UiActionKind.Danger, compact: true,
          actionEnabled: this.writable && !this.deciding, onAction: (): void => { void this.resolve(request.id, 'reject_and_ban'); } })
        UiActionButton({ label: $r('app.string.v166_join_reject'), compact: true,
          actionEnabled: this.writable && !this.deciding, onAction: (): void => { void this.resolve(request.id, 'reject'); } })
        UiActionButton({ label: $r('app.string.v166_join_approve'), kind: UiActionKind.Primary, compact: true,
          actionEnabled: this.writable && !this.deciding, onAction: (): void => { void this.resolve(request.id, 'approve'); } })
      }.width('100%').padding({ left: UI_SPACE_INLINE, right: UI_SPACE_INLINE })
    }
  }

  build() {
    Column({ space: UI_SPACE_GROUP }) {
      if (this.error) {
        UiInlineError({ message: this.error === 'JOIN_REQUEST_ALREADY_DECIDED' ? $r('app.string.v166_join_already_decided') :
          this.error === 'ORG_MEMBERSHIP_REQUIRED' ? $r('app.string.v166_join_org_required') : chatErrorText(this.locale, this.error) })
      }
      if (this.loading) {
        LoadingProgress().width(UI_ICON_SIZE_STANDARD).height(UI_ICON_SIZE_STANDARD)
          .accessibilityText($r('app.string.v166_join_requests'))
      } else if (this.requests.length === 0 && !this.error) {
        Text($r('app.string.v166_join_requests_empty')).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary'))
          .width('100%').textAlign(TextAlign.Center).padding(UI_SPACE_SECTION)
      } else {
        ForEach(this.requests, (request: ChatJoinRequest) => { this.requestCard(request) }, (request: ChatJoinRequest): string => request.id)
      }
    }.width('100%')
  }
}
