import assert from 'node:assert/strict';
import { readFileSync, readdirSync } from 'node:fs';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';
import test from 'node:test';

const ROOT = fileURLToPath(new URL('../entry/src/main/ets/', import.meta.url));
const NEW_SESSION = 'pages/NewSessionPage.ets';
const SCAFFOLD = 'components/ConversationScaffold.ets';

function checkConversationScaffold(path, source) {
  const diagnostics = [];
  const code = source.replace(/\/\*[\s\S]*?\*\/|\/\/[^\r\n]*|'(?:\\.|[^'\\\r\n])*'|"(?:\\.|[^"\\\r\n])*"|`(?:\\[\s\S]|[^`\\])*`/g,
    literal => literal.replace(/[^\r\n]/g, ' '));
  for (const match of code.matchAll(/\bConversationNavigation\s*\(/g)) {
    if (path !== SCAFFOLD) diagnostics.push([match.index, 'Use ConversationScaffold instead of mounting ConversationNavigation.']);
  }
  const composer = /\bConversationComposer\s*\(/.exec(code);
  if (composer && path !== NEW_SESSION && path !== SCAFFOLD &&
      !/\bConversationScaffold\s*\(\s*\{[\s\S]*?\bcomposer\s*:/.test(code)) {
    diagnostics.push([composer.index, 'Pass the editor through the ConversationScaffold composer slot.']);
  }
  return diagnostics.map(([index, message]) => `${path}:${code.slice(0, index).split('\n').length} ${message}`);
}

test('conversation surfaces mount navigation and their editor through ConversationScaffold', () => {
  const files = readdirSync(ROOT, { recursive: true }).filter(path => path.endsWith('.ets')).sort();
  const diagnostics = files.flatMap(path => checkConversationScaffold(path, readFileSync(join(ROOT, path), 'utf8')));
  assert.equal(diagnostics.join('\n'), '');
});

test('the scaffold guard catches a standalone title bar and an editor below a transcript', () => {
  const path = 'pages/FutureConversation.ets';
  const source = 'Column() {\n ConversationNavigation({})\n ChatTimeline({})\n ConversationComposer({})\n}';
  assert.deepEqual(checkConversationScaffold(path, source).map(message => message.split(' ')[0]), [path + ':2', path + ':4']);
  assert.deepEqual(checkConversationScaffold(path, 'ConversationScaffold({ composer: () => this.editor() })\n' +
    'editor() { ConversationComposer({}) }'), []);
});
