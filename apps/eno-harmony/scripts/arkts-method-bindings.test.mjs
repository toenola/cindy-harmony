import assert from 'node:assert/strict';
import { readdirSync, readFileSync } from 'node:fs';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';
import test from 'node:test';

const ETS_ROOT = 'entry/src/main/ets';
const root = fileURLToPath(new URL('../' + ETS_ROOT, import.meta.url));

const NON_CALL_PREFIX = new Set(['if', 'while', 'for', 'switch', 'catch', 'with', 'return', 'throw', 'typeof', 'void', 'yield']);

function positionalMethodReferences(code, builders) {
  const references = [];
  const stack = [];
  let previous = '';
  for (const match of code.matchAll(/this\.[\w$]+|\.?[a-zA-Z_$][\w$]*|[^\s]/g)) {
    const token = match[0];
    const current = stack.at(-1);
    if (token.startsWith('this.') && current?.open === '(' && current.name &&
      (previous === '(' || previous === ',') && /^\s*[,)]/.test(code.slice(match.index + token.length))) {
      const menuBuilder = current.name === '.bindMenu' && current.argument <= 1 && builders.has(token.slice(5));
      if (!menuBuilder) references.push([token, match.index]);
    }
    if ('([{'.includes(token)) {
      const name = /^\.?[a-zA-Z_$][\w$]*$/.test(previous) && !NON_CALL_PREFIX.has(previous) ? previous : '';
      stack.push({ open: token, name, argument: 0 });
    } else if (')]}'.includes(token)) {
      stack.pop();
    } else if (token === ',' && current?.open === '(') {
      current.argument++;
    }
    previous = token;
  }
  return references;
}

function unboundMethods(source, file) {
  const code = source.replace(/\/\*[\s\S]*?\*\/|\/\/[^\r\n]*|'(?:\\.|[^'\\\r\n])*'|"(?:\\.|[^"\\\r\n])*"|`(?:\\[\s\S]|[^`\\])*`/g,
    literal => literal.replace(/[^\r\n]/g, ' '));
  const scopes = /^(?:export\s+)?(?:abstract\s+)?(?:struct|class)\s+[\w$]+[^\r\n{]*\{(?:[^\r\n]*\}[ \t]*$|[\s\S]*?^\})/gm;
  const declarations = /^[ \t]*((?:@[\w$]+\s+)*)(?:(?:private|public|protected|async|static|override)\s+)*([\w$]+)(?:<[^{}\n]+>)?\s*\((?:[^(){}]|\([^(){}]*\))*\)\s*(?::[^={\n]+)?\s*\{/gm;
  const diagnostics = [];
  for (const scope of code.matchAll(scopes)) {
    const methods = new Set();
    const builders = new Set();
    for (const [, decorators, method] of scope[0].matchAll(declarations)) {
      if (!/@LocalBuilder\b/.test(decorators)) methods.add(method);
      if (/@Builder\b/.test(decorators)) builders.add(method);
    }
    const references = positionalMethodReferences(scope[0], builders);
    for (const match of scope[0].matchAll(/[{,]\s*[\w$]+\s*:\s*(this\.([\w$]+))\s*(?=[,}])/g)) {
      const reference = match[1];
      references.push([reference, match.index + match[0].indexOf(reference)]);
    }
    for (const [reference, index] of references.sort((a, b) => a[1] - b[1])) {
      const method = reference.slice(5);
      if (!methods.has(method)) continue;
      const line = code.slice(0, scope.index + index).split('\n').length;
      diagnostics.push(`${file}:${line}  ${reference} will lose its receiver. Pass an arrow that calls ${reference}(...) or use @LocalBuilder for a builder.`);
    }
  }
  return diagnostics;
}

test('ArkTS child bindings capture the parent receiver', () => {
  const files = readdirSync(root, { recursive: true }).filter(path => path.endsWith('.ets')).sort();
  const diagnostics = files.flatMap(path =>
    unboundMethods(readFileSync(join(root, path), 'utf8'), join(ETS_ROOT, path)));
  assert.equal(diagnostics.join('\n'), '');
});

test('ArkTS method guard flags bare methods and builder references with source locations', () => {
  const source = `
@Component
struct Parent {
  @Builder
  headerLeading(): void {}

  private async save(): Promise<void> {}
  @LocalBuilder localHeader() {}
  close = (): void => {};
  build() {
    TaskCenteredHeader({ leading: this.headerLeading,
      onSave: this.save, close: this.close, title: this.localHeader,
      trailing: (): void => this.headerLeading() })
    Child({ version: this.version, value: this.save(), callback: this.save.bind(this) })
    Text('{ onSave: this.save }')
  }
}
@Component
struct Sibling {
  save = (): void => {};
  build() {
    Child({ onSave: this.save })
  }
}
`;
  assert.deepEqual(unboundMethods(source, 'Parent.ets').map(message => message.split('  ')[0]),
    ['Parent.ets:11', 'Parent.ets:12']);
});

test('ArkTS method guard checks ordinary call arguments and permits native bindMenu builders', () => {
  const source = `
struct Parent {
  @Builder
  menu() {}

  save() {}
  @LocalBuilder localMenu() {}
  close = (): void => {};
  build() {
    Row().bindMenu(this.menu)
    Row().bindMenu(true, this.menu, options(this.save))
    Row().bindMenu(true, this.save)
    options(this.save, true)
    options({ value: true }, this.menu)
    options([this.save], this.close)
    options(this.localMenu, () => this.save())
  }
}
`;
  assert.deepEqual(unboundMethods(source, 'Parent.ets').map(message => message.split('  ')[0]),
    ['Parent.ets:11', 'Parent.ets:12', 'Parent.ets:13', 'Parent.ets:14']);
});
