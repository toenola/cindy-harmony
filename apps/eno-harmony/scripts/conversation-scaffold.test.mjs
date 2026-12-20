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
  const nodes = /\b(ConversationNavigation|ConversationComposer|JumpToLatestButton|HdsNavigation)\s*\(/g;
  const report = (index, name) => diagnostics.push(
    `${path}:${code.slice(0, index).split('\n').length} Use ConversationScaffold or its composer slot for ${name}.`);
  const structs = [...code.matchAll(/^(?:export\s+)?struct\s+(\w+)\s*\{[\s\S]*?^\}/gm)];
  for (const struct of structs) {
    const start = struct.index + struct[0].indexOf('{') + 1;
    const body = struct[0].slice(start - struct.index, -1);
    const ends = closingDelimiters(body);
    const methods = new Map();
    let previousEnd = 0;
    for (const method of body.matchAll(/^[ \t]*(?:@\w+\s+)*(?:(?:private|protected|public|async|static|override)\s+)*(\w+)\s*\(/gm)) {
      if (method.index < previousEnd) continue;
      const argsOpen = method.index + method[0].length - 1;
      const argsEnd = ends.get(argsOpen);
      if (argsEnd === undefined) continue;
      const signatureEnd = /^\s*(?::[^={}\n]+)?\s*\{/.exec(body.slice(argsEnd + 1));
      if (!signatureEnd) continue;
      const open = argsEnd + signatureEnd[0].length;
      const end = ends.get(open);
      if (end === undefined) continue;
      methods.set(method[1], [open, end]);
      previousEnd = end;
    }
    const composerSlots = [];
    const otherSlots = [];
    for (const scaffold of body.matchAll(/\bConversationScaffold\s*\(/g)) {
      const open = scaffold.index + scaffold[0].length - 1;
      const params = body.slice(open + 1, ends.get(open));
      for (const slot of params.matchAll(/\b(composer|accessories|messages|beforeMessages|afterMessages|header|bottomContent|backdrop|cover)\s*:\s*\(\s*\)\s*(?::\s*void)?\s*=>\s*(\{|this\.(\w+)\s*\()/g)) {
        const ranges = slot[1] === 'composer' ? composerSlots : otherSlots;
        const valueOpen = open + 1 + slot.index + slot[0].length - 1;
        ranges.push([valueOpen, ends.get(valueOpen)]);
        if (methods.has(slot[3])) ranges.push(methods.get(slot[3]));
      }
    }
    for (const ranges of [composerSlots, otherSlots]) {
      for (let i = 0; i < ranges.length; i++) {
        const [start, end] = ranges[i];
        for (const call of body.slice(start, end).matchAll(/\bthis\.(\w+)\s*\(/g)) {
          const target = methods.get(call[1]);
          if (target && !ranges.includes(target)) ranges.push(target);
        }
      }
    }
    for (const node of body.matchAll(nodes)) {
      const [, name] = node;
      const method = [...methods].find(([, [start, end]]) => start < node.index && node.index < end)?.[0];
      if (ALLOWED.has(`${path}:${struct[1]}:${method}:${name}`)) continue;
      const encloses = ([start, end]) => start < node.index && node.index < end;
      if (name === 'HdsNavigation' && !/\bConversationHeaderSurface\s*\(/.test(body)) continue;
      if (name === 'ConversationComposer' && composerSlots.some(encloses) && !otherSlots.some(encloses)) continue;
      report(start + node.index, name);
    }
  }
  for (const node of code.matchAll(nodes)) {
    if (structs.some(struct => node.index >= struct.index && node.index < struct.index + struct[0].length)) continue;
    if (node[1] === 'HdsNavigation' && !/\bConversationHeaderSurface\s*\(/.test(code)) continue;
    report(node.index, node[1]);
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

test('only the composer slot authorizes its builder and global builders remain subject to the guard', () => {
  const path = 'Future.ets';
  const source = `@Builder
function globalBuilder() {
  ConversationComposer({})
}
function plain() {
  JumpToLatestButton({})
}
struct Parent {
    build() {
      ConversationScaffold({
        header: () => { JumpToLatestButton({}) },
        messages: () => this.transcript(),
        composer: () => this.composer('draft'),
      })
    }
    @Builder
    protected composer(
      _name: string
    ) {
      ConversationComposer({})
      JumpToLatestButton({})
    }
    @Builder
    transcript() {
      ConversationComposer({})
    }
}
`;
  assert.deepEqual(checkConversationScaffold(path, source).map(line => line.split(' ')[0]).sort(),
    [path + ':3', path + ':6', path + ':11', path + ':21', path + ':25'].sort());
});
