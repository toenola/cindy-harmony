import { describe, expect, it } from '@ohos/hypium';
import { snapshotPath } from '../main/ets/core/files/WorkdirHtmlSnapshot';
import { bubbleHexHue, bubbleColors, ownBubble, validBubbleHex } from '../main/ets/core/settings/UserBubble';
import { parseUserBubblePreference, resolveSystemLocale, withSnapshotHtmlCsp } from '../main/ets/core/settings/display';

export default function v160DisplayTests(): void {
  describe('V160Display', () => {
    it('only styles own messages, including a shared task with explicit authorship', 0, () => {
      expect(ownBubble('', '', 'me', false)).assertTrue();
      expect(ownBubble('', '', 'me', true)).assertFalse();
      expect(ownBubble('', 'me', 'me', false)).assertFalse();
      expect(ownBubble('me', 'display name', 'me', true)).assertTrue();
      expect(ownBubble('other', '', 'me', false)).assertFalse();
    });
    it('keeps default uncolored and recomputes custom colors on mode changes', 0, () => {
      expect(validBubbleHex('#123')).assertFalse();
      expect(validBubbleHex('#123ABC')).assertTrue();
      expect(parseUserBubblePreference('#123ABC')).assertEqual('#123abc');
      expect(bubbleColors('default', 1) === null).assertTrue();
      expect(bubbleColors('blue', 0)?.background !== bubbleColors('blue', 1)?.background).assertTrue();
    });
    it('restores the hue of a custom bubble color including red wraparound', 0, () => {
      expect(bubbleHexHue('#3366ff')).assertEqual(225);
      expect(bubbleHexHue('#ff0080') > 320).assertTrue();
      expect(bubbleHexHue('#555555')).assertEqual(0);
    });
    it('selects regional variants using the Mobile locale rules', 0, () => {
      expect(resolveSystemLocale('pt-BR')).assertEqual('pt-BR');
      expect(resolveSystemLocale('zh-Hant-TW')).assertEqual('zh-TW');
    });
    it('keeps HTML navigation and assets within one preview origin', 0, () => {
      const origin = 'https://session.invalid/';
      expect(snapshotPath(origin, origin + 'dir/a%20b.html?x#top', true)).assertEqual('dir/a b.html');
      expect(snapshotPath(origin, origin + 'dir/', true)).assertEqual('dir/index.html');
      expect(snapshotPath(origin, origin + 'dir/app.js', false)).assertEqual('dir/app.js');
      for (const url of ['file:///tmp/a.html', 'https://session.invalid.other/a.html', origin + 'app.js',
        origin + '%2E%2e/a.html', origin + '.git/a.html', origin + 'dir%2fsecret.html', origin + '%00a.html']) {
        expect(snapshotPath(origin, url, true)).assertEqual('');
      }
    });
    it('installs snapshot policy before document scripts', 0, () => {
      const html = withSnapshotHtmlCsp('<script>start()</script>');
      expect(html.includes("connect-src 'self'")).assertTrue();
      expect(html.indexOf('Content-Security-Policy') < html.indexOf('start()')).assertTrue();
    });
  });
}
