import { http } from '@kit.NetworkKit';
import { util } from '@kit.ArkTS';
import { HarmonyHttp, HttpResponseData } from '../../network/HarmonyHttp';
import { VoiceContext, VoiceRefineRequest, VoiceRefiner, VOICE_CN_URL, VOICE_GLOBAL_URL } from './VoiceContract';
import { VOICE_REFINER_SYSTEM, VOICE_REFINER_VERSION } from './VoiceRefinerPrompt';
import { voiceDiagnostic, VoiceDiagnosticEvent } from './VoiceDiagnostics';

export interface VoiceRefineTransport {
  post(url: string, token: string, body: string, timeout: number, current?: () => boolean): Promise<HttpResponseData>;
}

class NativeVoiceRefineTransport implements VoiceRefineTransport {
  async post(url: string, token: string, body: string, timeout: number,
    current: () => boolean = (): boolean => true): Promise<HttpResponseData> {
    const headers: Record<string, string> = {};
    headers['Authorization'] = 'Bearer ' + token;
    headers['Accept'] = 'text/event-stream';
    headers['Content-Type'] = 'application/json';
    if (url.endsWith('/refine-warmup')) return new HarmonyHttp().requestJson(url, 'POST', headers, body, timeout, true);
    return new Promise<HttpResponseData>((resolve, reject) => {
      const request = http.createHttp();
      const decoder = util.TextDecoder.create('utf-8');
      const decodeOptions: util.DecodeToStringOptions = { stream: true };
      let raw = '';
      let line = '';
      let bytes = 0;
      let timer = -1;
      let done = false;
      let ended = false;
      let status = 0;
      const finish = (success: boolean): void => {
        if (done) return;
        done = true;
        clearTimeout(timer);
        request.destroy();
        if (success) resolve({ statusCode: status, body: raw });
        else reject(new Error('VOICE_REFINE_STREAM_FAILED'));
      };
      const renew = (): void => {
        clearTimeout(timer);
        timer = setTimeout((): void => finish(false), timeout);
      };
      renew();
      try {
        request.on('dataReceive', (chunk: ArrayBuffer): void => {
          if (done) return;
          bytes += chunk.byteLength;
          if (!current() || bytes > 2_000_000) { finish(false); return; }
          const decoded = decoder.decodeToString(new Uint8Array(chunk), decodeOptions);
          raw += decoded;
          line += decoded;
          let newline = line.indexOf('\n');
          while (newline >= 0) {
            const event = line.slice(0, newline).trim();
            line = line.slice(newline + 1);
            if (event.startsWith('data:')) {
              const value = event.slice(5).trim();
              if (value && value !== '[DONE]') {
                try {
                  if (contentFrom(JSON.parse(value) as Object, 'delta')) renew();
                } catch (_) {}
              }
            }
            newline = line.indexOf('\n');
          }
        });
        request.on('dataEnd', (): void => {
          ended = true;
          if (status > 0) finish(current());
        });
        const options: http.HttpRequestOptions = {
          method: http.RequestMethod.POST, header: headers, extraData: body,
          connectTimeout: timeout, readTimeout: 0, maxRedirects: 0, usingCache: false, maxLimit: 2_000_000
        };
        void request.requestInStream(url, options).then((code: number): void => {
          status = code;
          if (ended || status < 200 || status >= 300) finish(current());
        }).catch((): void => finish(false));
      } catch (_) { finish(false); }
    });
  }
}

class VoiceBudgetRow {
  used: number = 0;
  warmed: boolean = false;
  final: boolean = false;
}

export class VoiceRefineBudget {
  private rows: Map<string, VoiceBudgetRow> = new Map();

  private row(key: string): VoiceBudgetRow {
    let value = this.rows.get(key);
    if (value !== undefined) return value;
    value = new VoiceBudgetRow();
    this.rows.set(key, value);
    if (this.rows.size > 128) {
      const first = this.rows.keys().next();
      if (!first.done) this.rows.delete(first.value);
    }
    return value;
  }

  reserve(key: string, limit: number, final: boolean): boolean {
    const count = limit === 0 ? 0 : Number.isInteger(limit) && limit > 0 ? limit : 2;
    const row = this.row(key);
    if (row.final || row.used >= count - (final ? 0 : 1)) return false;
    row.used++;
    row.final = final;
    return true;
  }

  block(key: string): void { this.row(key).final = true; }

  warm(key: string, limit: number): boolean {
    const row = this.row(key);
    if (limit === 0 || row.warmed || row.final) return false;
    row.warmed = true;
    return true;
  }
}

export function normalizeVoiceHistory(rows: string[]): string[] {
  const out: string[] = [];
  const seen = new Set<string>();
  let size = 0;
  for (const raw of rows.slice(0, 256)) {
    if (typeof raw !== 'string') continue;
    const line = raw.replace(/\s+/g, ' ').trim().slice(0, 360).trim();
    if (!line || seen.has(line)) continue;
    seen.add(line);
    out.push(line);
    size += line.length + 3;
  }
  if (size <= 11940) return out;
  const recent = out.slice(0, 40);
  size = recent.reduce((sum: number, line: string): number => sum + line.length + 3, 0);
  while (recent.length > 1 && size > 7940) size -= (recent.pop()?.length ?? 0) + 3;
  return recent;
}

export function voicePromptContext(language: string, input: VoiceContext): Record<string, Object> {
  const context: Record<string, Object> = {};
  if (language.trim()) context['sourceLanguage'] = language.trim().slice(0, 40);
  const dictionary = input.dictionary.slice(0, 1000).map((term: string): string => term.trim())
    .filter((term: string): boolean => term.length > 0).map((term: string): string => '- ' + term).join('\n').slice(0, 4000);
  if (dictionary) context['userDictionary'] = dictionary;
  const history = normalizeVoiceHistory(input.history);
  if (history.length > 0) context['voiceInputHistory'] = '语音输入历史（旧到新，仅作术语、别名和用词风格参考）：\n'
    + history.reverse().map((line: string): string => '- ' + line).join('\n');
  if (input.beforeCursor) context['selectionBefore'] = input.beforeCursor.replace(/\r\n?/g, '\n').slice(-1200);
  if (input.afterCursor) context['selectionAfter'] = input.afterCursor.replace(/\r\n?/g, '\n').slice(0, 1200);
  return context;
}

function hashPart(value: string, seed: number): string {
  let hash = seed >>> 0;
  for (let i = 0; i < value.length; i++) hash = Math.imul(hash ^ value.charCodeAt(i), 0x01000193) >>> 0;
  return hash.toString(16).padStart(8, '0');
}

function hashPair(value: string): string {
  return hashPart(value, 0x811c9dc5) + hashPart(value, 0x01234567);
}

export interface VoiceAliasHint {
  term: string;
  frequency: number;
  aliases: VoiceAlias[];
}

export interface VoiceAlias {
  text: string;
  count: number;
}

export interface VoiceContextWithAliases extends VoiceContext {
  dictionaryAliasHints?: VoiceAliasHint[];
}

function matchText(value: string): string { return value.replace(/\s+/g, ' ').trim().toLocaleLowerCase(); }

export function voiceAliasMatches(text: string, hints: VoiceAliasHint[]): string {
  const transcript = matchText(text);
  if (!transcript) return '';
  const result: string[] = [];
  const seen = new Set<string>();
  const ordered = hints.slice(0, 1000).sort((a: VoiceAliasHint, b: VoiceAliasHint): number =>
    b.frequency - a.frequency || (b.aliases[0]?.count ?? 0) - (a.aliases[0]?.count ?? 0));
  for (const hint of ordered) {
    const term = matchText(hint.term);
    if (!term || seen.has(term)) continue;
    const alias = hint.aliases.slice(0, 8).sort((a: VoiceAlias, b: VoiceAlias): number =>
      b.count - a.count || b.text.length - a.text.length).find((item: VoiceAlias): boolean => {
        const key = matchText(item.text);
        return !!key && key !== term && transcript.includes(key);
      });
    if (!alias) continue;
    seen.add(term);
    result.push('- “' + alias.text + '” 可能是 “' + hint.term + '”');
    if (result.length >= 12) break;
  }
  return result.join('\n').slice(0, 1800).trim();
}

export interface VoiceRefinementResult {
  text: string;
  refined: boolean;
  fallback: boolean;
}

function refinementResult(text: string, refined: boolean): VoiceRefinementResult {
  return { text: text, refined: refined, fallback: !refined };
}

function bodyFor(input: VoiceRefineRequest, warm: boolean): string {
  const payload: Record<string, Object> = {};
  payload['promptVersion'] = VOICE_REFINER_VERSION;
  payload['context'] = voicePromptContext(input.language, input.context);
  payload['dictationText'] = warm ? '' : input.transcript.trim();
  const matches = !warm ? voiceAliasMatches(input.transcript,
    (input.context as VoiceContextWithAliases).dictionaryAliasHints ?? []) : '';
  if (matches) payload['userDictionaryMatches'] = matches;
  const wrapper: Record<string, Object> = {};
  wrapper['schemaName'] = 'dictation_refinement';
  wrapper['input'] = payload;
  const system: Record<string, string> = {};
  system['role'] = 'system';
  system['content'] = VOICE_REFINER_SYSTEM;
  const user: Record<string, string> = {};
  user['role'] = 'user';
  user['content'] = JSON.stringify(warm ? payload : wrapper);
  const body: Record<string, Object> = {};
  body['prompt_cache_key'] = 'xdt:dictation_refinement:' +
    hashPair(['auto', VOICE_REFINER_VERSION, hashPair(VOICE_REFINER_SYSTEM), hashPair('default')].join('\n'));
  body['messages'] = [system, user];
  if (!warm) {
    body['model'] = 'auto';
    const format: Record<string, string> = {};
    format['type'] = 'json_object';
    body['response_format'] = format;
    body['stream'] = true;
    const usage: Record<string, boolean> = {};
    usage['include_usage'] = true;
    body['stream_options'] = usage;
  }
  return JSON.stringify(body);
}

function record(data: Object | undefined): Record<string, Object> {
  return data && typeof data === 'object' ? data as Record<string, Object> : {};
}

function contentFrom(frame: Object, field: string): string {
  const choices = record(frame)['choices'];
  if (!Array.isArray(choices) || choices.length === 0) return '';
  const value = record(record((choices as Object[])[0])[field])['content'];
  return typeof value === 'string' ? value as string : '';
}

export function voiceRefinedText(raw: string): string {
  if (!raw || raw.length > 2_000_000) return '';
  try {
    let content = '';
    if (raw.trimStart().startsWith('{')) {
      content = contentFrom(JSON.parse(raw) as Object, 'message');
    } else {
      for (const line of raw.split(/\r?\n/)) {
        if (!line.startsWith('data:')) continue;
        const data = line.slice(5).trim();
        if (!data || data === '[DONE]') continue;
        const frame = JSON.parse(data) as Object;
        if (record(frame)['error'] !== undefined) return '';
        content += contentFrom(frame, 'delta');
        if (content.length > 64000) return '';
      }
    }
    if (!content || content.length > 64000) return '';
    const value = record(JSON.parse(content) as Object)['text'];
    return typeof value === 'string' ? (value as string).trim() : '';
  } catch (_) { return ''; }
}

export class HarmonyVoiceRefiner implements VoiceRefiner {
  private readonly budget: VoiceRefineBudget = new VoiceRefineBudget();
  private readonly http: VoiceRefineTransport;

  constructor(transport: VoiceRefineTransport) { this.http = transport; }

  private base(input: VoiceRefineRequest): string {
    if (!input.sessionId || !input.isCurrent() ||
      (input.baseUrl !== VOICE_CN_URL && input.baseUrl !== VOICE_GLOBAL_URL)) return '';
    return input.baseUrl + '/api/voice/sessions/' + encodeURIComponent(input.sessionId);
  }

  async warmup(input: VoiceRefineRequest): Promise<void> {
    const base = this.base(input);
    if (!base || !this.budget.warm(base, input.requestLimit)) return;
    try {
      const token = await input.accessToken(false);
      if (!token || !input.isCurrent()) return;
      await this.http.post(base + '/refine-warmup', token, bodyFor(input, true), 10000);
      if (!input.isCurrent()) return;
    } catch (_) { voiceDiagnostic(VoiceDiagnosticEvent.WarmupFailed); }
  }

  async refine(input: VoiceRefineRequest): Promise<string> {
    return (await this.refineResult(input)).text;
  }

  async refineResult(input: VoiceRefineRequest, final: boolean = true): Promise<VoiceRefinementResult> {
    const raw = input.transcript;
    const base = this.base(input);
    if (!base || !raw.trim() || !this.budget.reserve(base, input.requestLimit, final)) return refinementResult(raw, false);
    try {
      const url = base + '/refine?provider=auto';
      const body = bodyFor(input, false);
      const token = await input.accessToken(false);
      if (!token || !input.isCurrent()) return refinementResult(raw, false);
      let response = await this.http.post(url, token, body, 8000, input.isCurrent);
      if (!input.isCurrent()) return refinementResult(raw, false);
      if (response.statusCode === 401) {
        const fresh = await input.accessToken(true);
        if (!fresh || !input.isCurrent()) return refinementResult(raw, false);
        response = await this.http.post(url, fresh, body, 8000, input.isCurrent);
        if (!input.isCurrent()) return refinementResult(raw, false);
      }
      if (response.statusCode === 429) this.budget.block(base);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        voiceDiagnostic(VoiceDiagnosticEvent.RefineRejected, response.statusCode);
        return refinementResult(raw, false);
      }
      const output = voiceRefinedText(response.body);
      const from = raw.replace(/[^\p{L}\p{N}]/gu, '').length;
      const to = output.replace(/[^\p{L}\p{N}]/gu, '').length;
      return !output || matchText(output) === matchText(raw) || (from > 0 && to >= 48 && to >= from * 3)
        ? refinementResult(raw, false) : refinementResult(output, true);
    } catch (_) {
      voiceDiagnostic(VoiceDiagnosticEvent.RefineFailed);
      return refinementResult(raw, false);
    }
  }
}

const refiner = new HarmonyVoiceRefiner(new NativeVoiceRefineTransport());
export function getVoiceRefiner(): HarmonyVoiceRefiner { return refiner; }
