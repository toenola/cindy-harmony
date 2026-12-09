import { RenderItemDataSource, resolvePresentationMessage } from '../main/ets/pages/TaskMessageList';
import { messageListItemPresentationState, messageListRenderNodeKey } from '../main/ets/pages/TaskScrollState';
import { RenderItem, RenderMessageItem } from '../main/ets/core/messages/MessageRender';
import { describe, expect, it } from '@ohos/hypium';
import { DlChannels, PresenceSnapshot } from '../main/ets/core/device-link/DlProtocol';
import { homeConnectionNotice } from '../main/ets/core/device-link/HomeConnectionPresentation';
import { parseMessage, parseSession, taskMoveReadOnly } from '../main/ets/core/tasks/TaskModels';
import { TaskStore } from '../main/ets/core/tasks/TaskStore';
import { CachedTaskListDevice } from '../main/ets/core/tasks/TaskListSnapshotStore';
import { buildRenderItems, parseToolUse, RenderToolGroupItem, RenderToolItem, RenderWorkGroupItem } from '../main/ets/core/messages/MessageRender';
import { ToolActionPresentation, projectToolUseActions } from '../main/ets/core/messages/ToolUsePresentation';
import { MessageStore, mergeToolMessageHints } from '../main/ets/core/messages/MessageStore';
import { formatHistoryWorkLine } from '../main/ets/core/messages/HistoryLinePresentation';
import { deriveSystemCardPresentation, taskMoveReadOnlyReason } from '../main/ets/core/messages/SystemCardPresentation';
import { projectWorkRhythm } from '../main/ets/core/messages/WorkRhythmPresentation';
import { MinuteClock } from '../main/ets/core/messages/MinuteClock';

function wire(json: string): Record<string, Object> {
  return JSON.parse(json) as Record<string, Object>;
}

function toolAction(json: string): ToolActionPresentation {
  const tool = parseToolUse(parseMessage(wire(json)));
  return projectToolUseActions(tool.toolName, tool.inputRaw, tool.inputText, tool.hints)[0];
}

function rhythmGroup(names: string[], running: boolean = false): RenderWorkGroupItem {
  const group = new RenderWorkGroupItem();
  group.type = 'work_group';
  group.key = 'work-summary-first';
  group.isStreaming = running;
  const tools = new RenderToolGroupItem();
  tools.type = 'tool_group';
  for (const name of names) {
    const tool = new RenderToolItem();
    tool.toolName = name;
    tool.hasResult = true;
    tools.tools.push(tool);
  }
  group.children.push(tools);
  return group;
}

class RenderListEvents implements DataChangeListener {
  events: string[] = [];
  onDataReloaded(): void { this.events.push('reload'); }
  onDataAdded(index: number): void { this.onDataAdd(index); }
  onDataAdd(index: number): void { this.events.push('add:' + index); }
  onDataMoved(_from: number, _to: number): void {}
  onDataMove(_from: number, _to: number): void {}
  onDataDeleted(index: number): void { this.onDataDelete(index); }
  onDataDelete(index: number): void { this.events.push('delete:' + index); }
  onDataChanged(index: number): void { this.onDataChange(index); }
  onDataChange(index: number): void { this.events.push('change:' + index); }
  onDatasetChange(_operations: DataOperation[]): void {}
}

function renderedMessage(id: string, sessionId: string, body: string, streaming: boolean = false): RenderMessageItem {
  const row = new RenderMessageItem();
  row.type = 'message';
  row.kind = 'assistant';
  row.key = id;
  row.body = body;
  row.message = parseMessage(wire('{"role":"assistant"}'));
  row.message.id = id;
  row.message.sessionId = sessionId;
  row.message.isStreaming = streaming;
  return row;
}

function renderNodeKey(item: RenderItem): string {
  return messageListRenderNodeKey(item.key, item.type, false, messageListItemPresentationState(item));
}

export default function v143MessageStateTests(): void {
  describe('v143MessageState', () => {
    it('keeps the next turn running when an old terminal arrives after its first status', 0, () => {
      const store = new MessageStore();
      store.handleMakerEvent('s', wire('{"type":"status","hostTurn":{"runtime":"r","seq":1},'
        + '"data":{"isRunning":true,"tokenUsage":900,"outputTokens":800}}'));
      store.handleMakerEvent('s', wire('{"type":"text","data":{"text":"new reply"}}'), 'new');
      store.handleMakerEvent('s', wire('{"type":"status","hostTurn":{"runtime":"r","seq":2},"data":{"isRunning":true}}'));
      expect(store.handleMakerEvent('s', wire('{"type":"done","hostTurn":{"runtime":"r","seq":1}}'))).assertFalse();
      expect(store.getGenerationStatus('s').isRunning).assertTrue();
      expect(store.getGenerationStatus('s').tokenUsage).assertEqual(0);
      expect(store.getStreaming('s')?.text).assertEqual('new reply');
      expect(store.getStreaming('s')?.finished).assertFalse();
      store.handleMakerEvent('s', wire('{"type":"status","hostTurn":{"runtime":"new","seq":1},"data":{"isRunning":true}}'));
      expect(store.handleMakerEvent('s', wire('{"type":"error","hostTurn":{"runtime":"r","seq":2}}'))).assertFalse();
      expect(store.getGenerationStatus('s').isRunning).assertTrue();
      store.handleMakerEvent('s', wire('{"type":"done","hostTurn":{"runtime":"new","seq":1}}'));
    });

    it('updates streaming tail rows without reloading settled rows or a prepended reading anchor', 0, () => {
      const source = new RenderItemDataSource();
      const events = new RenderListEvents();
      source.registerDataChangeListener(events);
      source.replace([renderedMessage('read', 's', 'Reading'), renderedMessage('live', 's', 'A', true)], 0, renderNodeKey);
      events.events = [];
      source.replace([renderedMessage('read', 's', 'Reading'), renderedMessage('live', 's', 'AB', true)], 0, renderNodeKey);
      expect(events.events.join(',')).assertEqual('change:1');
      expect((source.getData(1) as RenderMessageItem).body).assertEqual('AB');
      events.events = [];
      source.replace([renderedMessage('older', 's', 'Older'), renderedMessage('read', 's', 'Reading'),
        renderedMessage('live', 's', 'AB', true)], 1, renderNodeKey);
      expect(events.events.join(',')).assertEqual('add:0');
      events.events = [];
      source.replace([renderedMessage('older', 's', 'Older'), renderedMessage('read', 's', 'Reading'),
        renderedMessage('live', 's', 'AB', true), renderedMessage('new', 's', 'New', true)], 0, renderNodeKey);
      expect(events.events.join(',')).assertEqual('add:3');
    });

    it('resolves a cached action to the newest row and refuses an old session or removed row', 0, () => {
      const captured = renderedMessage('stable', 's', 'Old copy');
      const latest = renderedMessage('stable', 's', 'Current copy');
      const group = new RenderWorkGroupItem();
      group.type = 'work_group';
      group.children.push(latest);
      expect(resolvePresentationMessage([group], captured, 's')?.body).assertEqual('Current copy');
      expect(resolvePresentationMessage([renderedMessage('stable', 'new', 'New session')], captured, 'new') === null).assertTrue();
      expect(resolvePresentationMessage([], captured, 's') === null).assertTrue();
    });

    it('projects exact ACP targets, respects MCP identity and never classifies a truncated command', 0, () => {
      const read = toolAction('{"role":"tool_use","content":{"toolName":"Search files","acpKind":"read","acpLocations":[{"path":"/Repo/A.ts"}],"input":{"path":"/old"}}}');
      expect(read.targetPath).assertEqual('/Repo/A.ts');
      expect(read.readKey).assertEqual('/Repo/A.ts');
      expect(read.level).assertEqual(2);
      const mcp = toolAction('{"role":"tool_use","content":{"toolName":"Read","mcpToolName":"mcp__server__lookup","acpKind":"read"}}');
      expect(mcp.level).assertEqual(3);
      const preview = toolAction('{"role":"tool_use","content":{"toolName":"Shell","acpKind":"execute","input":{"acpCommandPreview":"cat /repo/file"}}}');
      expect(preview.targetPath).assertEqual('');
      expect(preview.level).assertEqual(3);
    });

    it('keeps streaming hints on the production message projection and accepts explicit clearing', 0, () => {
      const store = new MessageStore();
      store.handleMakerEvent('s', wire('{"type":"tool_use","data":{"toolUseId":"use","toolName":"ACP step","acpKind":"read","acpLocations":[{"path":"/repo/file"}]}}'));
      expect(parseToolUse(store.getMessagesWithStreaming('s')[0]).hints.path).assertEqual('/repo/file');
      store.handleMakerEvent('s', wire('{"type":"tool_use","data":{"toolUseId":"use","toolName":"ACP step","acpLocations":[]}}'));
      const rows = store.getMessagesWithStreaming('s');
      expect(rows.length).assertEqual(1);
      expect(parseToolUse(rows[0]).hints.kind).assertEqual('read');
      expect(parseToolUse(rows[0]).hints.path === null).assertTrue();
    });

    it('retains explicit location clearing and only adds missing hints from truncated siblings', 0, () => {
      const cleared = parseMessage(wire('{"role":"tool_use","content":{"toolName":"Read","acpKind":"read","acpLocations":[]}}'));
      const old = parseMessage(wire('{"role":"tool_use","agentMeta":{"remoteContentTruncated":true},"content":{"acpKind":"read","acpLocations":[{"path":"/stale"}]}}'));
      expect(mergeToolMessageHints(cleared, old)).assertFalse();
      expect(parseToolUse(cleared).hints.path === null).assertTrue();
      const fresh = parseMessage(wire('{"role":"tool_use","content":{"toolName":"Read","input":{"description":"unchanged"}}}'));
      expect(mergeToolMessageHints(fresh, old)).assertTrue();
      expect(parseToolUse(fresh).hints.path).assertEqual('/stale');
      expect(parseToolUse(fresh).inputRaw).assertEqual('{"description":"unchanged"}');
    });

    it('projects native wait consistently in live rows and hosted preview', 0, () => {
      expect(toolAction('{"content":{"toolName":"sleep","input":{"duration_ms":90000}}}').label).assertEqual('等待 1m 30s');
      expect(toolAction('{"content":{"toolName":"sleep","input":{"durationMs":-1}}}').label).assertEqual('等待');
      const line = wire('{"kind":"tool","descriptor":{"kind":"wait","durationMs":500}}');
      expect(formatHistoryWorkLine(line, (_key: string, _args: string[]): string => 'Waited')).assertEqual('Waited 500ms');
    });

    it('keeps actual step counts and failure flags when compressing a large rhythm', 0, () => {
      const group = rhythmGroup(['sleep']);
      expect(projectWorkRhythm(group).showRhythm).assertFalse();
      const phases = new RenderWorkGroupItem();
      phases.type = 'work_group';
      for (let index = 0; index < 41; index++) {
        const phase = rhythmGroup([index === 40 ? 'exec' : 'sleep']);
        if (index === 40) (phase.children[0] as RenderToolGroupItem).tools[0].hasError = true;
        phases.children.push(phase);
      }
      const result = projectWorkRhythm(phases);
      expect(result.totalSteps).assertEqual(41);
      expect(result.counts.looking).assertEqual(40);
      expect(result.counts.acting).assertEqual(1);
      expect(result.failedCount).assertEqual(1);
      expect(result.clusters.length).assertEqual(1);
      expect(result.clusters[0].length).assertEqual(40);
      expect(result.clusters[0][39].error).assertTrue();
      expect(result.showOverview(true, true)).assertFalse();
      expect(result.showOverview(true, false)).assertTrue();
    });

    it('uses current hosted steps rather than counting them again beside local rows', 0, () => {
      const group = rhythmGroup(['sleep', 'sleep', 'sleep'], true);
      const result = projectWorkRhythm(group, (_phase: RenderWorkGroupItem): Record<string, Object>[] => [
        wire('{"kind":"thinking","text":"plan"}'),
        wire('{"kind":"tool","status":"running","hasError":true,"descriptor":{"kind":"file","action":"edit"}}'),
      ]);
      expect(result.running).assertTrue();
      expect(result.totalSteps).assertEqual(2);
      expect(result.counts.editing).assertEqual(1);
      expect(result.failedCount).assertEqual(0);
    });

    it('separates historical move markers from the source read-only state and respects patch clearing', 0, () => {
      const store = new TaskStore();
      const source = parseSession(wire('{"id":"s","taskMove":{"state":"moving","deviceId":"B","deviceName":"Beta","sessionId":"dest"}}'));
      store.upsertSession('A', source);
      store.handleSessionsPush('A', DlChannels.SESSIONS_PATCHED, wire('{"sessionId":"s","patch":{"title":"renamed"}}'));
      const patched = store.findSessionById('s', 'A');
      expect(taskMoveReadOnly(patched)).assertTrue();
      expect(taskMoveReadOnlyReason(patched?.taskMove, (key: string, args: string[]): string => key + ':' + args[0]))
        .assertEqual('v143_task_moving_readonly:Beta');
      store.handleSessionsPush('A', DlChannels.SESSIONS_PATCHED, wire('{"sessionId":"s","patch":{"taskMove":null}}'));
      expect(taskMoveReadOnly(store.findSessionById('s', 'A'))).assertFalse();
      const marker = parseMessage(wire('{"id":"m","role":"assistant","agentMeta":{"taskMove":{"from":"Alpha","to":"Beta","model":{"from":"old","to":"new"}}}}'));
      expect(buildRenderItems([marker]).length).assertEqual(1);
      expect(marker.systemCardType).assertEqual('task-move');
      const card = deriveSystemCardPresentation(marker.systemCardType, marker.systemCardData);
      expect(card.title).assertEqual('已从 Alpha 移到 Beta');
      expect(card.handoffNotice).assertEqual('这里没有 old，改用 new 继续');
      expect(taskMoveReadOnly(parseSession(wire('{"id":"dest"}')))).assertFalse();
    });

    it('keeps cached placeholders and reconnect quiet and only displays confirmed selected offline PCs', 0, () => {
      const store = new TaskStore();
      const cached = new CachedTaskListDevice();
      cached.deviceId = 'pc';
      cached.sessions = [parseSession(wire('{"id":"task"}'))];
      store.hydrateTaskListSnapshot([cached]);
      expect(store.confirmedComputerOffline('pc')).assertFalse();
      const peer = new PresenceSnapshot();
      peer.deviceId = 'pc';
      peer.platform = 'darwin';
      peer.remoteControlEnabled = true;
      store.handlePresence(peer);
      const confirmed = store.confirmedComputerOffline('pc');
      expect(homeConnectionNotice('online', false, 'pc', 'Beta', confirmed).deviceName).assertEqual('Beta');
      expect(homeConnectionNotice('online', true, 'pc', 'Beta', confirmed).kind).assertEqual('silent');
      expect(homeConnectionNotice('connecting', false, 'pc', 'Beta', confirmed).kind).assertEqual('silent');
      expect(homeConnectionNotice('online', false, '', '', confirmed).kind).assertEqual('silent');
      store.clearConnectionDeviceEvidence();
      expect(store.confirmedComputerOffline('pc')).assertFalse();
    });

    it('publishes the new minute immediately on foreground without timers in background', 0, () => {
      let now = 45_000;
      let delay = 0;
      let live = false;
      let displayed = 0;
      const clock = new MinuteClock(() => now, (_callback: () => void, remaining: number): number => {
        live = true;
        delay = remaining;
        return 1;
      }, (_timer: number): void => { live = false; });
      const off = clock.subscribe((value: number): void => { displayed = value; });
      expect(displayed).assertEqual(45_000);
      expect(delay).assertEqual(15_000);
      clock.setForeground(false);
      expect(live).assertFalse();
      now = 122_000;
      expect(displayed).assertEqual(45_000);
      clock.setForeground(true);
      expect(displayed).assertEqual(122_000);
      expect(delay).assertEqual(58_000);
      off();
      expect(live).assertFalse();
    });
  });
}
