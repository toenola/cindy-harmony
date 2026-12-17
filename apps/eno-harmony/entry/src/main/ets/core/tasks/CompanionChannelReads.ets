import { invokeErrorCode } from '../device-link/InvokeError';
import { readObj, readStr, recordOrEmpty } from './TaskModels';

export const COMPANION_CHANNEL_INVOKE = 'maker:remote-resources:invoke';
export const COMPANION_CHANNEL_LIST = 'channels.im.list';
export const COMPANION_CHANNEL_LANES = 'channels.im.listLanes';

export class CompanionChannelConnection {
  id: string = '';
  channel: string = '';
  service: string = '';
  username: string = '';
}

export class CompanionChannelLane {
  sessionId: string = '';
  name: string = '';
}

export function companionChannelRequest(op: string, botId?: string, connectionId?: string): Object[] {
  const client: Record<string, Object> = {};
  client['protocolVersion'] = 1;
  client['primitives'] = new Array<string>();
  const input: Record<string, Object> = {};
  input['v'] = 1;
  input['op'] = op;
  const request: Record<string, Object> = {};
  request['client'] = client;
  request['collectionId'] = 'teammates';
  request['actionId'] = 'management:settings';
  request['input'] = input;
  if (botId) {
    const ref: Record<string, Object> = {};
    ref['collectionId'] = 'teammates';
    ref['kind'] = 'bot';
    ref['id'] = botId;
    request['resourceRef'] = ref;
  }
  if (connectionId) {
    const args: Record<string, Object> = {};
    args['id'] = connectionId;
    input['args'] = args;
  }
  return [request];
}

export function companionChannelResult(raw: Object | undefined): Record<string, Object> {
  return readObj(recordOrEmpty(raw), 'result');
}

export function companionChannelsSupported(result: Record<string, Object>): boolean {
  const ops = readObj(result, 'value')['ops'];
  return result['ok'] === true && Array.isArray(ops)
    && ops.includes(COMPANION_CHANNEL_LIST) && ops.includes(COMPANION_CHANNEL_LANES);
}

export function companionChannelsRequireUpdate(error: Error): boolean {
  const code = invokeErrorCode(error);
  return code === 'UNSUPPORTED_CAPABILITY' || code === 'CHANNEL_NOT_ALLOWED' || code === 'DEVICE_LINK_CHANNEL_NOT_ALLOWED';
}

export function companionChannelConnections(result: Record<string, Object>, botId: string): CompanionChannelConnection[] {
  const connections = readObj(result, 'value')['connections'];
  if (!Array.isArray(connections)) return [];
  return (connections as Object[]).map(row => recordOrEmpty(row))
    .filter(row => row['botId'] === botId).map(row => {
      const connection = new CompanionChannelConnection();
      connection.id = readStr(row, 'id');
      connection.channel = readStr(row, 'channel');
      connection.service = readStr(row, 'service');
      connection.username = readStr(readObj(row, 'identity'), 'username');
      return connection;
    });
}

export function companionChannelLanes(result: Record<string, Object>): CompanionChannelLane[] {
  const lanes = readObj(result, 'value')['lanes'];
  if (!Array.isArray(lanes)) return [];
  return (lanes as Object[]).map(row => {
    const raw = recordOrEmpty(row);
    const lane = new CompanionChannelLane();
    lane.sessionId = readStr(raw, 'sessionId');
    lane.name = readStr(raw, 'name') || readStr(raw, 'chatId');
    return lane;
  });
}
