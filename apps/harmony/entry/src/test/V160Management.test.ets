import { describe, it, expect } from '@ohos/hypium';
import { computer, updatable, giftCardCodeFromInput, giftCardFailureForError, machine, owner, pluginSession,
  checkUpdates, updateEntry, MarketItem, RemoteOptions } from '../main/ets/core/management/portable';
import { retryDeadline } from '../main/ets/network/HarmonyHttp';
import { decodeLogin } from '../main/ets/core/auth/QrLogin';

class Host {
  deviceId: string = 'host';
  online: boolean = true;
  platform: string = 'darwin';
  remoteControlEnabled: boolean = true;
  appVersion: string = '1.5.2';
  isSelf: boolean = false;
}

export default function v160Management(): void {
  describe('V160Management', () => {
    it('rejectsInvalidQrAndHonorsServerClock', 0, () => {
      expect(decodeLogin('https://cindy.cn/app/login?cindy_login=!!!') === null).assertTrue();
      expect(retryDeadline({ 'retry-after': '4' }, 1000)).assertEqual(5000);
      expect(retryDeadline({ 'retry-after': 'Wed, 21 Oct 2015 07:28:05 GMT',
        'date': 'Wed, 21 Oct 2015 07:28:00 GMT' }, 1000)).assertEqual(6000);
    });
    it('normalizesGiftLinkAndRejectsInvalidCodes', 0, () => {
      expect(giftCardCodeFromInput('cindy://gift/COIL-1234-5678-9ABC')).assertEqual('C011123456789ABC');
      expect(giftCardCodeFromInput('C123') === null).assertTrue();
      expect(giftCardFailureForError('GIFT_CARD_ALREADY_CLAIMED', 409)).assertEqual('ALREADY_CLAIMED');
      expect(giftCardFailureForError('GIFT_CARD_EXPIRED', 410)).assertEqual('EXPIRED');
    });
    it('filtersMobileSelfOfflineRevokedAndDevelopmentUpdates', 0, () => {
      const row = new Host();
      expect(updatable(row)).assertTrue();
      row.online = false;
      expect(updatable(row)).assertFalse();
      row.online = true;
      row.remoteControlEnabled = false;
      expect(updatable(row)).assertFalse();
      row.remoteControlEnabled = true;
      row.appVersion = '1.5.2-dev.3';
      expect(updatable(row)).assertFalse();
      row.isSelf = true;
      expect(computer(row)).assertFalse();
      row.isSelf = false;
      row.platform = 'ios';
      expect(computer(row)).assertFalse();
    });
    it('onlyComputersAreListedAndProbedAmongMixedPlatforms', 0, async () => {
      owner('mixed');
      const rows = ['harmonyos', 'harmony', 'ios', 'android', 'darwin', 'win32', 'linux'].map((platform: string): Host => {
        const row = new Host(); row.platform = platform; row.deviceId = platform; return row;
      });
      const expected = 'darwin,linux,win32';
      expect(rows.filter(computer).map((row: Host): string => row.deviceId).sort().join(',')).assertEqual(expected);
      expect(rows.filter(updatable).map((row: Host): string => row.deviceId).sort().join(',')).assertEqual(expected);
      const calls: string[] = [];
      await checkUpdates(async (id: string): Promise<Object> => {
        calls.push(id);
        return JSON.parse('{"version":1,"state":"available","currentVersion":"1.5.2","targetVersion":"1.6.0"}') as Object;
      }, rows, true, () => true);
      expect(calls.sort().join(',')).assertEqual(expected);
    });
    it('machineManualRefreshDoesNotDisguiseFailure', 0, async () => {
      owner('a');
      const read = async (): Promise<Object> => JSON.parse('{"capturedAt":"now","cpu":{"logicalCores":2},"memory":{"totalBytes":999}}') as Object;
      const fail = async (): Promise<Object> => { throw new Error('offline'); };
      expect((await machine(read, 'host', false)).kind).assertEqual('ready');
      expect((await machine(fail, 'host', false)).kind).assertEqual('ready');
      expect((await machine(fail, 'host', true)).kind).assertEqual('unavailable');
    });
    it('ownerChangeClearsUpdateTargets', 0, async () => {
      owner('one');
      await checkUpdates(async (id: string, channel: string): Promise<Object> => {
        expect(channel).assertEqual('device-link:peer-app-update:v1');
        return JSON.parse('{"version":1,"state":"available","currentVersion":"1.5.2","targetVersion":"1.6.0"}') as Object;
      }, [new Host()], true, () => true);
      expect(updateEntry('host').targetVersion).assertEqual('1.6.0');
      owner('two');
      expect(updateEntry('host').kind).assertEqual('');
    });
    it('changedReleaseCannotBeginInstall', 0, async () => {
      const raw = '{"pluginId":"p","ghostId":"g","releaseId":"b","name":"demo","version":"1","description":null,"author":null,"organizationId":null,"scope":"public","defaultInstall":false,"publishedAt":"now","installState":"not-installed","enabled":null,"sourceType":"server","sourceMarketName":null,"icon":null,"manifest":{"schemaVersion":3,"id":"g","name":"demo","version":"1"}}';
      let writes = 0;
      const session = pluginSession('host', async (id: string, channel: string, args: Object[], opts?: RemoteOptions): Promise<Object> => {
        opts?.preSend?.();
        if (JSON.stringify(args).includes('management:begin')) writes++;
        return JSON.parse('{"result":' + raw + '}') as Object;
      }, () => true, () => 'sample', () => {}, (key: string): string => key);
      let error = '';
      try { await session.select(JSON.parse(raw.replace('"releaseId":"b"', '"releaseId":"a"')) as MarketItem); }
      catch (e) { error = (e as Error).message; }
      expect(error).assertEqual('PLUGIN_INSTALL_CHANGED');
      expect(writes).assertEqual(0);
      session.dispose();
    });
  });
}
