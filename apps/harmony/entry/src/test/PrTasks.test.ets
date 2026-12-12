import { describe, expect, it } from '@ohos/hypium';
import { createGhostCardTaskAutoArchive, links, readPulls } from '../main/ets/core/tasks/prTasks';

export default function prTasksTests(): void {
  describe('PrTasks', (): void => {
    it('constructs safe PR and MR links and separates removed and historical rows', 0, (): void => {
      const result = links(JSON.parse('[{"id":"1","owner":"team","repo":"a","prNumber":4,"associationSource":"legacy"},{"id":"2","provider":"gitlab","host":"gitlab.com","owner":"o/sub","repo":"b","prNumber":2,"removedAt":5}]'));
      expect(result[0].url).assertEqual('https://github.com/team/a/pull/4');
      expect(result[0].group).assertEqual('legacy');
      expect(result[1].url).assertEqual('https://gitlab.com/o/sub/b/-/merge_requests/2');
      expect(result[1].group).assertEqual('removed');
      const bad = links(JSON.parse('[{"owner":"team","repo":"a","provider":"gitlab","host":"evil.org@bad","prNumber":4}]'));
      expect(bad[0].url).assertEqual('');
    });
    it('orders explicit pins before recency, caps home reads and retains successful status on failure', 0, async (): Promise<void> => {
      const refs: Object[] = [];
      for (let i = 1; i <= 12; i++) {
        const ref: Record<string, Object> = { 'id': String(i), 'owner': 'org', 'repo': 'a', 'prNumber': i, 'pinned': i === 1, 'lastSeenAt': i };
        refs.push(ref);
      }
      let failed = false;
      const invoke = async (device: string, channel: string, args: Object[]): Promise<Object> => {
        if (channel.endsWith('list')) return refs;
        if (failed) throw new Error('offline');
        return JSON.parse('[{"ok":true,"owner":"org","repo":"a","prNumber":1,"status":"open","checks":{"failed":1}}]');
      };
      const home = await readPulls('pc', 's', false, [], invoke);
      expect(home.length).assertEqual(3);
      expect(home[0].kind).assertEqual('failed');
      expect(home[0].attention).assertTrue();
      failed = true;
      const detail = await readPulls('pc', 's', true, home, invoke);
      expect(detail.length).assertEqual(10);
      expect(detail[0].kind).assertEqual('failed');
    });
    it('keeps a second view active and cancels after user continuation', 0, (): void => {
      const machine = createGhostCardTaskAutoArchive();
      const leave = machine.enable('s');
      const leaveOther = machine.enable('s');
      machine.noteUserMessage('s', 'm1');
      machine.setArmed('s', 'card', true, true);
      leave();
      expect(machine.getState('s')).assertEqual('pending');
      machine.noteUserMessage('s', 'm2');
      expect(machine.getState('s')).assertEqual('cancelled');
      leaveOther();
      expect(machine.getState('s')).assertEqual('inactive');
    });
  });
}
