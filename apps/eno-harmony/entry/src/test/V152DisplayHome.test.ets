import { describe, expect, it } from '@ohos/hypium';
import { RemoteMessage, RemoteSession, parseMessage } from '../main/ets/core/tasks/TaskModels';
import { codexImportUserDisplayText, turnFinalAssistantIds } from '../main/ets/core/messages/MessageRender';
import { deriveSystemCardPresentation, handoffCoverageKey } from '../main/ets/core/messages/SystemCardPresentation';
import { agentErrorGuidance, pluginPoolRetryAtMs, requiresAgentErrorConfigurationChange } from '../main/ets/core/messages/SessionTailPresentation';
import { SvgFenceCache, sanitizeSvgFence } from '../main/ets/core/messages/SvgFence';
import { MessageStore } from '../main/ets/core/messages/MessageStore';
import { applyRemoteSyncedDraftText, composerDocumentProjectedText, emptyComposerDocument, quoteNode } from '../main/ets/core/messages/ComposerDocument';
import { TaskListEntry, TaskRightStatusKind, sortPartnerWorkspaceTasks } from '../main/ets/pages/TaskListPresentation';
import {
  TaskListPreferences, parseTaskListPreferences, serializeTaskListPreferences,
} from '../main/ets/core/tasks/TaskListPreferenceStore';
import { isUnknownDevicePlaceholder, knownDeviceName } from '../main/ets/core/tasks/DeviceDisplayName';
import {
  parseUsageSnapshot, usageEstimateLabel, usageTotals, UsageSnapshot,
} from '../main/ets/core/usage/UsageDashboard';
import {
  ModelRoutingResult, modelRoutingReason, parseModelRoutingResult,
} from '../main/ets/core/model-routing/ModelRoutingModels';
import { activeAutomationFailure, parseAutomationRuns } from '../main/ets/core/scheduler/AutomationReadStore';
import {
  CatalogProject, ProjectCatalogRow, ProjectCatalogStore, ProjectCatalogView, mergeProjectCatalog,
} from '../main/ets/core/tasks/ProjectCatalog';

function record(json: string): Record<string, Object> {
  return JSON.parse(json) as Record<string, Object>;
}

function message(id: string, role: string, content: string, meta: string = '{}'): RemoteMessage {
  const out = new RemoteMessage();
  out.id = id;
  out.role = role;
  out.content = content;
  out.agentMeta = record(meta);
  return out;
}

function names(pairs: string[]): Map<string, string> {
  const out = new Map<string, string>();
  for (let i = 0; i + 1 < pairs.length; i += 2) out.set(pairs[i], pairs[i + 1]);
  return out;
}

function keyText(key: string, args: string[]): string {
  return args.length > 0 ? key + ':' + args.join(',') : key;
}

class PendingRead {
  resolve: (value: Object | undefined) => void = (): void => {};
  reject: (error: Error) => void = (): void => {};
  promise: Promise<Object | undefined>;
  constructor() {
    this.promise = new Promise<Object | undefined>((resolve, reject) => {
      this.resolve = resolve;
      this.reject = reject;
    });
  }
}

class CatalogHarness {
  now: number = 1000000;
  reads: PendingRead[] = [];
  devices: string[] = [];
  changes: number = 0;
  store: ProjectCatalogStore;
  constructor() {
    this.store = new ProjectCatalogStore((deviceId: string): Promise<Object | undefined> => {
      const read = new PendingRead();
      this.reads.push(read);
      this.devices.push(deviceId);
      return read.promise;
    }, (): number => this.now, (): void => { this.changes += 1; });
  }
}

async function settle(): Promise<void> {
  for (let i = 0; i < 6; i++) await Promise.resolve();
}

function catalogPaths(view: ProjectCatalogView): string {
  return view.rows.map((row: ProjectCatalogRow): string => row.path).join(',');
}

export default function v152DisplayHomeTests(): void {
  describe('V152DisplayHome', (): void => {
    it('keeps a steered answer inside the original turn and marks every sealed answer final', 0, (): void => {
      const user = message('u1', 'user', 'start');
      const first = message('a1', 'assistant', 'first part');
      first.turnCompleted = true;
      const steer = message('s1', 'user', 'also check tests', '{"delivery":"steer"}');
      const second = message('a2', 'assistant', 'second part');
      const settled = turnFinalAssistantIds([user, first, steer, second], false);
      expect(settled.has('a1')).assertTrue();
      expect(settled.has('a2')).assertFalse();
      expect(turnFinalAssistantIds([user, first, steer, second], true).size).assertEqual(0);
      second.turnCompleted = true;
      const sealed = turnFinalAssistantIds([user, first, steer, second], false);
      expect(sealed.has('a1') && sealed.has('a2')).assertTrue();
      const child = message('c1', 'assistant', 'subagent note', '{"parentUuid":"parent"}');
      child.turnCompleted = true;
      expect(turnFinalAssistantIds([user, first, child], false).has('c1')).assertFalse();
    });

    it('keeps a finalized text segment as the active tail until the stream ends', 0, (): void => {
      const store = new MessageStore();
      store.handleMakerEvent('s', JSON.parse('{"type":"text","data":{"text":"Checking the logs","isFinal":true}}') as Object, 'p');
      const rows = [message('u1', 'user', 'start')].concat(store.getMessagesWithStreaming('s'));
      const tail = rows[rows.length - 1];
      expect(tail.isStreaming).assertFalse();
      expect(turnFinalAssistantIds(rows, true).size).assertEqual(0);
      expect(turnFinalAssistantIds(rows, false).has(tail.id)).assertTrue();
    });

    it('re-reads an SVG fence once its closing fence arrives', 0, (): void => {
      const cache = new SvgFenceCache();
      const source = '<svg viewBox="0 0 40 20"><rect width="10" height="10"/></svg>';
      expect(cache.read(source, false).ok).assertFalse();
      expect(cache.read(source, true).ok).assertTrue();
    });

    it('keeps the quote chip when a synced draft clears its text', 0, (): void => {
      const document = emptyComposerDocument();
      document.nodes.push(quoteNode('quoted'));
      const synced = applyRemoteSyncedDraftText(document, '');
      expect(synced.nodes.length).assertEqual(1);
      expect(synced.nodes[0].type).assertEqual('quote');
      expect(composerDocumentProjectedText(synced)).assertEqual('');
    });

    it('projects only imported codex question replies and leaves ordinary text alone', 0, (): void => {
      const raw = '<send_user_message_question_reply>\n[{"question":"Ship it?","answer":"Yes"},'
        + '{"question":"Notes?","answer":""}]\n</send_user_message_question_reply>';
      expect(codexImportUserDisplayText('import:imp-codex-1', raw)).assertEqual('> Ship it?\n\nYes\n\n> Notes?');
      expect(codexImportUserDisplayText('codex-import:2', raw)).assertEqual('> Ship it?\n\nYes\n\n> Notes?');
      expect(codexImportUserDisplayText('local-1', raw)).assertEqual(raw);
      expect(codexImportUserDisplayText('import:imp-codex-1', 'plain')).assertEqual('plain');
    });

    it('carries the automation schedule name and id onto the parsed request', 0, (): void => {
      const parsed = parseMessage(record('{"id":"m","role":"user","content":"run",'
        + '"agentMeta":{"origin":{"kind":"scheduler","scheduleId":"daily","scheduleName":"  Nightly report "}}}'));
      expect(parsed.automationOrigin).assertTrue();
      expect(parsed.automationScheduleId).assertEqual('daily');
      expect(parsed.automationScheduleName).assertEqual('Nightly report');
    });

    it('describes handoff coverage, resumed sessions and summary fallback without guessing for old computers', 0, (): void => {
      expect(handoffCoverageKey(record('{"handoffCoverage":"complete"}'))).assertEqual('v152_handoff_coverage_complete');
      expect(handoffCoverageKey(record('{"handoffCoverage":"condensed","resumed":true}')))
        .assertEqual('v152_handoff_resumed_condensed');
      expect(handoffCoverageKey(record('{"handoffCoverage":"complete","resumed":true,"nativeHistory":"fallback"}')))
        .assertEqual('v152_handoff_coverage_complete');
      const subtitle = (json: string): string => deriveSystemCardPresentation('agent-switch', record(json), keyText).subtitle;
      expect(subtitle('{"nativeHistory":"fallback"}')).assertEqual('v152_handoff_fallback');
      expect(subtitle('{"resumed":true}')).assertEqual('v152_handoff_resumed');
      expect(subtitle('{"from":"codex","to":"claude-code"}')).assertEqual('');
    });

    it('maps budget, image input and plugin pool failures to their guidance and retry time', 0, (): void => {
      expect(requiresAgentErrorConfigurationChange('[IPC_ERROR] [REMOTE_AGENT_MEMBER_TOKEN_LIMIT_PAUSED]')).assertTrue();
      expect(agentErrorGuidance('[IPC_ERROR] [REMOTE_AGENT_MEMBER_TOKEN_LIMIT_PAUSED]', '')).assertEqual('v165_share_token_limit');
      expect(agentErrorGuidance('anything', 'request_budget_exceeded')).assertEqual('v152_request_budget_exceeded');
      expect(agentErrorGuidance('[MODEL_IMAGE_INPUT_UNSUPPORTED] no images', '')).assertEqual('v152_model_image_input_unsupported');
      expect(agentErrorGuidance('[IPC_ERROR] REHYDRATE_FAILED: [PLUGIN_ENGINE_RESUME_TIMEOUT] slow', ''))
        .assertEqual('v152_plugin_engine_resume_timeout');
      const cooling = 'Error: Error: [PLUGIN_ENGINE_POOL_UNAVAILABLE] cooling\nresetAtMs=5000';
      expect(agentErrorGuidance(cooling, '')).assertEqual('v152_pool_cooling');
      expect(agentErrorGuidance('[PLUGIN_ENGINE_POOL_UNAVAILABLE] login', '')).assertEqual('v152_pool_login_required');
      expect(agentErrorGuidance('[PLUGIN_ENGINE_POOL_UNAVAILABLE] other', '')).assertEqual('v152_pool_unavailable');
      expect(pluginPoolRetryAtMs('v152_pool_cooling', cooling, 1000)).assertEqual(5000);
      expect(pluginPoolRetryAtMs('v152_pool_cooling', cooling, 6000)).assertEqual(0);
      expect(pluginPoolRetryAtMs('v152_pool_login_required', cooling, 1000)).assertEqual(0);
    });

    it('draws safe SVG and drops scripts, handlers and external references', 0, (): void => {
      const plain = sanitizeSvgFence('<svg viewBox="0 0 40 20"><rect width="10" height="10" fill="url(#g)"/></svg>');
      expect(plain.ok && !plain.lossy).assertTrue();
      expect(plain.width).assertEqual(40);
      expect(plain.height).assertEqual(20);
      const hostile = sanitizeSvgFence('<svg width="10" height="10"><script>alert(1)</script>'
        + '<rect onclick="x()" width="1" height="1"/><image href="https://example.com/a.png"/>'
        + '<use href="http://example.com/s.svg#a"/><circle r="2" fill="url(https://example.com/p)"/>'
        + '<foreignObject><div>html</div></foreignObject></svg>');
      expect(hostile.ok && hostile.lossy).assertTrue();
      expect(hostile.svg.includes('script') || hostile.svg.includes('onclick') || hostile.svg.includes('example.com')
        || hostile.svg.includes('foreignObject')).assertFalse();
      expect(sanitizeSvgFence('<!DOCTYPE svg [<!ENTITY x "y">]><svg></svg>').ok).assertFalse();
      expect(sanitizeSvgFence('<svg><g></svg>').ok).assertFalse();
      expect(sanitizeSvgFence('<div></div>').ok).assertFalse();
      expect(sanitizeSvgFence('<svg xmlns="http://evil.example/ns"></svg>').ok).assertFalse();
    });

    it('orders partner tasks by attention then recency and remembers the hide preference', 0, (): void => {
      const entry = (key: string, at: string): TaskListEntry => {
        const out = new TaskListEntry();
        out.key = key;
        out.session = new RemoteSession();
        out.session.updatedAt = at;
        return out;
      };
      const statuses = new Map<string, TaskRightStatusKind>();
      statuses.set('done-new', 'done');
      statuses.set('running', 'running');
      statuses.set('waiting-old', 'waiting');
      statuses.set('error-new', 'error');
      const sorted = sortPartnerWorkspaceTasks([
        entry('done-new', '2026-12-10T10:00:00Z'), entry('idle', '2026-12-11T10:00:00Z'),
        entry('running', '2026-12-01T10:00:00Z'), entry('waiting-old', '2026-11-01T10:00:00Z'),
        entry('error-new', '2026-12-09T10:00:00Z'),
      ], (item: TaskListEntry): TaskRightStatusKind => statuses.get(item.key) ?? 'time');
      expect(sorted.map((item: TaskListEntry): string => item.key).join(','))
        .assertEqual('error-new,waiting-old,running,done-new,idle');
      const prefs = new TaskListPreferences();
      expect(parseTaskListPreferences(serializeTaskListPreferences(prefs)).hidePartnerTasks).assertFalse();
      prefs.hidePartnerTasks = true;
      expect(parseTaskListPreferences(serializeTaskListPreferences(prefs)).hidePartnerTasks).assertTrue();
    });

    it('resolves the real computer name and never shows a placeholder as one', 0, (): void => {
      expect(isUnknownDevicePlaceholder('另一台电脑')).assertTrue();
      expect(isUnknownDevicePlaceholder('Unnamed computer (2)')).assertTrue();
      expect(isUnknownDevicePlaceholder('Studio Mac')).assertFalse();
      const directory = names(['d1', 'Another computer', 'd2', 'Office']);
      const presence = names(['d1', 'Studio Mac', 'd2', 'Old name']);
      expect(knownDeviceName('d1', '', [directory, presence])).assertEqual('Studio Mac');
      expect(knownDeviceName('d2', '', [directory, presence])).assertEqual('Office');
      expect(knownDeviceName('d3', '', [directory, presence])).assertEqual('');
      expect(knownDeviceName('d4', 'd4', [names(['d4', 'd4'])])).assertEqual('');
      const twins = names(['a', 'Mac', 'b', 'Mac']);
      expect(knownDeviceName('b', '', [twins])).assertEqual('Mac (2)');
    });

    it('labels missing, partial and zero ACP estimates without inflating model totals', 0, (): void => {
      const parsed = parseUsageSnapshot(JSON.parse('{"version":1,"moneySymbol":"$","sources":[],"usage":{'
        + '"days":["d1","d2","d3"],"daily":['
        + '{"tokens":[0,0,0,0,500],"money":[0,0,0],"paid":0},'
        + '{"tokens":[100,0,0,0,200],"money":[1.5,0,0],"paid":0,"acpEstimate":0.5,"acpMissingPrice":true},'
        + '{"tokens":[0,0,0,0,10],"money":[0,0,0],"paid":0,"acpEstimate":0,"acpMissingPrice":false}]}}') as Object);
      expect(parsed !== null).assertTrue();
      const snapshot = parsed ?? new UsageSnapshot();
      const label = (start: number, end: number): string => usageEstimateLabel(usageTotals(snapshot, start, end),
        (value: number): string => '$' + value.toFixed(2), 'none', 'partial');
      expect(label(0, 1)).assertEqual('none');
      expect(label(1, 2)).assertEqual('$2.00 · partial');
      expect(label(2, 3)).assertEqual('$0.00');
      expect(label(0, 3)).assertEqual('$2.00 · partial');
      expect(usageTotals(snapshot, 2, 3).estimated).assertEqual(0);
    });

    it('explains credits fallback with or without a source name and keeps other reasons silent', 0, (): void => {
      const routed = parseModelRoutingResult(record('{"outcome":"routed","pickWhy":"creditsFallback",'
        + '"sourceName":"Work account","route":{"agentKind":"codex","providerId":"openai","model":"gpt"}}'));
      expect(routed !== null).assertTrue();
      expect(modelRoutingReason(routed as ModelRoutingResult, keyText))
        .assertEqual('v152_routing_credits_fallback_source:Work account');
      const unnamed = new ModelRoutingResult();
      unnamed.outcome = 'routed';
      unnamed.why = 'creditsFallback';
      expect(modelRoutingReason(unnamed, keyText)).assertEqual('v152_routing_credits_fallback');
      unnamed.why = 'cheapest';
      expect(modelRoutingReason(unnamed, keyText)).assertEqual('');
    });

    it('clears an old precheck failure only after a merged PR ends the same automation', 0, (): void => {
      const failure = (extra: string): string =>
        '{"id":"r1","scheduleId":"s1","status":"failed","firedAt":1000,"errorMsg":"pre-run hook failed"}' + extra;
      const merged = '{"id":"r2","scheduleId":"s1","status":"skipped","firedAt":2000,'
        + '"resultText":"PR merged; follow-up ended: #12"}';
      expect(activeAutomationFailure(parseAutomationRuns(JSON.parse('[' + failure(',' + merged) + ']') as Object))
        === undefined).assertTrue();
      const hostOnly = '{"id":"r2","scheduleId":"s1","status":"skipped","firedAt":2000,'
        + '"resultText":"All followed PRs merged; follow-up ended: #12,#13",'
        + '"preRunHookResult":{"decision":"run","automationHost":{"hostOnly":true}}}';
      expect(activeAutomationFailure(parseAutomationRuns(JSON.parse('[' + failure(',' + hostOnly) + ']') as Object))
        === undefined).assertTrue();
      const blocked = '{"id":"r2","scheduleId":"s1","status":"skipped","firedAt":2000,'
        + '"resultText":"PR merged; follow-up ended: #12","preRunHookResult":{"decision":"block"}}';
      expect(activeAutomationFailure(parseAutomationRuns(JSON.parse('[' + failure(',' + blocked) + ']') as Object))?.id)
        .assertEqual('r1');
      const otherSchedule = merged.replace('"s1"', '"s2"');
      expect(activeAutomationFailure(parseAutomationRuns(JSON.parse('[' + failure(',' + otherSchedule) + ']') as Object))?.id)
        .assertEqual('r1');
      const execution = '{"id":"r1","scheduleId":"s1","status":"failed","firedAt":1000,"errorMsg":"boom"}';
      expect(activeAutomationFailure(parseAutomationRuns(JSON.parse('[' + execution + ',' + merged + ']') as Object))?.id)
        .assertEqual('r1');
    });

    it('adds registered projects without tasks and hides task projects the computer no longer lists', 0, async (): Promise<void> => {
      const project = (path: string, at: string): CatalogProject => {
        const out = new CatalogProject();
        out.path = path;
        out.lastActivityAt = at;
        return out;
      };
      const view = new ProjectCatalogView();
      const harness = new CatalogHarness();
      harness.store.sync('d1', true);
      harness.reads[0].resolve(JSON.parse('[{"path":"/w/new","lastUsedAt":"2026-12-12T00:00:00Z"},'
        + '{"path":"/w/app","lastUsedAt":"2026-12-01T00:00:00Z"},{"path":"/w/gone","lastUsedAt":"2026-12-11T00:00:00Z","exists":false},'
        + '{"path":"/x/owners/u/bots/b/workspace","lastUsedAt":"2026-12-12T00:00:00Z"}]') as Object);
      const sessions = [project('/w/app/', '2026-12-05T00:00:00Z'), project('/w/removed', '2026-12-06T00:00:00Z')];
      expect(mergeProjectCatalog(sessions, view).length).assertEqual(2);
      await settle();
      const merged = mergeProjectCatalog(sessions, harness.store.view());
      expect(merged.map((item: CatalogProject): string => item.path).join(',')).assertEqual('/w/new,/w/gone,/w/app/');
      expect(merged[1].exists).assertFalse();
      expect(merged[1].removable).assertTrue();
      expect(harness.store.view().incomplete).assertFalse();
    });

    it('keeps the last complete project list after a failed read and paces open and retry reads', 0, async (): Promise<void> => {
      const harness = new CatalogHarness();
      harness.store.sync('d1', true);
      harness.reads[0].resolve(JSON.parse('[{"path":"/w/a","lastUsedAt":"2026-12-01T00:00:00Z"}]') as Object);
      await settle();
      harness.store.refreshOnOpen();
      expect(harness.reads.length).assertEqual(1);
      harness.now += 30000;
      harness.store.refreshOnOpen();
      expect(harness.reads.length).assertEqual(2);
      expect(harness.store.view().refreshing).assertTrue();
      harness.reads[1].reject(new Error('[DEVICE_UNRESPONSIVE] INVOKE_TIMEOUT'));
      await settle();
      expect(catalogPaths(harness.store.view())).assertEqual('/w/a');
      expect(harness.store.view().incomplete).assertTrue();
      harness.now += 30000;
      harness.store.refreshOnOpen();
      expect(harness.reads.length).assertEqual(2);
      harness.store.retry();
      expect(harness.reads.length).assertEqual(3);
      harness.reads[2].reject(new Error('[DEVICE_UNRESPONSIVE] INVOKE_TIMEOUT'));
      await settle();
      harness.now += 1000;
      harness.store.retry();
      expect(harness.reads.length).assertEqual(3);
      harness.now += 2000;
      harness.store.retry();
      harness.reads[3].resolve(JSON.parse('[]') as Object);
      await settle();
      expect(catalogPaths(harness.store.view())).assertEqual('');
      expect(harness.store.view().incomplete).assertFalse();
    });

    it('ignores a stale computer reply and treats old computers as unsupported rather than incomplete', 0, async (): Promise<void> => {
      const harness = new CatalogHarness();
      harness.store.sync('d1', true);
      harness.store.sync('d2', true);
      harness.reads[1].reject(new Error('[IPC_ERROR] [CHANNEL_NOT_ALLOWED]'));
      harness.reads[0].resolve(JSON.parse('[{"path":"/w/a","lastUsedAt":"2026-12-01T00:00:00Z"}]') as Object);
      await settle();
      expect(harness.devices.join(',')).assertEqual('d1,d2');
      expect(catalogPaths(harness.store.view())).assertEqual('');
      expect(harness.store.view().incomplete).assertFalse();
      expect(harness.store.view().settled).assertTrue();
      harness.store.sync('d1', true);
      await settle();
      expect(harness.reads.length).assertEqual(2);
      expect(catalogPaths(harness.store.view())).assertEqual('/w/a');
    });
  });
}
