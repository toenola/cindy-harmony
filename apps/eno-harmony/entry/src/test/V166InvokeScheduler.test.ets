import { describe, expect, it } from '@ohos/hypium';
import { DlError } from '../main/ets/core/device-link/DlProtocol';
import { InvokeScheduler } from '../main/ets/core/device-link/InvokeScheduler';

export default function v166InvokeSchedulerTests(): void {
  describe('V166InvokeScheduler', () => {
    it('admits a different task latest page at capacity and keeps the last slot interactive', 0, async () => {
      const scheduler = new InvokeScheduler();
      let release: () => void = (): void => {};
      const gate = new Promise<void>((resolve) => { release = resolve; });
      const active: Promise<void>[] = [];
      for (let i = 0; i < 11; i++) active.push(scheduler.run<void>('peer', false, 30_000, () => gate));
      active.push(scheduler.run<void>('peer', false, 30_000, () => gate, false, undefined, 'local-db:messages:view', ['old']));
      const older: Record<string, Object> = { 'before': 'cursor' };
      const started: string[] = [];
      const read = (task: string, args: Object[]): Promise<void> => scheduler.run<void>('peer', false, 30_000,
        (): Promise<void> => { started.push(task); return gate; }, false, undefined, 'local-db:messages:view', args);
      const pending = [read('older', ['old', older]), read('same', ['old']), read('current', ['current'])];
      const interactive = scheduler.run<void>('peer', false, 30_000, (): Promise<void> => {
        started.push('interactive');
        return gate;
      }, true);
      expect(started.join(',')).assertEqual('current,interactive');
      const cancelled = pending.map((job: Promise<void>): Promise<void> => job.catch(() => undefined));
      scheduler.clear(new DlError('CANCELLED', 'test complete'));
      release();
      await Promise.all(active.concat(cancelled, [interactive]));
    });

    it('reserves capacity for one task detail after 250 ms', 0, async () => {
      let nowMs = 1;
      const scheduler = new InvokeScheduler((): number => nowMs);
      let release: () => void = (): void => {};
      const gate = new Promise<void>((resolve) => { release = resolve; });
      const active: Promise<void>[] = [];
      for (let i = 0; i < 12; i++) active.push(scheduler.run<void>('peer', false, 30_000, () => gate));
      const started: string[] = [];
      const detail = (name: string): Promise<void> => scheduler.run<void>('peer', false, 30_000,
        (): Promise<void> => { started.push(name); return gate; }, false, undefined, 'local-db:sessions:get', [name]);
      const first = detail('detail');
      expect(started.length).assertEqual(0);
      nowMs += 250;
      const second = detail('next');
      expect(started.join(',')).assertEqual('detail');
      const cancelled = second.catch(() => undefined);
      scheduler.clear(new DlError('CANCELLED', 'test complete'));
      release();
      await Promise.all(active.concat([first, cancelled]));
    });
  });
}
