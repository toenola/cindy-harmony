import { BubbleColors, resolveUserBubbleColors } from './display';

export function bubbleColors(preference: string, mode: number): BubbleColors | null {
  return resolveUserBubbleColors(preference, mode === 0 ? 'dark' : 'light', mode === 0 ?
    ['#ededed', '#bdbdbd', '#999999'] : ['#0f0f0f', '#4d4d4a', '#686864']);
}

export function ownBubble(author: string, authorName: string, account: string, shared: boolean): boolean {
  return author || authorName ? !!account && author === account : !shared;
}

export function bubbleHexHue(hex: string): number {
  const r = parseInt(hex.slice(1, 3), 16);
  const g = parseInt(hex.slice(3, 5), 16);
  const b = parseInt(hex.slice(5, 7), 16);
  const max = Math.max(r, g, b);
  const delta = max - Math.min(r, g, b);
  if (delta === 0) return 0;
  const hue = max === r ? (g - b) / delta : max === g ? (b - r) / delta + 2 : (r - g) / delta + 4;
  return (hue * 60 + 360) % 360;
}

export function validBubbleHex(value: string): boolean {
  return /^#[a-f0-9]{6}$/i.test(value);
}
