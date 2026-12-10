import { describe, expect, it } from '@ohos/hypium';
import { CompanionMemoryController, CompanionMemoryDetail, CompanionMemoryState } from '../main/ets/core/tasks/CompanionMemory';
import { readObj, readStr } from '../main/ets/core/tasks/TaskModels';

class MemoryHost {
  revision: string = 'one';
  title: string = 'Title';
  body: string = 'Text';
  query: string = '';
  actions: string[] = [];
  input: Record<string, Object> = {};
  online: boolean = true;
  discard: boolean = false;
  failSave: boolean = false;
  state: CompanionMemoryState = new CompanionMemoryState();
  memory: CompanionMemoryController = new CompanionMemoryController(this.state,
    async (_device, channel, request): Promise<Object> => this.call(channel, request), 'pc', 'teammates', 'bot', 'saved',
    'en', (): boolean => this.online, async (): Promise<boolean> => this.discard, (): void => {});

  call(channel: string, request: Record<string, Object>): Object {
    if (channel === 'maker:remote-resources:invoke') {
      const action = readStr(request, 'actionId');
      expect(readStr(readObj(request, 'resourceRef'), 'id')).assertEqual('entry');
      this.actions.push(action);
      this.input = readObj(request, 'input');
      if (action === 'entry') {
        if (this.failSave) throw new Error('write failed');
        this.title = readStr(this.input, 'title') || this.title;
        this.body = readStr(this.input, 'body') || this.body;
        this.revision = 'updated';
      }
      return JSON.parse('{"effects":[{"kind":"toast","message":"Confirmed"}]}') as Object;
    }
    const id = readStr(readObj(request, 'ref'), 'id');
    if (id === 'saved') {
      this.query = readStr(request, 'query');
      return JSON.parse('{"ref":{"collectionId":"teammates","kind":"bot","id":"saved"},"display":{"title":"Saved"},'
        + '"revision":"active","blocks":[{"id":"search","primitive":"search","fallbackMarkdown":"",'
        + '"data":{"placeholder":"Search"}},{"id":"mine","primitive":"list","fallbackMarkdown":"",'
        + '"data":{"count":1,"entries":[{"id":"entry","resourceId":"entry","title":"Title"}]}}]}') as Object;
    }
    const raw = JSON.parse('{"ref":{"collectionId":"teammates","kind":"bot","id":"entry"},"display":{"title":"Title"},'
      + '"actions":[{"id":"entry","label":"Edit","fields":[{"id":"title","label":"Title","kind":"text"},'
      + '{"id":"body","label":"Content","kind":"multiline"}]},{"id":"remove","label":"Delete"}],'
      + '"blocks":[{"id":"remove","primitive":"action","fallbackMarkdown":"","data":{"actionId":"remove"}}]}') as Record<string, Object>;
    const values: Record<string, Object> = {};
    values['title'] = this.title; values['body'] = this.body;
    const data: Record<string, Object> = {}; data['actionId'] = 'entry'; data['values'] = values;
    const entry: Record<string, Object> = {};
    entry['id'] = 'entry'; entry['primitive'] = 'form'; entry['fallbackMarkdown'] = ''; entry['data'] = data;
    (raw['blocks'] as Object[]).push(entry);
    raw['revision'] = this.revision;
    return raw;
  }
}

export default function companionMemoryTests(): void {
  describe('CompanionMemory', (): void => {
    it('sends a trimmed search only on the list resource and consumes parsed entries', 0, async (): Promise<void> => {
      const host = new MemoryHost();
      host.memory.setQuery('  Title ');
      try {
        await host.memory.loadList();
        expect(host.query).assertEqual('Title');
        expect(host.state.list?.panels[1].entries[0].resourceId).assertEqual('entry');
      } finally {
        host.memory.dispose();
      }
    });

    it('flushes normalized changed fields only and adopts the saved revision', 0, async (): Promise<void> => {
      const host = new MemoryHost();
      await host.memory.open('entry');
      host.memory.edit();
      host.memory.change(' Title ', ' new body ');
      expect(await host.memory.flush()).assertTrue();
      expect(Object.keys(host.input).join()).assertEqual('body');
      expect(readStr(host.input, 'body')).assertEqual('new body');
      expect(host.memory.dirty).assertFalse();
      expect(host.state.detail?.data.revision).assertEqual('updated');
    });

    it('preserves a draft on failure and asks before backing out', 0, async (): Promise<void> => {
      const host = new MemoryHost();
      await host.memory.open('entry');
      host.memory.edit();
      host.memory.change('Title', 'Keep this');
      host.failSave = true;
      expect(await host.memory.back()).assertTrue();
      expect(host.state.saveState).assertEqual('error');
      expect(host.state.view).assertEqual('edit');
      expect(host.state.body).assertEqual('Keep this');
      host.discard = true;
      expect(await host.memory.back()).assertTrue();
      expect(host.state.view).assertEqual('detail');
    });

    it('never writes through an unseen revision and can adopt cached latest offline', 0, async (): Promise<void> => {
      const host = new MemoryHost();
      await host.memory.open('entry');
      host.memory.edit();
      host.memory.change('Title', 'Mine');
      host.revision = 'new'; host.body = 'Latest';
      expect(await host.memory.save()).assertFalse();
      expect(host.state.saveState).assertEqual('conflict');
      expect(host.actions.length).assertEqual(0);
      host.online = false;
      host.memory.useLatest();
      expect(host.state.body).assertEqual('Latest');
      expect(host.memory.dirty).assertFalse();
    });

    it('checks again after keep mine and only writes against the displayed newer version', 0, async (): Promise<void> => {
      const host = new MemoryHost();
      await host.memory.open('entry');
      host.memory.edit();
      host.memory.change('Title', 'Mine');
      host.revision = 'new'; host.body = 'Latest';
      await host.memory.save();
      host.revision = 'newer'; host.body = 'Again';
      await host.memory.keepMine();
      expect(host.state.latest?.body).assertEqual('Again');
      expect(host.actions.length).assertEqual(0);
      await host.memory.keepMine();
      expect(host.body).assertEqual('Mine');
      expect(host.actions.join()).assertEqual('entry');
    });

    it('requires fresh delete confirmation if the memory changed and refreshes the list on deletion', 0, async (): Promise<void> => {
      const host = new MemoryHost();
      await host.memory.open('entry');
      host.revision = 'new';
      await host.memory.remove(host.state.detail as CompanionMemoryDetail);
      expect(host.state.changed).assertTrue();
      expect(host.actions.length).assertEqual(0);
      await host.memory.remove(host.state.detail as CompanionMemoryDetail);
      expect(host.actions.join()).assertEqual('remove');
      expect(Object.keys(host.input).length).assertEqual(0);
      expect(host.state.view).assertEqual('list');
      expect(host.state.receipt).assertEqual('Confirmed');
    });
  });
}
