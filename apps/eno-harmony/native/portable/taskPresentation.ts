export { projectionContainsInput } from '../../../../packages/device-link/src/inputDelivery';
export { createChatReconnectBackoff } from '../../../../packages/maker-shared/src/chatReconnect';
import type { PresentationLocalizer } from '../../../../packages/maker-shared/src/presentationLocalization';
import { formatCommandArguments, normalizeDisplayCommand } from '../../../../packages/maker-shared/src/commandDisplay';
import { permissionRiskSummary, permissionInput, permissionTitle, permissionToolName, describePermissionAction, permissionActionShownWhole, permissionPreviewText,
  sessionScopedPermissionSuggestions } from '../../../../packages/maker-shared/src/interaction';
import { describeSessionPermissionScope } from '../../../../packages/maker-shared/src/permissionSuggestionScope';
import { mobileProviderLimitFromMessage, isMobileOverloadError, isMobileNetworkError } from '../../../mobile/src/session/chatErrorExplain';
import { inputProjectionErrorNotice } from '../../../mobile/src/session/inputProjectionError';
import { piSubscriptionCatalogMissModel } from '../../../../packages/maker-shared/src/subscriptionSelection';
import { parseAgentErrorCode, isAccountUsageLimitReachedText,
  isRemoteCompactEncryptedContentError, localizeUnavailableModelGroup } from '../../../../packages/maker-shared/src/errorRedaction';
import { isContextOverflowReason, isContextOverflowErrorMessage, PI_CONTEXT_WINDOW_ESTIMATE_MESSAGE } from '../../../../packages/maker-shared/src/contextOverflowError';
import { remoteRunInterruptionKey } from '../../../../packages/maker-shared/src/syntheticTrigger';
import { shouldExplainUnreadableAcpMedia } from '../../../../packages/maker-shared/src/messagePresentation';
import { isCodexModelAccessDeniedMessage } from '../../../../packages/maker-shared/src/modelAccessError';

type Label = (key:string)=>string;

function shellWord(source: string): { word: string; rest: string } | null {
  let word = '', quote = '';
  for (let i = 0; i < source.length; i++) {
    const ch = source[i];
    if (!quote && /\s/.test(ch)) return { word, rest: source.slice(i).trimStart() };
    if (ch === quote) quote = '';
    else if (!quote && (ch === "'" || ch === '"')) quote = ch;
    else if (ch === '\\' && quote !== "'" && (!quote || /["\\$\x60\n]/.test(source[i + 1]))) {
      if (++i === source.length) return null;
      if (source[i] !== '\n') word += source[i];
    } else word += ch;
  }
  return quote ? null : { word, rest: '' };
}

function shellScript(command: string): string | null {
  let executable = shellWord(command);
  if (executable && /(^|\/)env$/.test(executable.word)) executable = shellWord(executable.rest);
  if (!executable || !/(^|\/)(?:bash|zsh|sh)$/.test(executable.word)) return normalizeDisplayCommand(command);
  let option = shellWord(executable.rest);
  while (option && /^-[a-zA-Z]+$/.test(option.word)) {
    if (option.word.includes('c')) return shellWord(option.rest)?.word ?? option.rest.replace(/^['"]/, '');
    option = shellWord(option.rest);
  }
  return null;
}

export function sharedPermissionRiskSummary(request:Record<string,unknown>):string {
  const direct = permissionRiskSummary(request);
  if (direct) return direct;
  const input = permissionInput(request);
  for (const value of [input.command, input.cmd]) {
    const command = formatCommandArguments(value)?.trim();
    if (!command) continue;
    for (const source of [command, shellScript(command.replace(/(?:\r?\n# (?:cwd|environment):[^\n]*)+$/, ''))]) {
      if (!source) continue;
      for (const line of source.replace(/\\\r?\n/g, '').split(/\r?\n/)) {
        const risk = permissionRiskSummary({ ...request, input: { command: line } });
        if (risk) return risk;
        const expanded = line.replace(/(\s)-([A-Za-z]{2,})(?=\s|$)/g, (_, space, flags) => space + '-' + flags.split('').join(' -'));
        if (expanded !== line) {
          const combined = permissionRiskSummary({ ...request, input: { command: expanded } });
          if (combined) return combined;
        }
      }
    }
  }
  return '';
}

export function permissionEvidence(request:Record<string,unknown>, always:boolean, label:Label) {
  const text = (key:string, value:string='') => label('v171_'+key).replace(/\{\{\w+\}\}/g,()=>value);
  const scopes = always && describeSessionPermissionScope(sessionScopedPermissionSuggestions(request.suggestions), {
    editFolder:path=>text('scopeEditFolder',path), accessFolder:path=>text('scopeAccessFolder',path),
  });
  const scope = scopes ? text('sessionAllowScope',scopes.join(text('sessionAllowScopeSeparator'))) : '';
  const localizer: PresentationLocalizer = {
    translate: (key, _, values) => label('v171_'+key.split('.').pop())
      .replace(/\{\{(\w+)\}\}/g, (_, name) => String(values?.[name] ?? '')),
  };
  const title = permissionTitle(request, localizer);
  const input = request.input;
  if (!input || typeof input !== 'object' || Array.isArray(input)) {
    return {title,scope,code:typeof input === 'string' ? input : input == null ? '' : JSON.stringify(input,null,2),details:''};
  }
  const fields = input as Record<string,unknown>;
  const action = describePermissionAction(permissionToolName(request),fields);
  const raw = JSON.stringify(fields,null,2);
  if (action.kind === 'tool') return {title,scope,code:raw,details:''};
  const code = permissionPreviewText(action,{
    maxLength:permissionActionShownWhole(action) ? Infinity : 20000,
    listAllFiles:true,
    localizer,
  });
  if (action.files?.length) {
    const full = permissionPreviewText(action, {maxLength:Infinity, listAllFiles:true, localizer});
    const extra = Object.entries(fields).filter(([key,value]) => value !== null && !['changes','file_path','path','notebook_path'].includes(key));
    const metadata = action.patch ? [] : extra.map(([key,value]) => key + ': ' + JSON.stringify(value,null,2));
    const details = [full,...metadata].join('\n\n');
    return {title,scope,code,details:details === code ? '' : details};
  }
  const single = Object.keys(fields).length === 1 && [fields.command,fields.file_path,fields.path].includes(code);
  return {title,scope,code,details:single ? '' : raw};
}

export function modelGroupText(message:string, label:Label) {
  return localizeUnavailableModelGroup(message,(key,options)=>
    label('v171_'+key.split('.').pop()).replace('{{name}}',()=>options?.name ?? '')) ?? '';
}

export function contextOverflow(message:string, reason:string) {
  return (isContextOverflowReason(reason) || (!reason && isContextOverflowErrorMessage(message)))
    && !isRemoteCompactEncryptedContentError(message,reason);
}

export function queuedModelUnavailable(message:string, projection:Record<string,unknown>) {
  return inputProjectionErrorNotice(message,projection as Parameters<typeof inputProjectionErrorNotice>[1]).key === 'models.unified.draftModelUnavailable';
}

export { piSubscriptionCatalogMissModel };

export function taskErrorKey(message:string, reason:string, providerId:string, waiting:string) {
  const refusal=readRemoteModelWindowRefusal(message);
  if (refusal) return 'v171_'+refusal.reason;
  if (reason === 'tool_use_loop_detected') return 'v171_toolUseLoopDetected';
  const remote = remoteRunInterruptionKey(reason,message,{reason:waiting});
  if (remote) return 'v171_'+remote;
  if (shouldExplainUnreadableAcpMedia(message,reason)) return 'v171_acpUnreadableMedia';
  if (localizeUnavailableModelGroup(message,()=> 'route')) return 'v171_modelGroup';
  if (reason === 'context-overflow' && message.startsWith(PI_CONTEXT_WINDOW_ESTIMATE_MESSAGE)) {
    const details=message.slice(PI_CONTEXT_WINDOW_ESTIMATE_MESSAGE.length);
    if (!details || /^ Estimated input: \d+ tokens\. Available input: \d+ tokens \(\d+ window, \d+ reserved for output\)\.$/.test(details)) return 'v171_piContextWindowEstimate';
  }
  if (contextOverflow(message,reason)) return 'v142_context_overflow';
  if (reason === 'user_model_access_denied' || isCodexModelAccessDeniedMessage(message)) return 'v171_modelAccessDenied';
  if (reason === 'codex_compaction_not_converging') return 'v171_codexCompactionNotConverging';
  if (reason === 'codex_compaction_not_converging_model_switch') return 'v171_codexCompactionNotConvergingModelSwitch';
  if (message.includes('[REMOTE_AGENT_BUSY] [MEMBER_RELAY_RATE]')) return 'v171_memberRelayRate';
  if (/^(?:ACP [^\n:]+ failed \(-?\d+\): )?third[- ]party quota (?:reached|exhausted)\b/i.test(message.trim())
    && (reason === 'acp-usage-limit' || isAccountUsageLimitReachedText(message))) return 'v171_thirdPartyUsageLimit';
  if (isMobileOverloadError(message,reason)) return 'v171_overloadBusy';
  if (!parseAgentErrorCode(message) && isMobileNetworkError(message)) return 'v171_networkUnreachable';
  if (providerId.trim() !== 'xd' && !isAccountUsageLimitReachedText(message)) {
    const limit=mobileProviderLimitFromMessage(message);
    if (limit === 'RATE_LIMITED') return 'v171_providerRateLimited';
    if (limit === 'QUOTA_EXCEEDED') return 'v171_providerQuotaExhausted';
  }
  return '';
}

import {readRemoteModelWindowRefusal,remoteModelWindowPair,remoteModelVersionMismatch} from '../../../../packages/maker-shared/src/agentInputProjection';
import {parseToolLoopErrorDetails} from '../../../../packages/maker-shared/src/toolLoopError';

export function toolLoopText(details:unknown,label:Label) {
  const loop=parseToolLoopErrorDetails(details);
  if (!loop) return label('v171_toolUseLoopDetected');
  const suffix={contract:'',pingpong:'PingPong',rotation:'Rotation',consecutive:'Consecutive'}[loop.kind];
  return label('v171_toolUseLoopDetected'+suffix+'WithCount').replace('{{count}}',String(loop.count));
}

export function versionNotice(devices:Parameters<typeof remoteModelVersionMismatch>[0],host:string,supplier:string,template:string) {
  if (!supplier || supplier.startsWith('share:')) return '';
  const versions=remoteModelVersionMismatch(devices,host,supplier);
  return versions ? template.replace('{{host}}',versions.host).replace('{{supplier}}',versions.supplier) : '';
}

export function windowNotice(message:string,current:string,pending:string,devices:Parameters<typeof remoteModelVersionMismatch>[0],
  host:string,supplier:string,text:string,template:string) {
  const refusal=readRemoteModelWindowRefusal(message);
  const pair=remoteModelWindowPair(refusal,current,pending);
  const versions=refusal && (pair || !refusal.to) ? versionNotice(devices,host,supplier,template) : '';
  return pair+text+(versions ? '\n'+versions : '');
}

export function outboxFailureText(message:string,label:Label) {
  if (/^(?:background|invoke(?: [^\s]+)? timeout(?: after \d+ms)?|wait online timeout|INVOKE_TIMEOUT)$/.test(message)) return label('v171_transient');
  return message;
}
