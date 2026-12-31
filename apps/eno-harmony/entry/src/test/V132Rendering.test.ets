import { beginRemoteMediaResolve, beginManualMediaRetry, remoteMediaResolveFailed, remoteMediaResolveReady } from '../main/ets/core/messages/RemoteMediaState';
import { latestTurnReplyIndex } from '../main/ets/pages/TaskScrollState';
import { generationOutputLabel, generationRateLabel, SessionGenerationStatus } from '../main/ets/core/messages/GenerationStatus';
import { describe, expect, it } from '@ohos/hypium';
import {
  buildRenderItems, isRenderContinuation, OrcaCollabPresentation, orcaCollabCanExpand,
  orcaCollabExpansionKey, projectOrcaDispatchCard, projectOrcaPersistedMessage,
  RenderItem, RenderMessageItem, RenderToolGroupItem, RenderToolMediaItem, RenderWorkGroupItem, turnFinalAssistantIds,
} from '../main/ets/core/messages/MessageRender';
import {
  formatSessionActivityElapsed, modelRequestRetry, sessionActivityElapsedMs, sessionActivityRetry,
} from '../main/ets/core/messages/SessionActivityPresentation';
import { sentSessionMessageChipLabel } from '../main/ets/core/messages/SentQuotePresentation';
import { freezeShareProjection } from '../main/ets/core/sharing/ConversationShareProjection';
import { CONTINUE_AFTER_APP_EXIT_PROMPT, CONTINUE_AFTER_ERROR_PROMPT, deriveSessionTailPresentation } from '../main/ets/core/messages/SessionTailPresentation';
import { deriveAutoResumePresentation, hasPendingModelRecovery } from '../main/ets/core/messages/AutoResumePresentation';
import { parseInputProjection } from '../main/ets/core/messages/InputQueueStore';
import { MessageStore } from '../main/ets/core/messages/MessageStore';
import { currentWorkStep, historyWorkPreviewLines, isRunningHistoryWorkLine, runningHistoryWorkLines, runningWorkPreviewRows, WorkPreviewRow, workPreviewRows } from '../main/ets/core/messages/WorkGroupPresentation';
import { projectHistoryWorkPresentation } from '../main/ets/core/messages/HistoryWorkPresentation';
import { parseMessage, readStr, RemoteMessage } from '../main/ets/core/tasks/TaskModels';

function renderingRecord(json: string): Record<string, Object> {
  return JSON.parse(json) as Record<string, Object>;
}

function renderingMessage(id: string, role: string, content: Object, seconds: number = 0,
  sealed: boolean = false): RemoteMessage {
  const raw: Record<string, Object> = {};
  raw['id'] = id;
  raw['clientId'] = id;
  raw['sessionId'] = 'rendering-session';
  raw['role'] = role;
  raw['content'] = content;
  raw['createdAt'] = new Date(1000000 + seconds * 1000).toISOString();
  if (sealed) raw['turnCompleted'] = true;
  return parseMessage(raw);
}

function renderingTool(id: string, seconds: number, toolName: string = 'Read',
  input: Record<string, Object> = renderingRecord('{"file_path":"src/app.ets"}')): RemoteMessage {
  const content: Record<string, Object> = {};
  content['toolUseId'] = id;
  content['toolName'] = toolName;
  content['input'] = input;
  return renderingMessage(id, 'tool_use', content, seconds);
}

function renderingResult(id: string, useId: string, seconds: number): RemoteMessage {
  const content: Record<string, Object> = {};
  content['toolUseId'] = useId;
  content['text'] = 'done';
  const message = renderingMessage(id, 'tool_result', content, seconds);
  message.toolUseId = useId;
  return message;
}

function rootRenderingMessage(items: RenderItem[], id: string): RenderMessageItem | undefined {
  for (let itemIndex = 0; itemIndex < items.length; itemIndex++) {
    if (items[itemIndex].type === 'message' && items[itemIndex].key === id) {
      return items[itemIndex] as RenderMessageItem;
    }
  }
  return undefined;
}

function nestedRenderingMessage(items: RenderItem[], id: string): RenderMessageItem | undefined {
  const direct = rootRenderingMessage(items, id);
  if (direct !== undefined) return direct;
  for (let itemIndex = 0; itemIndex < items.length; itemIndex++) {
    if (items[itemIndex].type !== 'work_group') continue;
    const found = nestedRenderingMessage((items[itemIndex] as RenderWorkGroupItem).children, id);
    if (found !== undefined) return found;
  }
  return undefined;
}

function renderingTypes(items: RenderItem[]): string {
  return items.map((item: RenderItem) => item.type).join('|');
}

export default function v132RenderingTests() {
  describe('V132Rendering', () => {
    it('manual_retry_of_failed_original_ignores_late_thumbnail_generation', 0, () => {
      const original = beginRemoteMediaResolve(undefined, 'image');
      const failed = remoteMediaResolveFailed(original.state, original.generation, 'offline');
      const retry = beginManualMediaRetry(failed);
      expect(retry.forceRefresh && retry.skipCache).assertTrue();
      const late = remoteMediaResolveReady(retry.state, original.generation, 'thumbnail');
      expect(late.status).assertEqual('loading');
      expect(remoteMediaResolveReady(late, retry.generation, 'original').resolvedUrl).assertEqual('original');
    });
    it('keeps ordinary ACP Task and Agent calls in the tool timeline', 0, () => {
      const task = renderingRecord('{"toolUseId":"t","toolName":"Task","acpKind":"think","input":{}}');
      const agent = renderingRecord('{"toolUseId":"a","toolName":"Agent","acpLocations":[],"input":{}}');
      const rows = buildRenderItems([renderingMessage('t', 'tool_use', task), renderingMessage('a', 'tool_use', agent)]);
      expect(rows.length).assertEqual(1);
      expect(rows[0].type).assertEqual('work_group');
      const children = (rows[0] as RenderWorkGroupItem).children;
      expect(renderingTypes(children)).assertEqual('tool_group');
    });

    // 测试价值：真实 buildRenderItems 历史入口；Mobile v1.3.6 的已答问题仅在卡片显示一次。
    // 旧覆盖未测该 clientId，最小输入是一条 answered 回复和一条旧格式补充；tier: unit。
    it('anchors the first visible reply after the latest work, not commentary or a prior turn', 0, () => {
      const commentary = renderingMessage('commentary', 'assistant', 'Starting', 1);
      commentary.agentMeta['assistantPhase'] = 'commentary';
      const rows = buildRenderItems([
        renderingMessage('user', 'user', 'Start'),
        commentary,
        renderingTool('check', 2),
        renderingResult('checked', 'check', 3),
        renderingMessage('reply-start', 'assistant', 'The first part of the answer', 4),
        renderingMessage('reply-end', 'assistant', 'The rest of the answer', 5, true),
      ], true);
      expect(rows.findIndex((row: RenderItem): boolean => row.key === 'reply-start') >= 0).assertEqual(true);
      expect(rows[latestTurnReplyIndex(rows)]?.key).assertEqual('reply-start');
    });

    it('attaches confirmed Worker deliveries to the same turn reply across a steer input', 0, () => {
      const steer = renderingMessage('steer', 'user', 'Keep going', 5);
      steer.agentMeta['delivery'] = 'steer';
      const confirm = renderingMessage('result', 'tool_result',
        renderingRecord('{"ok":true,"target_session_id":"worker-1","target_title":"Worker · Review"}'), 2);
      confirm.toolUseId = 'dispatch';
      const rejected = renderingMessage('rejected', 'tool_result',
        renderingRecord('{"ok":false,"errorCode":"REFUSED","target_session_id":"worker-2"}'), 4);
      rejected.toolUseId = 'attempt';
      const rows = buildRenderItems([
        renderingMessage('user', 'user', 'Delegate'),
        renderingTool('dispatch', 1, 'mcp__cindy_orca__send_to_worker'), confirm,
        renderingTool('attempt', 3, 'mcp__cindy_orca__send_to_worker'), rejected,
        steer, renderingMessage('reply', 'assistant', 'Work is assigned.', 6, true),
        renderingMessage('next-user', 'user', 'Next', 7),
        renderingMessage('next-reply', 'assistant', 'Next reply', 8, true),
      ]);
      expect(rootRenderingMessage(rows, 'reply')?.orcaDispatch.length).assertEqual(1);
      expect(rootRenderingMessage(rows, 'reply')?.orcaDispatch[0].sessionId).assertEqual('worker-1');
      expect(rootRenderingMessage(rows, 'next-reply')?.orcaDispatch.length).assertEqual(0);
    });

    it('separates dispatch attribution at a hidden new companion turn without rendering the trigger', 0, () => {
      for (const continuation of [false, true]) {
        const confirm = renderingMessage('result', 'tool_result',
          renderingRecord('{"ok":true,"target_session_id":"worker-1","target_title":"Review"}'), 2);
        confirm.toolUseId = 'dispatch';
        const trigger = renderingMessage('trigger', 'user',
          continuation ? CONTINUE_AFTER_ERROR_PROMPT : '[UI_ACTION_TRIGGER] Start a new turn', 3);
        const rows = buildRenderItems([
          renderingMessage('user', 'user', 'Delegate'),
          renderingTool('dispatch', 1, 'mcp__cindy_orca__send_to_worker'), confirm, trigger,
          renderingMessage('reply', 'assistant', 'Next reply.', 4, true),
        ], false, undefined, false, '', 'unknown', false, false, true);
        expect(rootRenderingMessage(rows, 'trigger') === undefined).assertEqual(true);
        expect(rootRenderingMessage(rows, 'reply')?.orcaDispatch.length).assertEqual(continuation ? 1 : 0);
      }
    });

    it('keeps dispatch attribution across a hidden trigger in an ordinary task', 0, () => {
      const confirm = renderingMessage('result', 'tool_result',
        renderingRecord('{"ok":true,"target_session_id":"worker-1","target_title":"Review"}'), 2);
      confirm.toolUseId = 'dispatch';
      const rows = buildRenderItems([
        renderingMessage('user', 'user', 'Delegate'),
        renderingTool('dispatch', 1, 'mcp__cindy_orca__send_to_worker'), confirm,
        renderingMessage('trigger', 'user', '[UI_ACTION_TRIGGER] Start a new turn', 3),
        renderingMessage('reply', 'assistant', 'Next reply.', 4, true),
      ]);
      expect(rootRenderingMessage(rows, 'trigger') === undefined).assertEqual(true);
      expect(rootRenderingMessage(rows, 'reply')?.orcaDispatch[0]?.sessionId).assertEqual('worker-1');
    });

    it('does not carry dispatches without a reply across a visible history gap', 0, () => {
      for (const gapSeconds of [1800, 1801]) {
        const confirm = renderingMessage('result', 'tool_result',
          renderingRecord('{"ok":true,"target_session_id":"worker-1","target_title":"Review"}'), 2);
        confirm.toolUseId = 'dispatch';
        const rows = buildRenderItems([
          renderingMessage('user', 'user', 'Delegate'),
          renderingTool('dispatch', 1, 'mcp__cindy_orca__send_to_worker'), confirm,
          renderingMessage('reply', 'assistant', 'An unrelated reply.', 1 + gapSeconds, true),
        ]);
        expect(rootRenderingMessage(rows, 'reply')?.orcaDispatch.length).assertEqual(gapSeconds === 1800 ? 1 : 0);
      }
    });

    it('only attributes a batch wait to a reply when creation happened in the same turn', 0, () => {
      const creating = renderingMessage('creating', 'tool_result',
        renderingRecord('{"ok":true,"status":"in_progress","batch_id":"batch-1"}'), 2);
      creating.toolUseId = 'create';
      const batch = renderingRecord('{"ok":true,"creation_batches":[{"batch_id":"batch-1","status":"completed","results":[{"status":"created","initial_task_state":"queued","worker_session_id":"sent","label":"Review"},{"status":"created","initial_task_state":"not_requested","worker_session_id":"not-sent"}]}]}');
      const confirmed = renderingMessage('confirmed', 'tool_result', batch, 4);
      confirmed.toolUseId = 'wait';
      const foreign = renderingMessage('foreign', 'tool_result', batch, 8);
      foreign.toolUseId = 'wait-again';
      const args = renderingRecord('{"wait_for_batch":"batch-1"}');
      const rows = buildRenderItems([
        renderingMessage('user', 'user', 'Start Workers'),
        renderingTool('create', 1, 'mcp:cindy_orca:create_workers'), creating,
        renderingTool('wait', 3, 'mcp:cindy_orca:list_workers', args), confirmed,
        renderingMessage('reply', 'assistant', 'Started.', 5, true),
        renderingMessage('next-user', 'user', 'Next', 6),
        renderingTool('wait-again', 7, 'mcp:cindy_orca:list_workers', args), foreign,
        renderingMessage('next-reply', 'assistant', 'No new dispatch.', 9, true),
      ]);
      expect(rootRenderingMessage(rows, 'reply')?.orcaDispatch.length).assertEqual(1);
      expect(rootRenderingMessage(rows, 'reply')?.orcaDispatch[0].sessionId).assertEqual('sent');
      expect(rootRenderingMessage(rows, 'next-reply')?.orcaDispatch.length).assertEqual(0);
    });

    it('shows generated images outside the fold while leaving process video in the step', 0, () => {
      const result = renderingMessage('result', 'tool_result', renderingRecord(
        '{"text":"image done","cindy_process_media":[{"kind":"image","url":"https://example.com/out.png"},{"kind":"video","url":"https://example.com/process.mp4"}]}'), 2);
      result.toolUseId = 'generate';
      const rows = buildRenderItems([
        renderingTool('generate', 1, 'generate_image'), result,
        renderingMessage('reply', 'assistant', 'Here is the image.', 3, true),
      ]);
      const media = rows.find((row: RenderItem): boolean => row.type === 'tool_media') as RenderToolMediaItem;
      expect(media?.images[0].url).assertEqual('https://example.com/out.png');
      const work = rows.find((row: RenderItem): boolean => row.type === 'work_group') as RenderWorkGroupItem;
      const tools = work.children[0] as RenderToolGroupItem;
      expect(tools.tools[0].processMedia.length).assertEqual(1);
      expect(tools.tools[0].processMedia[0].kind).assertEqual('video');
    });

    it('keeps structured rate limits and policy refusal consistent in tail and history', 0, () => {
      const content = renderingRecord('{}');
      content['message'] = 'OpenAI API error (429): {"error":{"code":"rate_limit_exceeded","type":"insufficient_quota"}}';
      const rate = renderingMessage('rate', 'error', content);
      const policy = renderingMessage('policy', 'error', renderingRecord('{"reason":"acp-policy-refusal","message":"Blocked"}'));
      const explain = (row: RemoteMessage) => deriveSessionTailPresentation(
        [row], undefined, '', false, false, false, false, []);
      expect(explain(rate)?.guidance).assertEqual('v171_providerRateLimited');
      expect(explain(policy)?.retryable).assertFalse();
      expect(explain(policy)?.safetyRefusal).assertFalse();
      const historical = buildRenderItems([rate, policy, renderingMessage('later', 'user', 'Next')]);
      expect(rootRenderingMessage(historical, 'rate')?.errorGuidance).assertEqual('v171_providerRateLimited');
      expect(rootRenderingMessage(historical, 'policy')?.errorGuidance).assertEqual('v171_acpPolicyRefusal');
    });

    it('selects model guidance only for the explicit terminal reason or exact companion refusal', 0, () => {
      const upstream = renderingMessage('error', 'error',
        renderingRecord('{"reason":"upstream-server-error","message":"Turn interrupted"}'));
      const refusal = renderingMessage('refused', 'error',
        '[IPC_ERROR] [PRECONDITION_FAILED] 请先选择已开启的伙伴模型');
      const unconfirmed = renderingMessage('unconfirmed', 'error', 'server_error');
      const explain = (row: RemoteMessage) => deriveSessionTailPresentation(
        [row], undefined, '', false, false, false, false, []);
      expect(explain(upstream)?.guidance).assertEqual('v151_upstream_server_error');
      const historical = buildRenderItems([upstream, renderingMessage('later', 'user', 'Next')]);
      expect(rootRenderingMessage(historical, 'error')?.errorGuidance).assertEqual('v151_upstream_server_error');
      expect(explain(unconfirmed)?.guidance).assertEqual('');
      expect(explain(refusal)?.guidance).assertEqual('v151_companion_model_required');
      expect(explain(refusal)?.retryable).assertEqual(false);
    });

    it('keeps_answered_async_question_in_timeline_without_duplicate_bubble', 0, () => {
      const answered = renderingMessage('answered', 'user', 'already on card');
      answered.clientId = 'question-reply:answered:r';
      const reply = renderingMessage('supplement', 'user',
        '<send_user_message_question_reply>\n[{"question":"Which?","answer":"Yes"}]\n</send_user_message_question_reply>', 1);
      reply.clientId = 'question-reply:r';
      const items = buildRenderItems([answered, reply]);
      expect(rootRenderingMessage(items, 'answered')).assertUndefined();
      expect((rootRenderingMessage(items, 'supplement') as RenderMessageItem).body).assertEqual('> Which?\n\nYes');
    });
    it('renders_complete_forwarded_envelopes_without_changing_the_original', 0, () => {
      const raw = '[来源] 任务 A\n用户原话："第一行\\n第二行"\nAgent补充："请处理\\t附件"';
      const forwarded = renderingMessage('forwarded', 'user', raw);
      forwarded.agentMeta = renderingRecord('{"origin":{"kind":"session"}}');
      const item = rootRenderingMessage(buildRenderItems([forwarded]), 'forwarded') as RenderMessageItem;
      expect(item.body).assertEqual('[来源] 任务 A\n\n用户原话：\n\n第一行\n第二行\n\nAgent补充：\n\n请处理\t附件');
      expect(item.originalBody).assertEqual(raw);
      expect(forwarded.content as string).assertEqual(raw);
      const ordinary = renderingMessage('ordinary', 'user', raw);
      expect((rootRenderingMessage(buildRenderItems([ordinary]), 'ordinary') as RenderMessageItem).body).assertEqual(raw);
      const incomplete = renderingMessage('incomplete', 'user', raw.slice(0, -1));
      incomplete.agentMeta = forwarded.agentMeta;
      expect((rootRenderingMessage(buildRenderItems([incomplete]), 'incomplete') as RenderMessageItem).body)
        .assertEqual(raw.slice(0, -1));
    });

    it('excludes_orca_cards_and_source_labels_from_share_images', 0, () => {
      const visible = renderingMessage('visible', 'user', 'Visible body');
      visible.agentMeta = renderingRecord('{"sourceDevice":{"deviceId":"private-device","platform":"mobile","name":"private-phone"},"sourcePlugin":{"pluginId":"private-plugin","name":"private-name"}}');
      const report = renderingMessage('report', 'user', renderingRecord('{"orcaSource":"worker","content":"Private coordination"}'), 1);
      const projection = freezeShareProjection(buildRenderItems([visible, report]), new Set<string>(), 0);
      expect(projection.items.length).assertEqual(1);
      expect(projection.items[0].text).assertEqual('Visible body');
      const serialized = JSON.stringify(projection);
      expect(serialized.includes('private-')).assertFalse();
      expect(serialized.includes('Private coordination')).assertFalse();
    });
    it('strips_goal_only_from_assistant_display_without_changing_source_or_actions', 0, () => {
      const body = 'Done\n\x60\x60\x60json\n{"goal_status":"done"}\n\x60\x60\x60';
      const source = renderingMessage('assistant', 'assistant', body, 2, true);
      const items = buildRenderItems([renderingMessage('user', 'user', body), source]);
      const assistant = rootRenderingMessage(items, 'assistant') as RenderMessageItem;
      expect(assistant.body).assertEqual('Done');
      expect(assistant.mdBlocks[0].text).assertEqual('Done');
      expect(assistant.message === source).assertTrue();
      expect(source.content).assertEqual(body);
      expect(assistant.isTurnFinalAssistant).assertTrue();
      expect((rootRenderingMessage(items, 'user') as RenderMessageItem).body).assertEqual(body);
    });

    it('keeps_system_and_thinking_goal_examples_intact', 0, () => {
      const body = 'Example\n{"goal_setup":true}';
      const items = buildRenderItems([
        renderingMessage('thinking', 'thinking', body),
        renderingMessage('system', 'system', body, 1),
      ]);
      expect((rootRenderingMessage(items, 'system') as RenderMessageItem).body).assertEqual(body);
      const work = items[0] as RenderWorkGroupItem;
      expect(workPreviewRows(work)[0].text.includes('goal_setup')).assertTrue();
    });

    it('keeps_normal_json_and_nontrailing_goal_documentation', 0, () => {
      const examples = [
        '{"status":"done","value":42}',
        'Example: {"goal_status":"done"}\nFurther explanation',
        '\x60\x60\x60json\n{"value":{"goal_status":"example"}}\n\x60\x60\x60',
      ];
      for (let exampleIndex = 0; exampleIndex < examples.length; exampleIndex++) {
        const items = buildRenderItems([renderingMessage('json', 'assistant', examples[exampleIndex])]);
        expect((rootRenderingMessage(items, 'json') as RenderMessageItem).body).assertEqual(examples[exampleIndex]);
      }
    });

    it('does_not_make_protocol_only_snapshots_final_answers', 0, () => {
      const visible = renderingMessage('visible', 'assistant', 'Readable answer', 1);
      const protocol = renderingMessage('protocol', 'assistant', '{"goal_status":"done"}', 2);
      const items = buildRenderItems([visible, protocol], true);
      expect(rootRenderingMessage(items, 'protocol') === undefined).assertTrue();
      expect((rootRenderingMessage(items, 'visible') as RenderMessageItem).isTurnFinalAssistant).assertTrue();
      expect(turnFinalAssistantIds([protocol], false).size).assertEqual(0);
      expect(protocol.content).assertEqual('{"goal_status":"done"}');
    });

    it('projects_orca_dispatch_as_a_standalone_default_closed_card', 0, () => {
      const tool = renderingTool('dispatch', 1, 'mcp__orca_lead_bridge__create_worker',
        renderingRecord('{"label":"frontend","role":"UI","initial_task":"Build the screen"}'));
      const items = buildRenderItems([tool, renderingResult('result', 'dispatch', 2)]);
      expect(renderingTypes(items)).assertEqual('message');
      const item = items[0] as RenderMessageItem;
      const card = item.orcaCard as OrcaCollabPresentation;
      expect(card.variant).assertEqual('dispatch');
      expect(card.body).assertEqual('Build the screen');
      expect(readStr(card.titleArgs, 'who')).assertEqual('frontend');
      expect(card.defaultExpanded).assertFalse();
      expect(orcaCollabCanExpand(card)).assertTrue();
      expect(item.message === tool).assertTrue();
    });

    it('recognizes_batch_send_and_mcp_dispatch_aliases_only', 0, () => {
      const batch = projectOrcaDispatchCard('mcp:orca_lead_bridge:create_workers',
        renderingRecord('{"workers":[{"label":"UI","initial_task":"build"},{"role":"reviewer"}]}')) as OrcaCollabPresentation;
      expect(batch.body).assertEqual('UI: build\nreviewer');
      expect(batch.titleArgs['count']).assertEqual(2);
      expect(batch.defaultExpanded).assertFalse();
      const send = projectOrcaDispatchCard('send_to_worker', renderingRecord('{"message":"Continue"}')) as OrcaCollabPresentation;
      expect(send.body).assertEqual('Continue');
      expect(send.titleKey).assertEqual('interaction.collab.sendTitle');
      expect(projectOrcaDispatchCard('create_worker_backup', renderingRecord('{}'))).assertEqual(null);
      expect(projectOrcaDispatchCard('Read', renderingRecord('{}'))).assertEqual(null);
    });

    it('projects_orca_fallbacks_without_dumping_input_records', 0, () => {
      const create = projectOrcaDispatchCard('create_worker', renderingRecord('{"role":"reviewer","agent":"codex"}')) as OrcaCollabPresentation;
      expect(create.bodyKey).assertEqual('interaction.collab.dispatchRole');
      expect(readStr(create.bodyArgs, 'meta')).assertEqual('reviewer · codex');
      const batch = projectOrcaDispatchCard('create_workers', renderingRecord('{"workers":"invalid"}')) as OrcaCollabPresentation;
      expect(batch.body).assertEqual('');
      expect(batch.bodyKey).assertEqual('interaction.collab.batchBodyFallback');
      const send = projectOrcaDispatchCard('send_to_worker', renderingRecord('{"target_session_id":"worker-session"}')) as OrcaCollabPresentation;
      expect(send.body).assertEqual('→ worker-session');
    });

    it('reads_serialized_orca_reports_and_sanitizes_host_sender_labels', 0, () => {
      const source = renderingMessage('report', 'user', '{"orcaSource":"worker","content":"  Completed  "}');
      const origin: Record<string, Object> = {};
      origin['kind'] = 'orca';
      origin['senderLabel'] = '「reviewer」\nnext';
      source.agentMeta['origin'] = origin;
      const item = buildRenderItems([source])[0] as RenderMessageItem;
      const card = item.orcaCard as OrcaCollabPresentation;
      expect(card.variant).assertEqual('report');
      expect(card.body).assertEqual('Completed');
      expect(card.titleKey).assertEqual('interaction.collab.fromWorkerNamed');
      expect(readStr(card.titleArgs, 'role')).assertEqual('"reviewer" next');
      expect(card.defaultExpanded).assertFalse();
      expect(item.message === source).assertTrue();
      expect(source.content).assertEqual('{"orcaSource":"worker","content":"  Completed  "}');
    });

    it('does_not_guess_orca_messages_from_prose_or_arbitrary_json', 0, () => {
      const samples: Object[] = ['From Orca Worker: done', '{invalid',
        renderingRecord('{"orcaSource":"other","content":"normal"}'), renderingRecord('{"result":"normal"}')];
      for (let sampleIndex = 0; sampleIndex < samples.length; sampleIndex++) {
        const message = renderingMessage('normal', 'user', samples[sampleIndex]);
        expect(projectOrcaPersistedMessage(message)).assertEqual(null);
        expect((buildRenderItems([message])[0] as RenderMessageItem).orcaCard).assertEqual(null);
      }
      expect(projectOrcaPersistedMessage(renderingMessage('assistant', 'assistant',
        renderingRecord('{"orcaSource":"worker","content":"normal assistant"}')))).assertEqual(null);
    });

    it('empty_orca_messages_use_neutral_localized_fallback_not_raw_json', 0, () => {
      const source = renderingMessage('empty', 'user', renderingRecord('{"orcaSource":"worker","content":{"secret":"metadata"}}'));
      source.agentMeta['origin'] = renderingRecord('{"kind":"orca","senderLabel":"worker"}');
      const card = projectOrcaPersistedMessage(source) as OrcaCollabPresentation;
      expect(card.body).assertEqual('');
      expect(card.bodyKey).assertEqual('interaction.collab.emptyMessageBody');
      expect(card.titleKey).assertEqual('interaction.collab.fromWorker');
      const blank = new OrcaCollabPresentation();
      blank.body = ' \n ';
      expect(orcaCollabCanExpand(blank)).assertFalse();
    });

    it('orcas_new_expansion_identity_is_scoped_and_does_not_reuse_legacy_toggles', 0, () => {
      const item = buildRenderItems([
        renderingMessage('report', 'user', renderingRecord('{"orcaSource":"worker","content":"done"}')),
      ])[0] as RenderMessageItem;
      const key = orcaCollabExpansionKey('account-a', 'device-a', item);
      expect(key.startsWith('orca-expanded-')).assertTrue();
      expect(key === orcaCollabExpansionKey('account-b', 'device-a', item)).assertFalse();
      expect(key === orcaCollabExpansionKey('account-a', 'device-b', item)).assertFalse();
      const otherSessionMessage = renderingMessage('report', 'user', renderingRecord('{"orcaSource":"worker","content":"done"}'));
      otherSessionMessage.sessionId = 'other-rendering-session';
      const otherSessionItem = buildRenderItems([otherSessionMessage])[0] as RenderMessageItem;
      expect(otherSessionItem.key).assertEqual(item.key);
      expect(otherSessionItem.message?.id).assertEqual(item.message?.id);
      expect(otherSessionItem.orcaCard?.variant).assertEqual(item.orcaCard?.variant);
      expect(otherSessionItem.message?.sessionId === item.message?.sessionId).assertFalse();
      expect(key === orcaCollabExpansionKey('account-a', 'device-a', otherSessionItem)).assertFalse();
      const sameSessionItem = buildRenderItems([
        renderingMessage('report', 'user', renderingRecord('{"orcaSource":"worker","content":"done"}')),
      ])[0] as RenderMessageItem;
      expect(key).assertEqual(orcaCollabExpansionKey('account-a', 'device-a', sameSessionItem));
    });

    it('worker_reports_do_not_cut_the_user_turn_or_promote_progress_to_final', 0, () => {
      const progress = renderingMessage('progress', 'assistant', 'Checking next', 2);
      const final = renderingMessage('final', 'assistant', 'Completed', 6);
      const items = buildRenderItems([
        renderingMessage('user', 'user', 'Work'), renderingMessage('thought', 'thinking', 'Plan', 1), progress,
        renderingMessage('report', 'user', '{"orcaSource":"worker","content":"Worker done"}', 3),
        renderingTool('read', 4), renderingResult('result', 'read', 5), final,
      ]);
      expect(rootRenderingMessage(items, 'progress') === undefined).assertTrue();
      expect((nestedRenderingMessage(items, 'progress') as RenderMessageItem).isTurnFinalAssistant).assertFalse();
      expect((rootRenderingMessage(items, 'report') as RenderMessageItem).orcaCard?.variant).assertEqual('report');
      expect((rootRenderingMessage(items, 'final') as RenderMessageItem).isTurnFinalAssistant).assertTrue();
    });

    it('lead_messages_still_start_a_new_worker_turn', 0, () => {
      const progress = renderingMessage('progress', 'assistant', 'Previous answer', 2);
      const items = buildRenderItems([
        renderingMessage('user', 'user', 'Work'), renderingMessage('thought', 'thinking', 'Plan', 1), progress,
        renderingMessage('lead', 'user', renderingRecord('{"orcaSource":"lead","content":"Next task"}'), 3),
        renderingMessage('final', 'assistant', 'New answer', 4),
      ]);
      expect((rootRenderingMessage(items, 'lead') as RenderMessageItem).orcaCard?.variant).assertEqual('lead');
      expect((rootRenderingMessage(items, 'progress') as RenderMessageItem).isTurnFinalAssistant).assertTrue();
    });

    it('seals_completed_work_before_an_active_tail_but_hides_its_answer_actions_until_the_turn_settles', 0, () => {
      const final = renderingMessage('sealed', 'assistant', 'Delivered', 5, true);
      const active = renderingMessage('active', 'thinking', 'Next step', 6);
      active.isStreaming = true;
      const rows = [
        renderingMessage('user', 'user', 'Work'), renderingMessage('thought', 'thinking', 'Plan', 1),
        renderingMessage('progress', 'assistant', 'Checking', 2),
        renderingTool('read', 3), renderingResult('result', 'read', 4), final, active,
      ];
      const items = buildRenderItems(rows, true);
      expect(renderingTypes(items)).assertEqual('message|work_group|message|work_group');
      expect((items[1] as RenderWorkGroupItem).isStreaming).assertFalse();
      expect((items[3] as RenderWorkGroupItem).isStreaming).assertTrue();
      const answer = rootRenderingMessage(items, 'sealed') as RenderMessageItem;
      expect(answer.isTurnFinalAssistant).assertFalse();
      expect(answer.message === final).assertTrue();
      expect(answer.message?.clientId).assertEqual('sealed');
      active.isStreaming = false;
      expect((rootRenderingMessage(buildRenderItems(rows, false), 'sealed') as RenderMessageItem).isTurnFinalAssistant)
        .assertTrue();
    });

    it('archives_short_earlier_seals_but_keeps_last_seal_like_shared_workrun_grouping', 0, () => {
      const items = buildRenderItems([
        renderingMessage('user', 'user', 'Work'), renderingMessage('first', 'thinking', 'Plan', 1),
        renderingMessage('waiting', 'assistant', 'Still waiting', 2, true),
        renderingMessage('second', 'thinking', 'Continue', 3),
        renderingMessage('final', 'assistant', 'All done', 4, true),
      ]);
      expect(renderingTypes(items)).assertEqual('message|work_group|message');
      expect(rootRenderingMessage(items, 'waiting') === undefined).assertTrue();
      expect((nestedRenderingMessage(items, 'waiting') as RenderMessageItem).body).assertEqual('Still waiting');
      expect((rootRenderingMessage(items, 'final') as RenderMessageItem).isTurnFinalAssistant).assertTrue();
    });

    it('archives_commentary_before_the_final_answer_with_and_without_a_seal', 0, () => {
      for (const sealed of [false, true]) {
        const progress = renderingMessage('progress', 'assistant', 'Checking', 1);
        progress.agentMeta = renderingRecord('{"assistantPhase":"commentary"}');
        const items = buildRenderItems([
          renderingMessage('user', 'user', 'Work'), progress,
          renderingMessage('final', 'assistant', 'Done', 2, sealed),
        ]);
        expect(rootRenderingMessage(items, 'progress') === undefined).assertTrue();
        expect((nestedRenderingMessage(items, 'progress') as RenderMessageItem).body).assertEqual('Checking');
        expect((rootRenderingMessage(items, 'final') as RenderMessageItem).body).assertEqual('Done');
      }
    });

    it('keeps_the_whole_sealed_delivery_run_and_all_answer_source_identities', 0, () => {
      const intro = renderingMessage('intro', 'assistant', 'Here is the result', 2);
      const delivery = renderingMessage('delivery', 'assistant', '## Report\nImplemented and checked', 3, true);
      const items = buildRenderItems([
        renderingMessage('user', 'user', 'Work'), renderingMessage('first', 'thinking', 'Plan', 1), intro, delivery,
        renderingMessage('second', 'thinking', 'Notify', 4),
        renderingMessage('final', 'assistant', 'Notified', 5, true),
      ]);
      expect((rootRenderingMessage(items, 'intro') as RenderMessageItem).message === intro).assertTrue();
      expect((rootRenderingMessage(items, 'delivery') as RenderMessageItem).message === delivery).assertTrue();
      expect((rootRenderingMessage(items, 'delivery') as RenderMessageItem).isTurnFinalAssistant).assertTrue();
      expect((rootRenderingMessage(items, 'final') as RenderMessageItem).isTurnFinalAssistant).assertTrue();
    });

    it('preserves_image_delivery_prose_before_trailing_side_effect_work', 0, () => {
      const images = ['![output](cindy-media://blobs/abc)', '<img src="cindy-media://blobs/abc">'];
      for (let imageIndex = 0; imageIndex < images.length; imageIndex++) {
        const items = buildRenderItems([
          renderingMessage('user', 'user', 'Draw'), renderingMessage('thought', 'thinking', 'Plan', 1),
          renderingMessage('image', 'assistant', images[imageIndex], 2), renderingTool('notify', 3),
          renderingResult('result', 'notify', 4), renderingMessage('final', 'assistant', 'Notified', 5, true),
        ]);
        expect((rootRenderingMessage(items, 'image') as RenderMessageItem).body).assertEqual(images[imageIndex]);
      }
    });

    it('folds_interrupted_progress_on_recovery_but_keeps_errors_and_original_rows', 0, () => {
      const progress = renderingMessage('progress', 'assistant', 'Still checking', 2);
      const recovery = renderingMessage('recovery', 'user', CONTINUE_AFTER_ERROR_PROMPT, 5);
      const items = buildRenderItems([
        renderingMessage('user', 'user', 'Work'), renderingMessage('thought', 'thinking', 'Plan', 1), progress,
        renderingTool('pending', 3), renderingMessage('error', 'error', 'Connection interrupted', 4), recovery,
        renderingMessage('second', 'thinking', 'Resume', 6), renderingMessage('final', 'assistant', 'Finished', 7, true),
      ]);
      expect(rootRenderingMessage(items, 'progress') === undefined).assertTrue();
      expect((nestedRenderingMessage(items, 'progress') as RenderMessageItem).message === progress).assertTrue();
      expect(rootRenderingMessage(items, 'error') !== undefined).assertTrue();
      expect(rootRenderingMessage(items, 'recovery') === undefined).assertTrue();
      expect((rootRenderingMessage(items, 'final') as RenderMessageItem).isTurnFinalAssistant).assertTrue();
      expect(progress.content).assertEqual('Still checking');
    });

    it('auto_resume_closes_only_the_interrupted_attempt_and_keeps_delivery', 0, () => {
      const recovery = renderingMessage('recovery', 'user', '', 4);
      recovery.systemCardType = 'auto-resume';
      recovery.agentMeta['autoResume'] = true;
      const items = buildRenderItems([
        renderingMessage('user', 'user', 'Work'), renderingMessage('thought', 'thinking', 'Plan', 1),
        renderingMessage('delivery', 'assistant', '## Delivered\nKeep this report', 2, true), renderingTool('pending', 3),
        recovery, renderingMessage('next', 'thinking', 'Continue', 5),
      ], true);
      expect((rootRenderingMessage(items, 'delivery') as RenderMessageItem).isTurnFinalAssistant).assertFalse();
      expect(rootRenderingMessage(items, 'recovery') !== undefined).assertTrue();
      expect((items[items.length - 1] as RenderWorkGroupItem).isStreaming).assertTrue();
      expect(isRenderContinuation(recovery)).assertTrue();
    });

    it('recovery_recognition_uses_exact_protocol_not_general_continue_prose', 0, () => {
      const checkpoint = CONTINUE_AFTER_APP_EXIT_PROMPT + '\n\n[CINDY_RECOVERY_CHECKPOINT v1]\nstate';
      const checkpointContent: Record<string, Object> = {};
      checkpointContent['text'] = checkpoint;
      expect(isRenderContinuation(renderingMessage('checkpoint', 'user', JSON.stringify(checkpointContent)))).assertTrue();
      expect(isRenderContinuation(renderingMessage('normal', 'user', 'Continue after error'))).assertFalse();
      expect(isRenderContinuation(renderingMessage('generic', 'user', '[UI_ACTION_TRIGGER] Generate image'))).assertFalse();
      expect(isRenderContinuation(renderingMessage('assistant', 'assistant', CONTINUE_AFTER_ERROR_PROMPT))).assertFalse();
    });

    it('generic_synthetic_triggers_do_not_archive_unfinished_answers_as_recovery', 0, () => {
      const items = buildRenderItems([
        renderingMessage('user', 'user', 'Work'), renderingMessage('thought', 'thinking', 'Plan', 1),
        renderingMessage('partial', 'assistant', 'Partial answer', 2), renderingTool('pending', 3),
        renderingMessage('generic', 'user', '[UI_ACTION_TRIGGER] Generate image', 4),
      ]);
      expect(rootRenderingMessage(items, 'partial') !== undefined).assertTrue();
      expect(rootRenderingMessage(items, 'generic') === undefined).assertTrue();
    });

    it('recovery_after_a_history_gap_does_not_reclassify_work_on_the_far_side', 0, () => {
      const items = buildRenderItems([
        renderingMessage('user', 'user', 'Work'), renderingMessage('thought', 'thinking', 'Plan', 1),
        renderingMessage('partial', 'assistant', 'Partial answer', 2), renderingTool('pending', 3),
        renderingMessage('recovery', 'user', CONTINUE_AFTER_ERROR_PROMPT, 2000),
        renderingMessage('final', 'assistant', 'Finished', 2001, true),
      ]);
      expect(rootRenderingMessage(items, 'partial') !== undefined).assertTrue();
      expect((rootRenderingMessage(items, 'final') as RenderMessageItem).isTurnFinalAssistant).assertTrue();
    });

    it('steer_inputs_are_visible_without_cutting_the_active_workrun', 0, () => {
      const steer = renderingMessage('steer', 'user', 'Also check tests', 3);
      steer.agentMeta['delivery'] = 'steer';
      const items = buildRenderItems([
        renderingMessage('user', 'user', 'Work'), renderingMessage('thought', 'thinking', 'Plan', 1),
        renderingMessage('progress', 'assistant', 'Checking', 2), steer, renderingTool('read', 4),
        renderingResult('result', 'read', 5), renderingMessage('final', 'assistant', 'Finished', 6, true),
      ]);
      expect(rootRenderingMessage(items, 'progress') === undefined).assertTrue();
      expect((rootRenderingMessage(items, 'steer') as RenderMessageItem).message === steer).assertTrue();
      expect((rootRenderingMessage(items, 'final') as RenderMessageItem).isTurnFinalAssistant).assertTrue();
    });

    it('only_the_latest_work_keeps_timing_when_steer_inputs_split_a_running_turn', 0, () => {
      const first = renderingMessage('steer-1', 'user', 'Also check tests', 2);
      first.agentMeta['delivery'] = 'steer';
      const second = renderingMessage('steer-2', 'user', 'And docs', 4);
      second.agentMeta['delivery'] = 'steer';
      const third = renderingMessage('steer-3', 'user', 'And lint', 6);
      third.agentMeta['delivery'] = 'steer';
      const rows = [renderingMessage('user', 'user', 'Work'), renderingMessage('t1', 'thinking', 'Plan', 1), first,
        renderingMessage('t2', 'thinking', 'Tests', 3), second, renderingMessage('t3', 'thinking', 'Docs', 5)];
      const timing = (messages: RemoteMessage[], running: boolean): string => buildRenderItems(messages, running)
        .filter((item: RenderItem): boolean => item.type === 'work_group')
        .map((item: RenderItem): string => String((item as RenderWorkGroupItem).isStreaming)).join(',');
      expect(timing(rows, true)).assertEqual('false,false,true');
      expect(timing(rows.concat([third]), true)).assertEqual('false,false,true');
      expect(timing(rows, false)).assertEqual('false,false,false');
    });

    it('finished_work_lists_tools_that_still_run_until_the_turn_ends', 0, () => {
      const groups = (messages: RemoteMessage[], running: boolean): RenderWorkGroupItem[] => buildRenderItems(messages, running)
        .filter((item: RenderItem): boolean => item.type === 'work_group')
        .map((item: RenderItem): RenderWorkGroupItem => item as RenderWorkGroupItem);
      const flags = (items: RenderWorkGroupItem[]): string => items
        .map((item: RenderWorkGroupItem): string => item.isStreaming + '/' + item.hasRunningTools).join(',');
      const steer = renderingMessage('steer', 'user', 'Also check tests', 4);
      steer.agentMeta['delivery'] = 'steer';
      const user = renderingMessage('user', 'user', 'Work');
      const rows = [user, renderingTool('slow', 1, 'Slow'), renderingTool('quick', 2, 'Quick'),
        renderingResult('quick-result', 'quick', 3), steer, renderingTool('next', 5, 'Next')];
      const split = groups(rows, true);
      expect(flags(split)).assertEqual('false/true,true/false');
      expect(runningWorkPreviewRows(split[0]).map((row: WorkPreviewRow): string => row.tool?.toolUseId ?? '').join(','))
        .assertEqual('slow');
      expect(flags(groups(rows.concat([renderingResult('slow-result', 'slow', 6)]), true))).assertEqual('false/false,true/false');
      expect(flags(groups(rows, false))).assertEqual('false/false,false/false');

      const narrated = [user, renderingTool('slow', 1, 'Slow'), renderingMessage('first', 'assistant', 'Checking', 2),
        renderingMessage('plan', 'thinking', 'Plan', 3), renderingMessage('second', 'assistant', 'Verifying', 4),
        renderingTool('next', 5, 'Next')];
      const folded = groups(narrated, true);
      expect(flags(folded)).assertEqual('false/true,true/false');
      expect(flags(folded[0].children.filter((item: RenderItem): boolean => item.type === 'work_group')
        .map((item: RenderItem): RenderWorkGroupItem => item as RenderWorkGroupItem))).assertEqual('false/true,false/false');
      expect(runningWorkPreviewRows(folded[0]).length).assertEqual(1);
      expect(flags(groups(narrated, false))).assertEqual('false/false,false/false');
    });

    it('host_summaries_keep_running_tools_visible_before_details_load', 0, () => {
      const summary = renderingRecord('{"key":"work-1","hasRunningTools":true,"lines":[{"kind":"tool","key":"done","status":"done"},{"kind":"tool","key":"slow","status":"running"}]}');
      const hosted = renderingMessage('history-work:work-1', 'thinking', renderingRecord('{"text":"","durationMs":0}'), 1);
      hosted.agentMeta['historyWork'] = summary;
      const steer = renderingMessage('steer', 'user', 'Also check tests', 2);
      steer.agentMeta['delivery'] = 'steer';
      const rows = [renderingMessage('user', 'user', 'Work'), hosted, steer, renderingMessage('next', 'thinking', 'Next', 3)];
      const flag = (running: boolean): boolean => (buildRenderItems(rows, running)[1] as RenderWorkGroupItem).hasRunningTools;
      expect(flag(true)).assertTrue();
      expect(flag(false)).assertFalse();
      const lines = runningHistoryWorkLines([projectHistoryWorkPresentation(hosted, 'idle', false, [])]);
      expect(lines.map((line: Record<string, Object>): string => line['key'] as string).join(',')).assertEqual('slow');
    });

    it('elapsed_clock_keeps_subhour_floor_and_adds_hour_day_minutes', 0, () => {
      expect(formatSessionActivityElapsed(999)).assertEqual('0s');
      expect(formatSessionActivityElapsed(1000)).assertEqual('1s');
      expect(formatSessionActivityElapsed(60000)).assertEqual('1m 0s');
      expect(formatSessionActivityElapsed(62900)).assertEqual('1m 2s');
      expect(formatSessionActivityElapsed(3599999)).assertEqual('59m 59s');
      expect(formatSessionActivityElapsed(3600000)).assertEqual('1h 0m');
      expect(formatSessionActivityElapsed(3659999)).assertEqual('1h 0m');
      expect(formatSessionActivityElapsed(3660000)).assertEqual('1h 1m');
      expect(formatSessionActivityElapsed(86400000)).assertEqual('1d 0h 0m');
      expect(formatSessionActivityElapsed(90061000)).assertEqual('1d 1h 1m');
    });

    it('elapsed_clock_handles_invalid_and_reordered_wall_times', 0, () => {
      expect(formatSessionActivityElapsed(NaN)).assertEqual('0s');
      expect(formatSessionActivityElapsed(Infinity)).assertEqual('0s');
      expect(formatSessionActivityElapsed(-1000)).assertEqual('0s');
      expect(sessionActivityElapsedMs(10999, 10000)).assertEqual(999);
      expect(sessionActivityElapsedMs(9000, 10000)).assertEqual(0);
      expect(sessionActivityElapsedMs(10000, 0)).assertEqual(0);
    });

    // Unit · 状态条的累计输出与实时速率独立，不能用消息气泡的 token 用量代替。
    it('composer_activity_shows_only_reliable_active_generation_rate', 0, () => {
      const status = new SessionGenerationStatus();
      status.isRunning = true;
      status.tokenUsage = 6300;
      expect(generationRateLabel(status)).assertEqual('');
      status.outputTokens = 50;
      status.generationDurationMs = 1000;
      expect(generationRateLabel(status)).assertEqual('');
      status.generationActive = true;
      status.generationReliable = false;
      expect(generationRateLabel(status)).assertEqual('');
      status.generationReliable = true;
      expect(generationRateLabel(status)).assertEqual('50 tok/s');
      status.generationDurationMs = 0;
      expect(generationRateLabel(status)).assertEqual('');
      status.generationDurationMs = 1000;
      status.isRunning = false;
      expect(generationRateLabel(status)).assertEqual('');
      // Unit: the old status row omitted the cumulative output whenever a rate was present.
      // A non-zero output with an inactive or unreliable rate must still keep the total.
      status.isRunning = true;
      status.generationReliable = false;
      status.outputTokens = 6300;
      expect(generationRateLabel(status)).assertEqual('');
      expect(generationOutputLabel(status)).assertEqual('↓ 6.3k tok');
      status.outputTokens = 1200000;
      expect(generationOutputLabel(status)).assertEqual('↓ 1.2M tok');
      status.outputTokens = 0;
      expect(generationOutputLabel(status)).assertEqual('');
    });

    it('composer_activity_distinguishes_retry_causes_without_guessing_tool_phases', 0, () => {
      expect(sessionActivityRetry('Reconnecting… 1/2', '').phase).assertEqual('reconnect');
      expect(sessionActivityRetry('Busy (auto-retry 1/2)', '').phase).assertEqual('overload');
      const rateLimit = sessionActivityRetry('Retry (rate-limit-retry 1/2)', 'terminal-rate-limit-retry');
      expect(rateLimit.phase).assertEqual('rate_limit');
      expect(rateLimit.progress).assertEqual('1/2');
      expect(sessionActivityRetry('Reconnecting… 3/2', '').phase).assertEqual('');
      expect(sessionActivityRetry('Running command', '').phase).assertEqual('');
    });

    it('does not reopen an ended host turn for a nonterminal error without retry copy', 0, () => {
      const store = new MessageStore();
      const session = 'ended';
      const stamp = '"hostTurn":{"runtime":"r","seq":1}';
      store.handleMakerEvent(session, renderingRecord('{"type":"done",' + stamp + '}'));
      store.handleMakerEvent(session, renderingRecord('{"type":"error",' + stamp
        + ',"data":{"isTerminal":false,"message":"Authentication required"}}'));
      expect(store.isSessionRunning(session)).assertFalse();
      expect(store.getSessionRunStartedAt(session)).assertEqual(0);
      store.handleMakerEvent(session, renderingRecord(
        '{"type":"error","hostTurn":{"runtime":"r","seq":2},"data":{"isTerminal":false}}'));
      expect(store.isSessionRunning(session)).assertTrue();
      store.handleMakerEvent(session, renderingRecord('{"type":"done"}'));
    });

    // #15777 / unit: a status heartbeat, background output and an SDK continuation are not main-turn recovery.
    it('keeps_composer_retry_through_heartbeats_and_clears_on_main_output_or_end', 0, () => {
      const store = new MessageStore();
      const session = 'retry-test';
      const emit = (event: string): void => { store.handleMakerEvent(session, renderingRecord(event)); };
      emit('{"type":"status","data":{"isRunning":true}}');
      const rateLimit = '{"type":"error","data":{"willRetry":true,"reason":"terminal-rate-limit-retry","retryAttempt":2,"maxRetries":4}}';
      emit(rateLimit);
      expect(store.getGenerationStatus(session).retryPhase).assertEqual('rate_limit');
      expect(store.getGenerationStatus(session).retryProgress).assertEqual('2/4');
      emit('{"type":"status","data":{"isRunning":true,"outputTokens":5}}');
      emit('{"type":"thinking","turnScope":"background","data":{"text":"old turn"}}');
      emit('{"type":"done","turnContinuationId":1}');
      store.invalidateLiveTailTrust();
      expect(store.getGenerationStatus(session).retryPhase).assertEqual('rate_limit');
      emit('{"type":"thinking","data":{"text":"resumed"}}');
      expect(store.getGenerationStatus(session).retryPhase).assertEqual('');
      emit(rateLimit);
      emit('{"type":"done"}');
      emit(rateLimit);
      expect(store.getGenerationStatus(session).retryPhase).assertEqual('');
      expect(store.getGenerationStatus(session).isRunning).assertFalse();
    });
    // #15777 / unit: explicit retry does not require legacy strings or guess a billing failure is progress.
    it('projects_structured_retry_and_keeps_legacy_reconnect_markers', 0, () => {
      expect(modelRequestRetry(renderingRecord('{"willRetry":true,"message":"Reconnecting… 1/2"}'))?.phase).assertEqual('reconnect');
      expect(modelRequestRetry(renderingRecord('{"willRetry":true,"retryProgressOnly":true,"reason":"acp-overloaded"}'))?.phase).assertEqual('overload');
      expect(modelRequestRetry(renderingRecord('{"willRetry":true,"message":"retrying request"}'))?.phase).assertEqual('retry');
      expect(modelRequestRetry(renderingRecord('{"willRetry":true,"errorStatus":402}'))).assertEqual(null);
    });
    // #15777, #15316 / unit: host-declared source swap suppresses attempts; persisted network waits are not terminal.
    it('uses_host_recovery_kind_and_preserves_the_legacy_auto_resume_card', 0, () => {
      const projection = parseInputProjection(renderingRecord('{"networkRecoveryWait":{"expiresAt":100,"reason":"remote-device"},'
        + '"autoResumePending":{"live":true,"recoveryAction":"switch-source","attempt":1,"maxAttempts":2}}'), 'session');
      const switching = deriveAutoResumePresentation(projection.autoResumePending ?? renderingRecord('{}'), false);
      expect(switching.state).assertEqual('live');
      expect(switching.recoveryAction).assertEqual('switch-source');
      expect(switching.attempt).assertEqual(-1);
      expect(hasPendingModelRecovery(projection.autoResumePending)).assertTrue();
      expect(projection.networkRecoveryWaiting).assertEqual('remote-device');
      const legacy = deriveAutoResumePresentation(renderingRecord('{"live":true,"attempt":1,"maxAttempts":2}'), false);
      expect(legacy.recoveryAction).assertEqual('');
      expect(legacy.attempt).assertEqual(1);
    });
    // #14910 / unit: context overflow has a new-task hint and cannot replay old history, unlike a generic bad request.
    it('does_not_offer_same_thread_retry_after_context_overflow', 0, () => {
      const overflow = renderingMessage('overflow', 'error', renderingRecord('{"reason":"context_length_exceeded","message":"Invalid input"}'));
      const output = renderingMessage('output-limit', 'error', 'Maximum output tokens exceeded');
      const tail = deriveSessionTailPresentation([overflow], undefined, '', false, false, false, false, []);
      expect(tail?.contextOverflow).assertTrue();
      expect(tail?.retryable).assertFalse();
      const other = deriveSessionTailPresentation([output], undefined, '', false, false, false, false, []);
      expect(other?.contextOverflow).assertFalse();
      expect(other?.retryable).assertTrue();
    });
    it('sent_quote_chips_show_short_readable_markdown_not_media_ids', 0, () => {
      expect(sentSessionMessageChipLabel('**1. 深色·打开过程**：第一帧\n\n![深色-打开过程](cindy-media://blobs/abc)'))
        .assertEqual('1. 深色·打开过程：第一帧 深色-打开过程');
      expect(sentSessionMessageChipLabel('上次我用的是 Claude Code 自带的 \x60SendUserFile\x60 发文件，工具返回了已送达'))
        .assertEqual('上次我用的是 Claude Code 自带的…');
      expect(sentSessionMessageChipLabel('## Title\n\n[Readable](https://example.com)')).assertEqual('Title Readable');
      expect(sentSessionMessageChipLabel('[**Readable**](https://example.com)')).assertEqual('Readable');
      expect(sentSessionMessageChipLabel('![](cindy-media://blobs/abc)')).assertEqual('');
      expect(sentSessionMessageChipLabel('  \n ')).assertEqual('');
    });

    it('sent_quote_chips_reparse_nested_emphasis_and_strip_internal_image_residue', 0, () => {
      expect(sentSessionMessageChipLabel('**![](cindy-media://blobs/abc)**')).assertEqual('');
      expect(sentSessionMessageChipLabel('*![图](cindy-media://blobs/x)* 后文')).assertEqual('图 后文');
      expect(sentSessionMessageChipLabel('**<img src="cindy-media://blobs/x">** 尾')).assertEqual('尾');
      expect(sentSessionMessageChipLabel('**加粗 ![说明](cindy-media://blobs/y) 中**')).assertEqual('加粗 说明 中');
      expect(sentSessionMessageChipLabel('cindy-oss-attach://key/internal')).assertEqual('');
    });

    it('sent_quote_chips_never_expose_media_markup_in_wrapper_length_combinations', 0, () => {
      const tokens = ['![](cindy-media://blobs/abc)', '![图](cindy-media://blobs/abc)',
        '![' + '说'.repeat(2500) + '](cindy-media://blobs/abc)',
        '![alt](cindy-media://blobs/' + 'f'.repeat(3000) + ')',
        '<img src="cindy-media://blobs/abc" width="10">', '![x](xdt-image://abc)',
        'cindy-media://blobs/bare', 'cindy-oss-attach://private/file'];
      for (let tokenIndex = 0; tokenIndex < tokens.length; tokenIndex++) {
        const token = tokens[tokenIndex];
        const wrappers = [token, '**' + token + '**', '*' + token + '*', '***' + token + '***',
          '**外 *内 ' + token + '* 外**', '- ' + token, '| ' + token + ' |\n| --- |', '前文 ' + token + ' 后文'];
        for (let wrapperIndex = 0; wrapperIndex < wrappers.length; wrapperIndex++) {
          const tails = ['', '\n正文继续', '\n' + '下一行\n'.repeat(1000)];
          for (let tailIndex = 0; tailIndex < tails.length; tailIndex++) {
            const label = sentSessionMessageChipLabel(wrappers[wrapperIndex] + tails[tailIndex]);
            expect(/!\[|<img|cindy-media|cindy-oss-attach|xdt-image/i.test(label)).assertFalse();
          }
        }
      }
    });

    it('sent_quote_chips_bound_long_logs_without_cutting_inline_syntax', 0, () => {
      const log = '**构建日志**\n' + 'line of output\n'.repeat(20000) + '![](cindy-media://blobs/tail)';
      expect(sentSessionMessageChipLabel(log)).assertEqual('构建日志 line of output lin…');
      expect(sentSessionMessageChipLabel('开头说明 ' + 'x'.repeat(5000)).startsWith('开头说明 x')).assertTrue();
      expect(sentSessionMessageChipLabel('| **Header** |\n| --- |\n| \x60value\x60 |')).assertEqual('Header value');
    });

    it('sent_quote_chips_preserve_display_clusters_and_do_not_mutate_source_strings', 0, () => {
      expect(sentSessionMessageChipLabel('😀'.repeat(40))).assertEqual('😀'.repeat(23) + '…');
      const clusters = ['🇨🇳', '👨‍👩‍👧', '👍🏽'];
      for (let clusterIndex = 0; clusterIndex < clusters.length; clusterIndex++) {
        const source = 'a'.repeat(22) + clusters[clusterIndex] + 'bb';
        expect(sentSessionMessageChipLabel(source)).assertEqual('a'.repeat(22) + clusters[clusterIndex] + '…');
        expect(source).assertEqual('a'.repeat(22) + clusters[clusterIndex] + 'bb');
      }
      expect(sentSessionMessageChipLabel('🇨🇳🇨🇳')).assertEqual('🇨🇳🇨🇳');
      expect(sentSessionMessageChipLabel('a'.repeat(23) + 'e\u0301')).assertEqual('a'.repeat(23) + 'e\u0301');
    });

    // Unit, #15462: four different tools with only the oldest unsettled used to show four rows.
    it('running_work_keeps_the_slow_call_in_its_three_row_preview', 0, () => {
      const items = buildRenderItems([
        renderingTool('slow', 1, 'Slow'), renderingTool('older', 2, 'Older'),
        renderingResult('older-result', 'older', 3), renderingTool('second', 4, 'Second'),
        renderingResult('second-result', 'second', 5), renderingTool('last', 6, 'Last'),
        renderingResult('last-result', 'last', 7),
      ], true);
      const rows = workPreviewRows(items[0] as RenderWorkGroupItem);
      expect(rows.map((row: WorkPreviewRow): string => row.tool?.toolUseId ?? '').join(',')).assertEqual('slow,second,last');
      expect(rows[0].done).assertFalse();
    });

    // Unit, #15523: a Host can already send legacy five-line projections without local detail rows.
    it('keeps_the_current_tool_in_a_host_preview_without_fetching_details', 0, () => {
      const slow = renderingRecord('{"kind":"tool","key":"slow","status":"running"}');
      const done = renderingRecord('{"kind":"tool","key":"done","status":"done"}');
      const last = renderingRecord('{"kind":"thinking","key":"last"}');
      const lines = historyWorkPreviewLines([slow, done, done, done, last]);
      expect(lines.length).assertEqual(3);
      expect(lines[currentWorkStep(lines, isRunningHistoryWorkLine)] === slow).assertTrue();
      expect(lines[2] === last).assertTrue();
    });

    // Unit, #15471: starting a second activity must collapse the first phase, without hiding the current narration.
    it('folds_completed_phases_during_the_turn_and_keeps_the_current_narration_outside', 0, () => {
      const previous = renderingMessage('previous', 'assistant', 'Checking sources', 2);
      const current = renderingMessage('current', 'assistant', 'Now verifying', 4);
      const rows = [renderingMessage('user', 'user', 'Work'), renderingMessage('plan', 'thinking', 'Plan', 1),
        previous, renderingMessage('explore', 'thinking', 'Explore', 3), current, renderingTool('verify', 5)];
      for (const running of [true, false]) {
        const items = buildRenderItems(rows, running);
        expect(renderingTypes(items)).assertEqual('message|work_group|message|work_group');
        expect((items[1] as RenderWorkGroupItem).children.length).assertEqual(3);
        expect(rootRenderingMessage(items, 'previous') === undefined).assertTrue();
        expect(nestedRenderingMessage(items, 'previous')?.message === previous).assertTrue();
        expect(rootRenderingMessage(items, 'current')?.message === current).assertTrue();
        expect((items[3] as RenderWorkGroupItem).isStreaming).assertEqual(running);
      }
    });

    it('nested_work_preview_still_exposes_exact_tools_without_duplicate_results', 0, () => {
      const tool = renderingTool('read', 2);
      const items = buildRenderItems([
        renderingMessage('user', 'user', 'Work'), renderingMessage('thought', 'thinking', 'Plan', 1), tool,
        renderingResult('result', 'read', 3), renderingMessage('progress', 'assistant', 'Checking', 4),
        renderingMessage('more', 'thinking', 'Finish', 5), renderingMessage('final', 'assistant', 'Done', 6, true),
      ]);
      const work = items[1] as RenderWorkGroupItem;
      const rows = workPreviewRows(work, 0);
      const toolRows = rows.filter((row: WorkPreviewRow) => row.kind === 'tool');
      expect(toolRows.length).assertEqual(1);
      expect(toolRows[0].tool?.toolUseId).assertEqual('read');
      expect(toolRows[0].done).assertTrue();
      expect(rows.filter((row: WorkPreviewRow) => row.kind === 'thinking').length).assertEqual(2);
      expect((nestedRenderingMessage(items, 'progress') as RenderMessageItem).body).assertEqual('Checking');
    });
  });
}
