import { DlError } from '../main/ets/core/device-link/DlProtocol';
import { MessageStore } from '../main/ets/core/messages/MessageStore';
import { describe, expect, it } from '@ohos/hypium';
import { buildRenderItems, RenderItem, RenderMessageItem } from '../main/ets/core/messages/MessageRender';
import { MakerMemoryError, MakerMemoryRemote, MemoryEntryTarget, MemoryReceipt, canOpenMemoryReceipt, validateMemoryDraft,
  visibleMemoryReceipts } from '../main/ets/core/messages/MakerMemoryEntry';
import { parseMessage, readObj, readStr } from '../main/ets/core/tasks/TaskModels';
import { messageListItemPresentationState } from '../main/ets/pages/TaskScrollState';

function wire(text: string): Record<string, Object> {
  return JSON.parse(text) as Record<string, Object>;
}

export default function v151MemoryTests(): void {
  describe('conversationMemory', () => {
    it('renders receipt metadata and changes the row revision when the host patches the reply', 0, () => {
      const message = parseMessage(wire('{"id":"reply","sessionId":"task","role":"assistant","content":"Done","agentMeta":{"memoryReads":[{"key":"you.md","scope":"user","title":"Preference"},{"key":"repo.md","scope":"project","title":"Repository"},{"key":"legacy.md","title":"Legacy"},{"key":"","title":"Invalid"}],"botLearning":[{"kind":"memory","action":"updated","key":"repo.md","scope":"project","title":"Repository"},{"kind":"skill","action":"created","key":"skill","title":"Not a memory"}]}}'));
      const earlier = parseMessage(wire('{"id":"reply","sessionId":"task","role":"assistant","content":"Done"}'));
      const item = buildRenderItems([message]).find((row: RenderItem): boolean => row.key === 'reply') as RenderMessageItem;
      const before = buildRenderItems([earlier])[0];
      expect(item.memoryReads.length).assertEqual(3);
      expect(item.memoryWrites.length).assertEqual(1);
      expect(messageListItemPresentationState(item) === messageListItemPresentationState(before)).assertEqual(false);
      expect(visibleMemoryReceipts(item.memoryReads, true).map((row: MemoryReceipt): string => row.filename).join(',')).assertEqual('repo.md');
      expect(canOpenMemoryReceipt(item.memoryReads[1], true, false)).assertEqual(false);
      expect(canOpenMemoryReceipt(item.memoryReads[0], false, true)).assertEqual(true);
      expect(canOpenMemoryReceipt(item.memoryReads[1], false, true)).assertEqual(false);
      expect(canOpenMemoryReceipt(item.memoryReads[2], false, false)).assertEqual(false);
    });

    it('keeps the full reply while adding receipts from a truncated push', 0, () => {
      const store = new MessageStore();
      store.handleSessionPush('host', 'local-db:messages:created', wire(
        '{"sessionId":"task","message":{"id":"reply","clientId":"reply","sessionId":"task","role":"assistant","content":"The full reply"}}'));
      store.handleSessionPush('host', 'local-db:messages:created', wire(
        '{"sessionId":"task","message":{"id":"reply","clientId":"reply","sessionId":"task","role":"assistant","content":"Truncated","agentMeta":{"remoteContentTruncated":true,"memoryReads":[{"key":"repo.md","scope":"project","title":"Repository"}]}}}'));
      const item = buildRenderItems(store.getMessages('task'))[0] as RenderMessageItem;
      expect(item.body).assertEqual('The full reply');
      expect(item.memoryReads[0]?.filename).assertEqual('repo.md');
    });

    it('uses the target task for project reads and host identity and version for mutations', 0, async () => {
      const calls: Array<Record<string, Object>> = [];
      const entry = '{"filename":"resolved.md","title":"Repo","body":"Existing","type":"project","updatedAt":"rev-1"}';
      const remote = new MakerMemoryRemote((channel: string, args: Object[], current: () => boolean): Promise<Object> => {
        expect(channel).assertEqual('maker:remote-resources:invoke');
        expect(current()).assertEqual(true);
        const req = args[0] as Record<string, Object>;
        expect(req['collectionId']).assertEqual('maker-memory');
        expect(readObj(req, 'client')['protocolVersion']).assertEqual(1);
        calls.push(req);
        const action = readStr(req, 'actionId');
        if (action === 'read') return Promise.resolve(wire('{"result":{"ok":true,"value":{"scopeKey":"project-scope","scope":{"kind":"project","name":"Repo"},"detail":' + entry + '}}}'));
        if (action === 'update') return Promise.resolve(wire('{"result":{"ok":true,"value":' + entry.replace('rev-1', 'rev-2') + '}}'));
        return Promise.resolve(wire('{"result":{"ok":true,"value":{"deleted":true}}}'));
      }, (): boolean => true);
      const target = new MemoryEntryTarget();
      target.filename = 'receipt.md';
      target.scope = 'project';
      target.workingDir = '/project/current';
      target.remoteHostId = 'ssh-peer';
      const loaded = await remote.read(target);
      const updated = await remote.update(loaded.scopeKey, loaded.detail, 'New title', 'New body');
      await remote.remove(loaded.scopeKey, updated);
      const read = readObj(calls[0], 'input');
      expect(read['filename']).assertEqual('receipt.md');
      expect(readObj(read, 'task')['workingDir']).assertEqual('/project/current');
      expect(readObj(read, 'task')['remoteHostId']).assertEqual('ssh-peer');
      const write = readObj(calls[1], 'input');
      expect(write['scopeKey']).assertEqual('project-scope');
      expect(write['filename']).assertEqual('resolved.md');
      expect(write['body']).assertEqual('New body');
      expect(write['expectedUpdatedAt']).assertEqual('rev-1');
      expect(readObj(calls[2], 'input')['expectedUpdatedAt']).assertEqual('rev-2');
      target.scope = 'user';
      await remote.read(target);
      expect(readObj(calls[3], 'input')['task'] === undefined).assertEqual(true);
    });

    it('distinguishes unsupported computers, missing records and conflicts without exposing failure details', 0, async () => {
      const target = new MemoryEntryTarget();
      target.scope = 'user';
      target.filename = 'receipt.md';
      const unsupported = new MakerMemoryRemote(
        (): Promise<Object> => Promise.reject(new Error('[NOT_FOUND] Collection not registered')),
        (): boolean => true,
      );
      const wrappedUnsupported = new MakerMemoryRemote(
        (): Promise<Object> => Promise.reject(new Error('[IPC_ERROR] [NOT_FOUND] Collection not registered')),
        (): boolean => true,
      );
      const codedUnsupported = new MakerMemoryRemote(
        (): Promise<Object> => Promise.reject(new DlError('UNSUPPORTED_CAPABILITY', 'Collection not registered')),
        (): boolean => true,
      );
      const transportFailure = new MakerMemoryRemote(
        (): Promise<Object> => Promise.reject(new DlError('NOT_CONNECTED', 'Connection unavailable')),
        (): boolean => true,
      );
      const missing = new MakerMemoryRemote(
        (): Promise<Object> => Promise.resolve(wire('{"result":{"ok":false,"code":"NOT_FOUND","message":"Missing file"}}')),
        (): boolean => true,
      );
      const changed = new MakerMemoryRemote(
        (): Promise<Object> => Promise.resolve(wire('{"result":{"ok":false,"code":"PRECONDITION_FAILED","message":"bot-memory-changed"}}')),
        (): boolean => true,
      );
      const errors: string[] = [];
      for (const remote of [unsupported, wrappedUnsupported, codedUnsupported, transportFailure, missing, changed]) {
        try {
          await remote.read(target);
        } catch (error) {
          if (error instanceof MakerMemoryError) errors.push(error.message + ':' + error.conflict);
        }
      }
      expect(errors.join(',')).assertEqual('UNSUPPORTED_CAPABILITY:false,UNSUPPORTED_CAPABILITY:false,UNSUPPORTED_CAPABILITY:false'
        + ',REQUEST_FAILED:false,NOT_FOUND:false,PRECONDITION_FAILED:true');
    });

    it('checks the UTF-8 body budget and does not dispatch once the panel is closed', 0, async () => {
      expect(validateMemoryDraft('Title', '记'.repeat(2731))).assertEqual('too-long');
      expect(validateMemoryDraft('Title', '记'.repeat(2730))).assertEqual('');
      let requests = 0;
      const closed = new MakerMemoryRemote(
        (): Promise<Object> => { requests += 1; return Promise.resolve(wire('{}')); },
        (): boolean => false,
      );
      const target = new MemoryEntryTarget();
      try {
        await closed.read(target);
      } catch (error) {
        expect(error instanceof MakerMemoryError && error.code === 'CANCELLED').assertEqual(true);
      }
      expect(requests).assertEqual(0);
    });
  });
}
