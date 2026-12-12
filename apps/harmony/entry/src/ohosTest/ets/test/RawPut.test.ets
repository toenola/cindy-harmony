import { abilityDelegatorRegistry } from '@kit.TestKit';
import { describe, expect, it } from '@ohos/hypium';
import { BackgroundUpload } from '../../../main/ets/core/attachments/BackgroundUpload';

export default function rawPutTest(): void {
  describe('RawPut', () => {
    it('agent_cache_file_is_exact_oss_put', 0, async () => {
      BackgroundUpload.context = abilityDelegatorRegistry.getAbilityDelegator().getAppContext().getApplicationContext();
      const bytes = new Uint8Array(65537);
      for (let i = 0; i < bytes.length; i++) bytes[i] = i % 256;
      const headers: Record<string, string> = { 'Content-Type': 'image/png', 'x-oss-object-acl': 'private' };
      const status = await BackgroundUpload.put('composer-probe-1', 'http://127.0.0.1:18326/upload',
        headers, bytes.buffer as ArrayBuffer, 'probe', 'probe', (): void => {});
      expect(status).assertEqual(200);
    });
  });
}
