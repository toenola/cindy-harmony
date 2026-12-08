import { describe, expect, it } from '@ohos/hypium';
import { workerSheetMaxHeight, workerSheetTarget } from '../main/ets/core/tasks/WorkerSheetLayout';

export default function workerSheetLayoutTests(): void {
  describe('workerSheetLayout', (): void => {
    it('caps the sheet by the window and by the available pane when the keyboard reduces it', 0, (): void => {
      expect(workerSheetMaxHeight(870, 900)).assertEqual(600);
      expect(workerSheetMaxHeight(413, 900)).assertEqual(413);
      expect(workerSheetMaxHeight(0, 900)).assertEqual(0);
    });

    it('uses the originating pane only when the Lead is eligible', 0, (): void => {
      expect(workerSheetTarget(true, true)).assertEqual('worker');
      expect(workerSheetTarget(false, true)).assertEqual('lead');
      expect(workerSheetTarget(true, false)).assertEqual('');
    });
  });
}
