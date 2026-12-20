import assert from 'node:assert/strict';
import { readdirSync, readFileSync } from 'node:fs';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';
import test from 'node:test';

const ETS_ROOT = 'entry/src/main/ets';
const root = fileURLToPath(new URL('../' + ETS_ROOT, import.meta.url));

function unboundMethods(source, file) {
  const code = source.replace(/\/\*[\s\S]*?\*\/|\/\/[^\r\n]*|'(?:\\.|[^'\\\r\n])*'|"(?:\\.|[^"\\\r\n])*"|`(?:\\[\s\S]|[^`\\])*`/g,
    literal => literal.replace(/[^\r\n]/g, ' '));
  const scopes = /^(?:export\s+)?(?:abstract\s+)?(?:struct|class)\s+[\w$]+[^\r\n{]*\{(?:[^\r\n]*\}[ \t]*$|[\s\S]*?^\})/gm;
  const declarations = /^[ \t]*((?:@[\w$]+\s+)*)(?:(?:private|public|protected|async|static|override)\s+)*([\w$]+)(?:<[^{}\n]+>)?\s*\((?:[^(){}]|\([^(){}]*\))*\)\s*(?::[^={\n]+)?\s*\{/gm;
  const diagnostics = [];
  for (const scope of code.matchAll(scopes)) {
    const methods = new Set();
    for (const [, decorators, method] of scope[0].matchAll(declarations)) {
      if (!/@LocalBuilder\b/.test(decorators)) methods.add(method);
    }
    for (const match of scope[0].matchAll(/[{,]\s*[\w$]+\s*:\s*(this\.([\w$]+))\s*(?=[,}])/g)) {
      const [, reference, method] = match;
      if (!methods.has(method)) continue;
      const offset = scope.index + match.index + match[0].indexOf(reference);
      const line = code.slice(0, offset).split('\n').length;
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
