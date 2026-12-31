import { ChatBlock } from './ChatModels';
import { ComposerImage, ComposerFile } from '../attachments/ComposerAttachmentItems';

export interface ChatDraftText { text: string; revision: number }
export interface ChatDraftContent extends ChatDraftText {
  attachments: ChatBlock[]; images: ComposerImage[]; files: ComposerFile[]; mentions: string[]; mentionAll: boolean;
  mentionRevision: number; quoteId: string; quoteRevision: number;
}
export function consumeChatDraftText(current: ChatDraftText, sent: ChatDraftText): ChatDraftText {
  return { text: current.revision === sent.revision && current.text === sent.text ? '' : current.text, revision: current.revision };
}
export function emptyChatDraft(): ChatDraftContent {
  return { text: '', revision: 0, attachments: [], images: [], files: [], mentions: [], mentionAll: false, mentionRevision: 0, quoteId: '', quoteRevision: 0 };
}
function cloneDraft(value: ChatDraftContent): ChatDraftContent {
  return { text: value.text, revision: value.revision, attachments: JSON.parse(JSON.stringify(value.attachments)) as ChatBlock[],
    images: value.images.slice(), files: value.files.slice(), mentions: value.mentions.slice(), mentionAll: value.mentionAll,
    mentionRevision: value.mentionRevision, quoteId: value.quoteId, quoteRevision: value.quoteRevision };
}
/** Durable outbox ownership consumes only its exact snapshot. New text revisions,
 * attachment blocks and explicitly reselected mentions/quotes remain a new draft. */
export function consumeChatDraft(current: ChatDraftContent, sent: ChatDraftContent): ChatDraftContent {
  const next = cloneDraft(current), text = consumeChatDraftText(current, sent);
  next.text = text.text;
  const blocks = new Set(sent.attachments.map((block: ChatBlock): string => JSON.stringify(block)));
  next.attachments = current.attachments.filter((block: ChatBlock): boolean => !blocks.has(JSON.stringify(block)));
  const images = new Set(sent.images.map((image: ComposerImage): string => image.localId));
  next.images = current.images.filter((image: ComposerImage): boolean => !images.has(image.localId));
  const files = new Set(sent.files.map((file: ComposerFile): string => file.localId));
  next.files = current.files.filter((file: ComposerFile): boolean => !files.has(file.localId));
  if (current.mentionRevision === sent.mentionRevision) { next.mentions = []; next.mentionAll = false; }
  if (current.quoteRevision === sent.quoteRevision && current.quoteId === sent.quoteId) next.quoteId = '';
  return next;
}
export interface ChatDraftEditor {
  content: () => ChatDraftContent;
  consumed: (next: ChatDraftContent, sent: ChatDraftContent) => void;
}
/** Owner/room/thread-keyed drafts also receive handoff while their page is away. */
export class ChatDraftBook {
  readonly imageUris: Map<string, string> = new Map();
  readonly fileSizes: Map<string, number> = new Map();
  private values: Map<string, ChatDraftContent> = new Map();
  private editors: Map<string, ChatDraftEditor> = new Map();
  open(key: string, editor: ChatDraftEditor): ChatDraftContent {
    this.save(key); this.editors.set(key, editor); return this.read(key);
  }
  close(key: string, editor: ChatDraftEditor): void {
    if (this.editors.get(key) !== editor) return;
    this.save(key); this.editors.delete(key);
  }
  private save(key: string): void {
    const editor = this.editors.get(key);
    if (editor) this.write(key, editor.content());
  }
  read(key: string): ChatDraftContent { return cloneDraft(this.values.get(key) ?? emptyChatDraft()); }
  write(key: string, value: ChatDraftContent): void { if (key) this.values.set(key, cloneDraft(value)); }
  consume(key: string, sent: ChatDraftContent): ChatDraftContent {
    this.save(key);
    const next = consumeChatDraft(this.read(key), sent); this.write(key, next);
    sent.attachments.forEach((block: ChatBlock): void => {
      this.imageUris.delete(block.mediaId ?? ''); this.fileSizes.delete(block.mediaId ?? '');
    });
    this.editors.get(key)?.consumed(cloneDraft(next), sent);
    return next;
  }
}
