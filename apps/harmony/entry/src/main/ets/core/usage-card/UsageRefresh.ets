import { bundleManager } from '@kit.AbilityKit';
import { workScheduler } from '@kit.BackgroundTasksKit';
import { DlClient } from '../device-link/DlClient';
import { PresenceSnapshot } from '../device-link/DlProtocol';
import { readUsageDashboard, usageCandidates } from '../usage/UsageDashboard';
import { UsageCardStore } from './UsageCardStore';

const WORK_ID = 1606;

export async function scheduleUsageRefresh(store: UsageCardStore): Promise<void> {
  const works = await workScheduler.obtainAllWorks();
  const work = works.find((row: workScheduler.WorkInfo): boolean => row.workId === WORK_ID);
  const state = store.refreshTargets();
  if (!state.owner || !state.instances.length) {
    if (work) workScheduler.stopWork(work, true);
  } else if (!work) {
    const bundleName = bundleManager.getBundleInfoForSelfSync(bundleManager.BundleFlag.GET_BUNDLE_INFO_DEFAULT).name;
    workScheduler.startWork({ workId: WORK_ID, bundleName: bundleName, abilityName: 'UsageWorkSchedulerExtensionAbility',
      networkType: workScheduler.NetworkType.NETWORK_TYPE_ANY, isRepeat: true, repeatCycleTime: 20 * 60 * 1000 });
  }
}

export async function refreshUsageCards(store: UsageCardStore, client: DlClient, devices: PresenceSnapshot[],
  owner: string, generation: number, current: () => boolean,
  open?: (device: string) => Promise<void>): Promise<void> {
  const state = store.refreshTargets();
  if (!owner || state.owner !== owner || state.generation !== generation) return;
  const pinned = new Set<string>();
  let automatic = false;
  for (const card of state.instances) {
    if (card.deviceId) pinned.add(card.deviceId);
    else automatic = true;
  }
  const candidates = usageCandidates(devices, state.autoDeviceId);
  let tooOld = 0;
  for (const row of candidates) {
    if (!current()) return;
    const id = row.deviceId;
    if (!automatic && !pinned.has(id)) continue;
    if (open) {
      try { await open(id); } catch (_) { continue; }
    }
    const result = await readUsageDashboard(client, [row], id, current, id);
    if (!current()) return;
    if (result.snapshot) {
      await store.sync(owner, generation, result.snapshot, id, result.deviceName, automatic ? 'all' : 'pinned');
      automatic = false;
    } else if (result.issue === 'unsupported') {
      tooOld++;
      if (pinned.has(id)) await store.markPinnedUnsupported(owner, generation, id);
    }
  }
  if (current() && automatic && tooOld && tooOld === candidates.length) {
    await store.markAutomaticUnsupported(owner, generation, candidates[0].deviceId);
  }
}
