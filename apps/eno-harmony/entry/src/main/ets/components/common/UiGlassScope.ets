import { FrameNode, UIContext } from '@kit.ArkUI';

export const UI_GLASS_SCOPE = 'cindyGlassSheet';

let nextCardSurfaceId: number = 0;

export function newCardSurfaceId(): string {
  nextCardSurfaceId++;
  return 'cindy-ui-card-' + nextCardSurfaceId;
}

export function cardIsOnGlass(context: UIContext, cardId: string): boolean {
  let ancestor: FrameNode | null = context.getFrameNodeById(cardId)?.getParent() ?? null;
  while (ancestor !== null) {
    if (ancestor.getCustomProperty(UI_GLASS_SCOPE) === true) return true;
    ancestor = ancestor.getParent();
  }
  return false;
}
