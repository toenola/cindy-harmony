/** Dedupe queue reconciliation by the device's effective state and the current link generation. */
export function queuePresenceTransition(states: Map<string, string>, peer: string,
  online: boolean, enabled: boolean | undefined, generation: number): boolean {
  const key = JSON.stringify([online, enabled, generation]);
  if (states.get(peer) === key) return false;
  states.set(peer, key);
  return true;
}

/** The authoritative device snapshot can invalidate a queue without a presence frame. */
export function pruneQueuePresence(states: Map<string, string>, availableDevices: Set<string>): void {
  states.forEach((_state: string, deviceId: string): void => {
    if (!availableDevices.has(deviceId)) states.delete(deviceId);
  });
}
