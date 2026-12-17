import { bundleManager } from '@kit.AbilityKit';
import { workScheduler } from '@kit.BackgroundTasksKit';
import { DlClient } from '../device-link/DlClient';
import { PresenceSnapshot } from '../device-link/DlProtocol';
import { readAllComputersUsage, UsageComputerState } from '../usage/AllComputersUsage';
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
  if (!state.instances.length) return;
  const started = store.beginRead(devices.map((device: PresenceSnapshot): string => device.deviceId));
  let changed = false;
  await readAllComputersUsage(client, devices, '', current, (id: string, result: UsageComputerState): void => {
    const results = new Map<string, UsageComputerState>(); results.set(id, result);
    store.cacheComputers(owner, generation, results, started); changed = true;
  }, open);
  if (current() && changed) await store.publishAll();
}
