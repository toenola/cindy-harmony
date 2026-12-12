import { BubbleColors, resolveUserBubbleColors } from './display';

export function bubbleColors(preference: string, mode: number): BubbleColors | null {
  return resolveUserBubbleColors(preference, mode === 0 ? 'dark' : 'light', mode === 0 ?
    ['#ededed', '#bdbdbd', '#999999'] : ['#0f0f0f', '#4d4d4a', '#686864']);
}

export function ownBubble(author: string, authorName: string, account: string, shared: boolean): boolean {
  return author || authorName ? !!account && author === account : !shared;
}

export function validBubbleHex(value: string): boolean {
  return /^#[a-f0-9]{6}$/i.test(value);
}
