import { RemoteImageRef, RemoteSerializedAttachment } from '../main/ets/core/attachments/AttachmentModels';
import { describe, expect, it } from '@ohos/hypium';
import { ComposerDraftSync, DraftAttachment, DraftComposerPorts, DRAFT_GET, DRAFT_MUTATE } from '../main/ets/core/messages/ComposerDraftSync';
import { fileDraftId, imageDraftId, markedImageIndex, mergeDraftTray } from '../main/ets/core/attachments/ComposerDraftTray';
import { ComposerFile, ComposerImage } from '../main/ets/core/attachments/ComposerAttachmentItems';

class DraftGate<T> {
  readonly promise: Promise<T>;
  resolve: (value: T) => void = (_value: T): void => {};
  constructor() {
    this.promise = new Promise<T>((resolve) => { this.resolve = resolve; });
  }
}

function wire(text: string): Record<string, Object> {
  return JSON.parse(text) as Record<string, Object>;
}

async function settleDraft(): Promise<void> {
  for (let index = 0; index < 12; index++) await Promise.resolve();
}

export default function composerDraftSyncTests(): void {
  describe('composerDraftSync', () => {
    it('finds the image being annotated after draft sync changes its local upload identity', 0, () => {
      const original = new ComposerImage();
      original.status = 'ready';
      original.uri = 'file://image.jpg';
      const ref = new RemoteImageRef();
      ref.url = 'https://example.invalid/image.jpg';
      original.ref = ref;
      const target = imageDraftId(original);
      const incoming = new DraftAttachment();
      incoming.id = target;
      incoming.category = 'image';
      incoming.mediaUrl = 'cindy-media://blobs/' + 'a'.repeat(64) + '.jpg';
      const tray = mergeDraftTray([original], [], [incoming], []);
      expect(tray.images.length).assertEqual(1);
      expect(tray.images[0].localId === original.localId).assertFalse();
      expect(markedImageIndex(tray.images, target)).assertEqual(0);
      expect(markedImageIndex([new ComposerImage()], target)).assertEqual(-1);
    });

    it('does not send cached text to an unsupported peer, including a second composer', 0, async () => {
      const service = new ComposerDraftSync();
      const probe = new DraftGate<Object | undefined>();
      const started = new DraftGate<boolean>();
      const calls: string[] = [];
      service.invoke = (_device: string, channel: string): Promise<Object | undefined> => {
        calls.push(channel);
        started.resolve(true);
        return probe.promise.then(() => { throw new Error('[CHANNEL_NOT_ALLOWED] old host'); });
      };
      const first = service.bind('account', 'old', 'task', (): boolean => true, new DraftComposerPorts());
      first.committedText('private draft');
      first.updateConnection('old-link');
      first.flush();
      await started.promise;
      expect(calls.join(',')).assertEqual(DRAFT_GET);
      probe.resolve(undefined);
      await settleDraft();
      first.close();
      const second = service.bind('account', 'old', 'another', (): boolean => true, new DraftComposerPorts());
      second.updateConnection('new-link');
      second.committedText('different private draft');
      second.flush();
      await settleDraft();
      expect(calls.join(',')).assertEqual(DRAFT_GET);
      second.close();
    });

    it('replays an offline clear before a newer local edit, after the host proves support', 0, async () => {
      const service = new ComposerDraftSync();
      const probe = new DraftGate<Object | undefined>();
      const getStarted = new DraftGate<boolean>();
      const mutation = new DraftGate<Record<string, Object>>();
      const subsequentText = new DraftGate<Record<string, Object>>();
      const calls: string[] = [];
      service.invoke = (_device: string, channel: string, args: Object[]): Promise<Object | undefined> => {
        calls.push(channel);
        if (channel === DRAFT_GET) {
          getStarted.resolve(true);
          return probe.promise;
        }
        const options = args[0] as Record<string, Object>;
        if (options['op'] === 'clear') mutation.resolve(options);
        else subsequentText.resolve(options);
        const reply: Record<string, Object> = { 'revision': options['op'] === 'clear' ? 9 : 10, 'applied': true };
        return Promise.resolve(reply);
      };
      const first = service.bind('account', 'host', 'task', (): boolean => true, new DraftComposerPorts());
      first.clear('sent');
      first.committedText('next draft');
      first.close();
      const next = service.bind('account', 'host', 'task', (): boolean => true, new DraftComposerPorts());
      next.updateConnection('link');
      await getStarted.promise;
      expect(calls.join(',')).assertEqual(DRAFT_GET);
      probe.resolve(wire('{"sessionKey":"task","revision":8,"draft":null}'));
      const request = await mutation.promise;
      expect(calls.slice(0, 2).join(',')).assertEqual(DRAFT_GET + ',' + DRAFT_MUTATE);
      expect(request['op']).assertEqual('clear');
      expect(request['reason']).assertEqual('sent');
      expect(request['sessionKey']).assertEqual('task');
      const updated = await subsequentText.promise;
      expect(updated['baseRevision']).assertEqual(9);
      expect(updated['text']).assertEqual('next draft');
      next.close();
    });

    it('leaves equal text untouched and does not apply pushes from another peer or during composition', 0, async () => {
      const service = new ComposerDraftSync();
      service.invoke = async (): Promise<Object | undefined> => wire('{"sessionKey":"task","revision":0,"draft":null}');
      const ports = new DraftComposerPorts();
      let composing = false;
      let current = '中文';
      let replacements = 0;
      ports.composing = (): boolean => composing;
      ports.text = (): string => current;
      ports.applyText = (text: string): void => { current = text; replacements++; };
      const binding = service.bind('account', 'host', 'task', (): boolean => true, ports);
      binding.updateConnection('link');
      await settleDraft();
      service.receive('host', wire('{"sessionKey":"task","op":"setText","revision":1,'
        + '"draft":{"sessionKey":"task","text":"中文","revision":1,"attachments":[]}}'));
      expect(replacements).assertEqual(0);
      composing = true;
      service.receive('other', wire('{"sessionKey":"task","op":"clear","revision":4}'));
      service.receive('host', wire('{"sessionKey":"task","op":"setText","revision":2,'
        + '"draft":{"sessionKey":"task","text":"远端","revision":2,"attachments":[]}}'));
      expect(current).assertEqual('中文');
      composing = false;
      binding.resume();
      expect(current).assertEqual('远端');
      expect(replacements).assertEqual(1);
      binding.close();
    });

    it('clears the sent draft after the composer closes with a text write in flight', 0, async () => {
      const service = new ComposerDraftSync();
      const started = new DraftGate<boolean>();
      const textReply = new DraftGate<Object | undefined>();
      const ops: string[] = [];
      service.invoke = (_device: string, channel: string, args: Object[]): Promise<Object | undefined> => {
        if (channel === DRAFT_GET) return Promise.resolve(wire('{"sessionKey":"task","revision":1,"draft":null}'));
        const op = (args[0] as Record<string, Object>)['op'] as string;
        ops.push(op);
        if (op === 'setText') {
          started.resolve(true);
          return textReply.promise;
        }
        return Promise.resolve(wire('{"revision":3,"applied":true,"draft":null}'));
      };
      const binding = service.bind('account', 'host', 'task', (): boolean => true, new DraftComposerPorts());
      binding.updateConnection('link');
      binding.committedText('sent text');
      binding.flush();
      await started.promise;
      binding.clear('sent');
      binding.close();
      textReply.resolve(wire('{"revision":2,"applied":true,"draft":null}'));
      await settleDraft();
      expect(ops.join(',')).assertEqual('setText,clear');
    });

    it('retries a failed capability read only after reconnecting without disabling the peer', 0, async () => {
      const service = new ComposerDraftSync();
      const calls: string[] = [];
      service.invoke = (_device: string, channel: string): Promise<Object | undefined> => {
        calls.push(channel);
        if (calls.length === 1) return Promise.reject(new Error('[UNSUPPORTED_CAPABILITY] not available'));
        return Promise.resolve(channel === DRAFT_GET ? wire('{"sessionKey":"task","revision":1,"draft":null}')
          : wire('{"revision":2,"applied":true,"draft":null}'));
      };
      const binding = service.bind('account', 'host', 'task', (): boolean => true, new DraftComposerPorts());
      binding.updateConnection('link');
      await settleDraft();
      expect(calls.join(',')).assertEqual(DRAFT_GET);
      for (const text of ['kept', 'kept local']) {
        binding.committedText(text);
        binding.resume();
        binding.flush();
        await settleDraft();
      }
      expect(calls.join(',')).assertEqual(DRAFT_GET);
      binding.updateConnection('new-link');
      await settleDraft();
      expect(calls.join(',')).assertEqual(DRAFT_GET + ',' + DRAFT_GET + ',' + DRAFT_MUTATE);
      binding.close();
    });

    it('does not let a deferred read tombstone erase newly committed IME text', 0, async () => {
      const service = new ComposerDraftSync();
      const ports = new DraftComposerPorts();
      let composing = false;
      let clears = 0;
      let text = '';
      let baseRevision: Object | undefined = undefined;
      ports.composing = (): boolean => composing;
      ports.cleared = (): void => { clears++; };
      service.invoke = (_device: string, channel: string, args: Object[]): Promise<Object | undefined> => {
        if (channel === DRAFT_GET) return Promise.resolve(wire('{"sessionKey":"task","revision":2,"clearedAt":100,"draft":null}'));
        const request = args[0] as Record<string, Object>;
        text = request['text'] as string;
        baseRevision = request['baseRevision'];
        return Promise.resolve(wire('{"revision":3,"applied":true,"draft":null}'));
      };
      const binding = service.bind('account', 'host', 'task', (): boolean => true, ports);
      binding.updateConnection('first');
      service.receive('host', wire('{"sessionKey":"task","op":"setText","revision":1,'
        + '"draft":{"sessionKey":"task","text":"old","attachments":[]}}'));
      await settleDraft();
      composing = true;
      binding.updateConnection('second');
      await settleDraft();
      composing = false;
      binding.committedText('选词');
      binding.resume();
      binding.flush();
      await settleDraft();
      expect(clears).assertEqual(0);
      expect(text).assertEqual('选词');
      expect(baseRevision).assertEqual(2);
      binding.close();
    });

    it('retains different names for two files with the same content when one is materialized', 0, () => {
      const first = new ComposerFile();
      first.name = 'one.txt';
      first.ref = new RemoteSerializedAttachment();
      first.ref.sha256 = 'same-content';
      first.ref.path = 'uploaded-one';
      const second = new ComposerFile();
      second.name = 'two.txt';
      second.ref = new RemoteSerializedAttachment();
      second.ref.sha256 = 'same-content';
      second.ref.path = 'uploaded-two';
      const incoming = new DraftAttachment();
      incoming.id = fileDraftId(first);
      incoming.category = 'text';
      incoming.name = first.name;
      incoming.stagedPath = '/host/chat-attachments/drafts/one.txt';
      const tray = mergeDraftTray([], [first, second], [incoming], []);
      expect(tray.files.map((file: ComposerFile): string => file.name).join(',')).assertEqual('one.txt,two.txt');
      expect(tray.files[0].ref?.path).assertEqual(incoming.stagedPath);
      expect(tray.files[1].ref?.path).assertEqual('uploaded-two');
    });

    it('keeps the newest deferred draft over a late hydration or a rejected write', 0, async () => {
      for (const lateRead of [true, false]) {
        const service = new ComposerDraftSync();
        const ports = new DraftComposerPorts();
        const late = new DraftGate<Object | undefined>();
        const requestStarted = new DraftGate<boolean>();
        let composing = false;
        let applied = '';
        ports.composing = (): boolean => composing;
        ports.applyText = (text: string): void => { applied = text; };
        service.invoke = (_device: string, channel: string): Promise<Object | undefined> => {
          if (channel === DRAFT_GET && !lateRead) {
            return Promise.resolve(wire('{"sessionKey":"task","revision":1,"draft":null}'));
          }
          requestStarted.resolve(true);
          return late.promise;
        };
        const binding = service.bind('account', 'host', 'task', (): boolean => true, ports);
        binding.updateConnection('link');
        if (!lateRead) {
          await settleDraft();
          binding.committedText('edited');
          binding.flush();
        }
        await requestStarted.promise;
        composing = true;
        service.receive('host', wire('{"sessionKey":"task","op":"setText","revision":3,'
          + '"draft":{"sessionKey":"task","text":"newest","attachments":[]}}'));
        late.resolve(wire('{"sessionKey":"task","revision":2,"applied":false,'
          + '"draft":{"sessionKey":"task","text":"older","attachments":[]}}'));
        await settleDraft();
        composing = false;
        binding.resume();
        expect(applied).assertEqual('newest');
        binding.close();
      }
    });

    it('restores deferred text together with a newer attachment snapshot', 0, async () => {
      const service = new ComposerDraftSync();
      service.invoke = async (): Promise<Object | undefined> => wire('{"sessionKey":"task","revision":1,"draft":null}');
      const ports = new DraftComposerPorts();
      let composing = true;
      let text = 'old';
      let attachments = '';
      ports.composing = (): boolean => composing;
      ports.text = (): string => text;
      ports.applyText = (value: string): void => { text = value; };
      ports.applyAttachments = (items: DraftAttachment[]): void => {
        attachments = items.map((item: DraftAttachment): string => item.id).join(',');
      };
      const binding = service.bind('account', 'host', 'task', (): boolean => true, ports);
      binding.updateConnection('link');
      await settleDraft();
      service.receive('host', wire('{"sessionKey":"task","op":"setText","revision":2,'
        + '"draft":{"sessionKey":"task","text":"revised","attachments":[]}}'));
      service.receive('host', wire('{"sessionKey":"task","op":"addAttachment","revision":3,'
        + '"draft":{"sessionKey":"task","text":"revised","attachments":[{"id":"file","name":"a.txt",'
        + '"category":"text","size":2,"stagedPath":"/host/a.txt"}]}}'));
      expect(text).assertEqual('old');
      composing = false;
      binding.resume();
      expect(text).assertEqual('revised');
      expect(attachments).assertEqual('file');
      binding.close();
    });

    it('applies a deferred clear before restoring the latest attachment snapshot', 0, async () => {
      const service = new ComposerDraftSync();
      service.invoke = async (): Promise<Object | undefined> => wire('{"sessionKey":"task","revision":1,"draft":null}');
      const ports = new DraftComposerPorts();
      let composing = true;
      let text = 'old draft';
      const local = new ComposerFile();
      local.name = 'local.txt';
      local.status = 'local';
      let files: ComposerFile[] = [local];
      ports.composing = (): boolean => composing;
      ports.text = (): string => text;
      ports.applyText = (value: string): void => { text = value; };
      ports.applyAttachments = (items: DraftAttachment[], previous: string[]): void => {
        files = mergeDraftTray([], files, items, previous).files;
      };
      ports.cleared = (): void => {
        text = '';
        files = [];
      };
      const binding = service.bind('account', 'host', 'task', (): boolean => true, ports);
      binding.updateConnection('link');
      await settleDraft();
      service.receive('host', wire('{"sessionKey":"task","op":"clear","revision":2,"updatedAt":2,"draft":null}'));
      service.receive('host', wire('{"sessionKey":"task","op":"addAttachment","revision":3,'
        + '"draft":{"sessionKey":"task","text":"","attachments":[{"id":"new","name":"new.txt",'
        + '"category":"text","size":2,"stagedPath":"/host/new.txt"}]}}'));
      expect(text).assertEqual('old draft');
      expect(files[0].name).assertEqual('local.txt');
      composing = false;
      binding.resume();
      expect(text).assertEqual('');
      expect(files.map((file: ComposerFile): string => file.name).join(',')).assertEqual('new.txt');
      binding.close();
    });

    it('hydrates the newest deferred attachment snapshot when the initial read returns an older draft', 0, async () => {
      const service = new ComposerDraftSync();
      const response = new DraftGate<Object | undefined>();
      const requested = new DraftGate<boolean>();
      const ports = new DraftComposerPorts();
      let paused = false;
      let text = 'old';
      let files = '';
      const calls: string[] = [];
      ports.paused = (): boolean => paused;
      ports.text = (): string => text;
      ports.applyText = (value: string): void => { text = value; };
      ports.applyAttachments = (items: DraftAttachment[]): void => {
        files = items.map((item: DraftAttachment): string => item.id).join(',');
      };
      service.invoke = (_device: string, channel: string): Promise<Object | undefined> => {
        calls.push(channel);
        requested.resolve(true);
        return response.promise;
      };
      const binding = service.bind('account', 'host', 'task', (): boolean => true, ports);
      binding.updateConnection('link');
      await requested.promise;
      paused = true;
      service.receive('host', wire('{"sessionKey":"task","op":"addAttachment","revision":3,'
        + '"draft":{"sessionKey":"task","text":"newest","attachments":[{"id":"new","name":"new.txt",'
        + '"category":"text","size":2,"stagedPath":"/host/new.txt"}]}}'));
      response.resolve(wire('{"sessionKey":"task","revision":2,'
        + '"draft":{"sessionKey":"task","text":"outdated","attachments":[]}}'));
      await settleDraft();
      expect(text).assertEqual('old');
      paused = false;
      binding.resume();
      await settleDraft();
      expect(text).assertEqual('newest');
      expect(files).assertEqual('new');
      expect(calls.join(',')).assertEqual(DRAFT_GET);
      binding.close();
    });

    it('applies an older read tombstone before the latest deferred attachment snapshot', 0, async () => {
      const service = new ComposerDraftSync();
      const cached = service.bind('account', 'host', 'task', (): boolean => true, new DraftComposerPorts());
      cached.updateConnection('before-disconnect');
      service.receive('host', wire('{"sessionKey":"task","op":"setText","revision":1,'
        + '"draft":{"sessionKey":"task","text":"A","attachments":[]}}'));
      cached.close();

      const response = new DraftGate<Object | undefined>();
      const requested = new DraftGate<boolean>();
      const ports = new DraftComposerPorts();
      let paused = false;
      let text = '';
      const local = new ComposerFile();
      local.name = 'local.txt';
      local.status = 'local';
      let files: ComposerFile[] = [local];
      const calls: string[] = [];
      ports.paused = (): boolean => paused;
      ports.text = (): string => text;
      ports.applyText = (value: string): void => { text = value; };
      ports.applyAttachments = (items: DraftAttachment[], previous: string[]): void => {
        files = mergeDraftTray([], files, items, previous).files;
      };
      ports.cleared = (): void => {
        text = '';
        files = [];
      };
      service.invoke = (_device: string, channel: string): Promise<Object | undefined> => {
        calls.push(channel);
        requested.resolve(true);
        return response.promise;
      };
      const binding = service.bind('account', 'host', 'task', (): boolean => true, ports);
      binding.updateConnection('after-reconnect');
      await requested.promise;
      paused = true;
      service.receive('host', wire('{"sessionKey":"task","op":"addAttachment","revision":3,'
        + '"draft":{"sessionKey":"task","text":"","attachments":[{"id":"new","name":"new.txt",'
        + '"category":"text","size":2,"stagedPath":"/host/new.txt"}]}}'));
      response.resolve(wire('{"sessionKey":"task","revision":2,"clearedAt":100,"draft":null}'));
      await settleDraft();
      expect(text).assertEqual('A');
      paused = false;
      binding.resume();
      await settleDraft();
      expect(text).assertEqual('');
      expect(files.map((file: ComposerFile): string => file.name).join(',')).assertEqual('new.txt');
      expect(calls.join(',')).assertEqual(DRAFT_GET);
      binding.close();
    });

    it('keeps a valid initial read received during editing and resumes without a second read', 0, async () => {
      const service = new ComposerDraftSync();
      const response = new DraftGate<Object | undefined>();
      const requested = new DraftGate<boolean>();
      const ports = new DraftComposerPorts();
      let paused = false;
      let text = '';
      const calls: string[] = [];
      ports.paused = (): boolean => paused;
      ports.applyText = (value: string): void => { text = value; };
      service.invoke = (_device: string, channel: string): Promise<Object | undefined> => {
        calls.push(channel);
        if (channel !== DRAFT_GET) return Promise.resolve(wire('{"revision":2,"applied":true}'));
        requested.resolve(true);
        return response.promise;
      };
      const binding = service.bind('account', 'host', 'task', (): boolean => true, ports);
      binding.updateConnection('link');
      await requested.promise;
      paused = true;
      response.resolve(wire('{"sessionKey":"task","revision":1,'
        + '"draft":{"sessionKey":"task","text":"remote","attachments":[]}}'));
      await settleDraft();
      expect(text).assertEqual('');
      paused = false;
      binding.resume();
      expect(text).assertEqual('remote');
      binding.committedText('new local');
      binding.flush();
      await settleDraft();
      expect(calls.join(',')).assertEqual(DRAFT_GET + ',' + DRAFT_MUTATE);
      binding.close();
    });

    it('uses a host materialized path for sending without discarding local-only files', 0, () => {
      const local = new ComposerFile();
      local.name = 'large.txt';
      local.status = 'local';
      const old = new ComposerFile();
      old.draftId = 'old';
      const incoming = new DraftAttachment();
      incoming.id = 'new';
      incoming.category = 'text';
      incoming.name = 'on-host.txt';
      incoming.stagedPath = '/host/chat-attachments/drafts/on-host.txt';
      const next = mergeDraftTray([], [old, local], [incoming], ['old']);
      expect(next.files.length).assertEqual(2);
      expect(next.files[0].ref?.path).assertEqual(incoming.stagedPath);
      expect(next.files[0].status).assertEqual('ready');
      expect(next.files[1]).assertEqual(local);
    });
  });
}
