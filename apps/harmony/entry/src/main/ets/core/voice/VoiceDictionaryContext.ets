import { AppServices } from '../AppServices';
import { DlInvokeOptions } from '../device-link/DlClient';
import { buildVoiceDictionaryEntryViews, VoiceDictionarySnapshot } from '../messages/VoiceDictionaryStore';
import { RelayRoute } from '../device-link/RelayRoute';
import { PresenceSnapshot } from '../device-link/DlProtocol';
import { VoiceAlias, VoiceAliasHint, VoiceContextWithAliases } from './VoiceRefinement';
import { VoiceDictionaryLearningTracker, VoiceLearningEvidence } from './VoiceDictionaryLearning';
import { voiceDiagnostic, VoiceDiagnosticEvent } from './VoiceDiagnostics';
import { getVoiceHistoryStore } from './VoiceHistoryStore';

const dictionaryAttempts = new Map<string, number>();

function fetchMissingVoiceDictionary(services: AppServices, scope: string, host: string,
  current: () => boolean): void {
  const key = JSON.stringify([scope, host]);
  const now = Date.now();
  if (now - (dictionaryAttempts.get(key) ?? 0) < 30000) return;
  dictionaryAttempts.set(key, now);
  if (dictionaryAttempts.size > 32) {
    const first = dictionaryAttempts.keys().next();
    if (!first.done) dictionaryAttempts.delete(first.value);
  }
  void services.fetchVoiceDictionary(host, current).catch((): void => {});
}

function historyOwner(services: AppServices): string {
  const owner = services.usageCardOwner;
  return owner ? JSON.stringify([owner, RelayRoute.instance.cacheScope(services.auth.cacheAccountId)]) : '';
}

export function voiceDictionaryTerms(snapshot: VoiceDictionarySnapshot | undefined): string[] {
  return snapshot === undefined ? [] : buildVoiceDictionaryEntryViews([snapshot])
    .map((entry): string => entry.text);
}

function ownsHost(services: AppServices, host: string): boolean {
  return !!host && !services.isSharedTaskPeer(host) && services.tasks.deviceList.some((device: PresenceSnapshot): boolean =>
    device.deviceId === host && device.remoteControlEnabled);
}

export async function loadVoiceContext(host: string, before: string, after: string, current: () => boolean): Promise<VoiceContextWithAliases> {
  const services = AppServices.instance;
  const scope = services.moduleScope;
  const owner = historyOwner(services);
  const context: VoiceContextWithAliases = { dictionary: [], history: [], beforeCursor: before, afterCursor: after };
  if (!scope || !current() || !ownsHost(services, host)) return context;
  const active = (): boolean => current() && scope === services.moduleScope && ownsHost(services, host);
  await services.voiceDictionary.hydrate(host).catch((): void => {});
  if (!active()) return context;
  const snapshot = services.voiceDictionary.snapshot(host);
  context.dictionary = voiceDictionaryTerms(snapshot);
  context.asrEntries = snapshot?.entries;
  context.dictionaryAliasHints = snapshot?.entries
    .map((entry): VoiceAliasHint => ({ term: entry.text, frequency: entry.frequency,
      aliases: entry.aliases.map((alias): VoiceAlias => ({ text: alias.text, count: alias.count })) }));
  context.history = getVoiceHistoryStore().read(owner, host);
  // Reuse the current host snapshot; obtain a missing snapshot without delaying ASR.
  if (!services.voiceDictionary.snapshot(host)) fetchMissingVoiceDictionary(services, scope, host, active);
  return context;
}

export function createVoiceLearningTracker(host: string, current: () => boolean): VoiceDictionaryLearningTracker {
  const services = AppServices.instance;
  const scope = services.moduleScope;
  return new VoiceDictionaryLearningTracker(async (request: VoiceLearningEvidence): Promise<void> => {
    const active = (): boolean => !!scope && scope === services.moduleScope && current() && ownsHost(services, host);
    if (!active()) return;
    try {
      await services.openLink(host);
      if (!active()) return;
      const options = new DlInvokeOptions();
      options.channel = 'device-link:voice:dictionary-learning';
      options.args = [request];
      options.preSend = (): void => { if (!active()) throw new Error('VOICE_OWNER_CHANGED'); };
      await services.client.invoke(host, options);
    } catch (_) { voiceDiagnostic(VoiceDiagnosticEvent.DictionaryLearningFailed); }
  });
}

export function recordVoiceHistory(host: string, text: string, current: () => boolean): Promise<void> {
  const services = AppServices.instance;
  const scope = services.moduleScope;
  const owner = historyOwner(services);
  return getVoiceHistoryStore().record(owner, host, text,
    (): boolean => !!scope && scope === services.moduleScope && current() && ownsHost(services, host));
}

export function replaceVoiceHistory(host: string, from: string, to: string, current: () => boolean): Promise<void> {
  const services = AppServices.instance;
  const scope = services.moduleScope;
  return getVoiceHistoryStore().replaceLatest(historyOwner(services), host, from, to,
    (): boolean => !!scope && services.moduleScope === scope && current() && ownsHost(services, host));
}
