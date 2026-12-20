import assert from 'node:assert/strict';
import { readFileSync, readdirSync } from 'node:fs';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';
import test from 'node:test';

const ROOT = fileURLToPath(new URL('../entry/src/main/ets/', import.meta.url));
const ALLOWED = new Set([
  'pages/NewSessionPage.ets:NewSessionPageContent:composer:ConversationComposer',
  'components/ConversationScaffold.ets:ConversationScaffold:messageArea:JumpToLatestButton',
  'components/ConversationScaffold.ets:ConversationScaffold:build:ConversationNavigation',
]);

function closingDelimiters(code) {
  const stack = [];
  const ends = new Map();
  for (const match of code.matchAll(/[{}()[\]]/g)) {
    if ('{(['.includes(match[0])) stack.push(match.index);
    else ends.set(stack.pop(), match.index);
  }
  return ends;
}

function checkConversationScaffold(path, source) {
  const diagnostics = [];
  const code = source.replace(/\/\*[\s\S]*?\*\/|\/\/[^\r\n]*|'(?:\\.|[^'\\\r\n])*'|"(?:\\.|[^"\\\r\n])*"|`(?:\\[\s\S]|[^`\\])*`/g,
    literal => literal.replace(/[^\r\n]/g, ' '));
  for (const struct of code.matchAll(/^(?:export\s+)?struct\s+(\w+)\s*\{[\s\S]*?^\}/gm)) {
    const start = struct.index + struct[0].indexOf('{') + 1;
    const body = struct[0].slice(start - struct.index, -1);
    const ends = closingDelimiters(body);
    const methods = new Map();
    for (const method of body.matchAll(/^ {2}(?:(?:private|public)\s+)?(\w+)\s*\([^\n]*\)\s*(?::\s*void)?\s*\{/gm)) {
      const open = method.index + method[0].length - 1;
      methods.set(method[1], [open, ends.get(open)]);
    }
    const slots = [];
    for (const scaffold of body.matchAll(/\bConversationScaffold\s*\(/g)) {
      const open = scaffold.index + scaffold[0].length - 1;
      const paramsEnd = ends.get(open);
      const params = body.slice(open + 1, paramsEnd);
      for (const slot of params.matchAll(/\b(composer|accessories|messages|header)\s*:\s*\(\s*\)\s*(?::\s*void)?\s*=>\s*(\{|this\.(\w+)\s*\()/g)) {
        const valueOpen = open + 1 + slot.index + slot[0].length - 1;
        slots.push([valueOpen, ends.get(valueOpen)]);
        if (methods.has(slot[3])) slots.push(methods.get(slot[3]));
      }
    }
    for (let i = 0; i < slots.length; i++) {
      const [start, end] = slots[i];
      for (const call of body.slice(start, end).matchAll(/\bthis\.(\w+)\s*\(/g)) {
        const target = methods.get(call[1]);
        if (target && !slots.includes(target)) slots.push(target);
      }
    }
    for (const node of body.matchAll(/\b(ConversationNavigation|ConversationComposer|JumpToLatestButton|HdsNavigation)\s*\(/g)) {
      const [, name] = node;
      const method = [...methods].find(([, [start, end]]) => start < node.index && node.index < end)?.[0];
      if (ALLOWED.has(`${path}:${struct[1]}:${method}:${name}`)) continue;
      const inSlot = slots.some(([start, end]) => start < node.index && node.index < end);
      if (name === 'HdsNavigation' && !/\bConversationHeaderSurface\s*\(/.test(body)) continue;
      if ((name === 'ConversationComposer' || name === 'JumpToLatestButton') && inSlot) continue;
      diagnostics.push(`${path}:${code.slice(0, start + node.index).split('\n').length} Use ConversationScaffold or one of its slots for ${name}.`);
    }
  }
  return diagnostics;
}

test('conversation surfaces mount navigation and their editor through ConversationScaffold', () => {
  const files = readdirSync(ROOT, { recursive: true }).filter(path => path.endsWith('.ets')).sort();
  const diagnostics = files.flatMap(path => checkConversationScaffold(path, readFileSync(join(ROOT, path), 'utf8')));
  assert.equal(diagnostics.join('\n'), '');
});

test('a scaffold in another struct or builder cannot exempt standalone conversation chrome', () => {
  const path = 'pages/FutureConversation.ets';
  const source = `
struct Valid {
  build() {
    ConversationScaffold({ composer: () => this.editor() })
  }
  editor() {
    ConversationComposer({})
  }
  misplaced() {
    JumpToLatestButton({})
  }
}
struct Invalid {
  build() {
    ConversationNavigation({})
    HdsNavigation() {}
    ConversationHeaderSurface({})
    ConversationComposer({})
  }
}
`;
  assert.deepEqual(checkConversationScaffold(path, source).map(message => message.split(' ')[0]),
    [path + ':10', path + ':15', path + ':16', path + ':18']);
});
