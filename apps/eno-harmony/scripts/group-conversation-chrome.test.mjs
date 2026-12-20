import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import test from 'node:test';

const root = new URL('../entry/src/main/ets/', import.meta.url);
const read = path => readFileSync(new URL(path, root), 'utf8');

test('task and group conversations share the immersive title, composer, context sheet and jump control', () => {
  const navigation = read('components/ConversationNavigation.ets');
  assert.match(navigation, /enableComponentSafeArea: true/);
  assert.match(navigation, /IMMERSIVE_GRADIENT_BLUR/);
  assert.match(navigation, /\.bindToScrollable\(\[this\.scroller\]\)/);
  assert.match(navigation, /glassUnderlay: FLOATING_GLASS_LEVEL/);
  for (const page of ['TaskPage', 'chat/ChatWorkspace', 'chat/ChatResourceWorkspace']) {
    const source = read('pages/' + page + '.ets');
    for (const component of ['ConversationNavigation', 'ConversationHeaderSurface', 'TaskCenteredHeader',
      'ConversationHeaderButton', 'ConversationComposer', 'ConversationContextSheet', 'JumpToLatestButton']) {
      assert.ok(source.includes(component + '({'), page + ' uses ' + component);
    }
    assert.ok(source.includes('conversationContextSheetOptions('), page + ' shares sheet detents and dimming');
  }
});

test('group settings and topics use the rounded pane sheet with top-leading content', () => {
  const settings = read('components/chat/ChatSettingsPanel.ets');
  const cloud = read('pages/chat/ChatWorkspace.ets');
  const hosted = read('pages/chat/ChatResourceWorkspace.ets');
  for (const source of [settings, cloud, hosted]) {
    assert.match(source, /UiPaneSheet\(\{ bodyTopAligned: true/);
  }
  assert.match(cloud, /maxWidth: UI_CONVERSATION_SEGMENT_MAX_WIDTH/);
  assert.match(cloud, /topicScope = index/);
  assert.match(settings, /headerAction: \(\): void => this\.profileActions\(\)/);
  assert.match(settings, /checkedRow: this\.notificationSelected\('mentions'\)/);
  assert.match(settings, /ToggleType\.Switch/);
});
