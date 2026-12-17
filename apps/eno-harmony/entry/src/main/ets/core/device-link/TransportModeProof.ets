/**
 * Signed statement of this device's Agent-Net mode on a Device Link link-open, as Mobile's
 * mobileAgentNetTransportProof: a computer with Agent-Net on drops link-opens from devices in its signed
 * directory without it, and "on" over the relay moves its replies to the encrypted connection.
 * The payload is packages/agent-net-protocol transportModePayload; the proof has exactly these seven fields.
 */
export function transportModePayload(deviceId: string, to: string, requestId: string, enabled: boolean, at: number): string {
  return JSON.stringify(['cindy-agent-net/transport-mode/2', 2, deviceId, to, requestId, enabled, at]);
}

export function transportModeProof(deviceId: string, to: string, requestId: string, enabled: boolean, at: number,
  sign: (payload: string) => string): Record<string, Object> {
  const signature = sign(transportModePayload(deviceId, to, requestId, enabled, at));
  const proof: Record<string, Object> = {
    'v': 2, 'deviceId': deviceId, 'to': to, 'requestId': requestId, 'enabled': enabled, 'at': at, 'signature': signature,
  };
  return proof;
}
