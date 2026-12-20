const OFFICE_EXTENSIONS: string[] = [
  'doc', 'docx', 'xls', 'xlsx', 'ppt', 'pptx',
];
const IMAGE_EXTENSIONS: string[] = [
  'jpeg', 'jpg', 'png', 'gif', 'webp',
];
const TEXT_EXTENSIONS: string[] = [
  'js', 'ts', 'tsx', 'jsx', 'mjs', 'cjs', 'py', 'go', 'rs', 'java',
  'c', 'cpp', 'cc', 'cxx', 'h', 'hpp', 'hh', 'cs', 'rb', 'php',
  'swift', 'kt', 'kts', 'scala', 'groovy', 'coffee', 'sol', 'lua', 'dart', 'r',
  'pl', 'pm', 'ex', 'exs', 'elm', 'clj', 'cljs', 'cljc', 'fs', 'fsi',
  'fsx', 'ml', 'mli', 'hs', 'erl', 'hrl', 'zig', 'nim', 'vim', 'applescript',
  'sh', 'bash', 'zsh', 'fish', 'ps1', 'psm1', 'bat', 'cmd', 'html', 'htm',
  'xhtml', 'css', 'scss', 'sass', 'less', 'styl', 'vue', 'svelte', 'astro', 'svg',
  'json', 'json5', 'jsonc', 'jsonl', 'ndjson', 'geojson', 'yaml', 'yml', 'xml', 'toml',
  'ini', 'conf', 'cfg', 'properties', 'plist', 'tf', 'tfvars', 'hcl', 'gradle', 'cmake',
  'mk', 'mak', 'lock', 'csv', 'tsv', 'md', 'markdown', 'mdx', 'rst', 'tex',
  'bib', 'cls', 'sty', 'adoc', 'asciidoc', 'org', 'txt', 'text', 'log', 'diff',
  'patch', 'srt', 'vtt', 'po', 'pot', 'sln', 'csproj', 'vbproj', 'fsproj', 'gemspec',
  'podspec', 'cabal', 'vbhtml', 'vb', 'csx', 'cake', 'linq', 'props', 'targets', 'slnx',
  'slnf', 'config', 'resx', 'settings', 'manifest', 'nuspec', 'runsettings', 'globalconfig', 'http', 'rest',
  'xaml', 'axaml', 'resw', 'rdlc', 'rdl', 'pubxml', 'ruleset', 'dotsettings', 'testsettings', 'filters',
  'gql', 'graphqls', 'psd1', 'ps1xml', 'psql', 'bicep', 'fbs', 'thrift', 'capnp', 'avsc',
  'csproj.user', 'fsproj.user', 'vbproj.user', 'razor', 'cshtml', 'sql', 'graphql', 'proto', 'dockerfile', 'rss',
  'atom', 'gitignore', 'gitattributes', 'gitconfig', 'gitmodules', 'gitkeep', 'dockerignore', 'eslintignore', 'prettierignore', 'npmignore',
  'editorconfig', 'env', 'env.local', 'env.development', 'env.production', 'env.example', 'prettierrc', 'eslintrc', 'babelrc', 'npmrc',
  'yarnrc', 'stylelintrc', 'huskyrc', 'lintstagedrc', 'browserslistrc', 'nvmrc', 'node-version', 'python-version', 'ruby-version', 'tool-versions',
];
const COMPOUND_EXTENSIONS: string[] = [
  '.env.example', '.env.local', '.env.development', '.env.production', '.csproj.user', '.fsproj.user', '.vbproj.user',
];
const TEXT_FILENAMES: string[] = [
  'dockerfile', 'makefile', 'gemfile', 'rakefile', 'procfile', 'vagrantfile', 'jenkinsfile', 'cmakelists',
];

export function uploadExtForName(name: string): string {
  const dotIdx = name.lastIndexOf('.');
  if (dotIdx >= 0 && dotIdx < name.length - 1) {
    const ext = name.slice(dotIdx + 1).toLowerCase();
    if (/^[a-z0-9]{1,10}$/.test(ext)) return ext;
  }
  return 'bin';
}

export function attachmentCategoryForName(name: string): string {
  const lower = name.toLowerCase();
  const compound = COMPOUND_EXTENSIONS.find((suffix: string): boolean => lower.endsWith(suffix));
  const ext = compound ? compound.slice(1) : lower.slice(lower.lastIndexOf('.') + 1);
  if (lower.includes('.')) {
    if (IMAGE_EXTENSIONS.includes(ext)) return 'image';
    if (ext === 'pdf') return 'pdf';
    if (OFFICE_EXTENSIONS.includes(ext)) return 'office';
    if (TEXT_EXTENSIONS.includes(ext)) return 'text';
  } else if (TEXT_FILENAMES.includes(lower)) {
    return 'text';
  }
  return 'file';
}

export function attachmentMimeType(name: string, category: string): string {
  const ext = uploadExtForName(name);
  if (category === 'file') return 'application/octet-stream';
  if (category === 'image') return ext === 'jpg' ? 'image/jpeg' : 'image/' + ext;
  if (category === 'pdf') return 'application/pdf';
  if (category === 'text') return 'text/plain';
  if (ext === 'docx') return 'application/vnd.openxmlformats-officedocument.wordprocessingml.document';
  if (ext === 'xlsx') return 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';
  if (ext === 'pptx') return 'application/vnd.openxmlformats-officedocument.presentationml.presentation';
  if (ext === 'doc') return 'application/msword';
  if (ext === 'xls') return 'application/vnd.ms-excel';
  if (ext === 'ppt') return 'application/vnd.ms-powerpoint';
  return 'application/octet-stream';
}

export function composerFileMimeType(name: string, hint: string): string {
  return hint.trim() || attachmentMimeType(name, attachmentCategoryForName(name));
}
