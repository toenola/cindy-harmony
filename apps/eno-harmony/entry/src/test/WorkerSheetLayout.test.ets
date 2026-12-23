import { describe, expect, it } from '@ohos/hypium';
import { workerSheetTarget } from '../main/ets/core/tasks/WorkerSheetLayout';

export default function workerSheetLayoutTests(): void {
  describe('workerSheetLayout', (): void => {
    it('uses the originating pane only when the Lead is eligible', 0, (): void => {
      expect(workerSheetTarget(true, true)).assertEqual('worker');
      expect(workerSheetTarget(false, true)).assertEqual('lead');
      expect(workerSheetTarget(true, false)).assertEqual('');
    });
  });
}
