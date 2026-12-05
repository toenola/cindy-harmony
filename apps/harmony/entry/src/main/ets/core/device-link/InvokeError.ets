import { DlError } from './DlProtocol';

export function invokeErrorCode(error: Error): string {
  const code = (error as DlError).code;
  if (code && code !== 'IPC_ERROR') return code;
  const message = error.message.replace(/^(?:\[IPC_ERROR\]\s*)+/, '');
  return /^\[([A-Z0-9_]+)\]/.exec(message)?.[1] ?? '';
}
