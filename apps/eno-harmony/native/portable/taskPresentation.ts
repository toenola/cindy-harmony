import { isPortableHttpMediaUrl } from '@/session/conversationSharePortableUrl';
import { formatConversationShareMarkdown, buildConversationShareMarkdownFilename } from '@/session/conversationShareMarkdown';
export { projectionContainsInput } from '../../../../packages/device-link/src/inputDelivery';
export { createChatReconnectBackoff } from '../../../../packages/maker-shared/src/chatReconnect';
import type { PresentationLocalizer } from '../../../../packages/maker-shared/src/presentationLocalization';
import { formatCommandArguments, normalizeDisplayCommand } from '../../../../packages/maker-shared/src/commandDisplay';
import { permissionAutoReviewReason, permissionAutoReviewUnavailable, permissionRiskSummary, permissionInput, permissionTitle, permissionToolName, describePermissionAction, permissionActionShownWhole, permissionPreviewText,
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
      const joined = source.replace(/\\\r?\n/g, '');
      const lines = source.split(/\r?\n/);
      for (const line of joined === source ? lines : lines.concat(joined.split(/\r?\n/))) {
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
  const review = !permissionAutoReviewUnavailable(request) && permissionAutoReviewReason(request);
  const reason = review ? text('autoReviewReason',review) : '';
  if (request.toolName === 'cindy.group.avatar') {
    const preview = permissionInput(request).preview;
    return {title,scope:'',reason,code:'',details:'',avatar:typeof preview==='string' && preview.startsWith('data:image/jpeg;base64,') ? preview : ''};
  }
  const input = request.input;
  if (!input || typeof input !== 'object' || Array.isArray(input)) {
    return {title,scope,reason,code:typeof input === 'string' ? input : input == null ? '' : JSON.stringify(input,null,2),details:''};
  }
  const fields = input as Record<string,unknown>;
  const action = describePermissionAction(permissionToolName(request),fields);
  const raw = JSON.stringify(fields,null,2);
  if (action.kind === 'tool') return {title,scope,reason,code:raw,details:''};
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
    return {title,scope,reason,code,details:details === code ? '' : details};
  }
  const single = Object.keys(fields).length === 1 && [fields.command,fields.file_path,fields.path].includes(code);
  return {title,scope,reason,code,details:single ? '' : raw};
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

import { normalizeAskQuestions } from '../../../../packages/maker-shared/src/interaction';
import { findHistoryMobileAskSourceTarget, findPendingMobileAskSourceTarget, toMobileAskQuestionContextMessages } from '../../../mobile/src/session/askUserContextMessages';
import { parseMobileTurnChanges, insertMobileTurnChanges } from '../../../mobile/src/session/mobileTurnChanges';
import { isHiddenTurnBoundary } from '../../../mobile/src/session/messageRenderModel';
export { resolveMobileAskQuestionSourceTarget } from '../../../mobile/src/session/mobileQuestionJump';
export { isRestoredQuestionAlreadyAnswered, formatAsyncQuestionReplyDisplay } from '../../../../packages/maker-shared/src/interaction';

const askContexts=new WeakMap<object,ReturnType<typeof toMobileAskQuestionContextMessages>>();

export function askSource(rows,anchor,pending){
  let messages=askContexts.get(rows);
  if(!messages){
    messages=toMobileAskQuestionContextMessages(rows);
    askContexts.set(rows,messages);
  }
  const options={...anchor,questions:normalizeAskQuestions(anchor.questions)};
  return pending ? findPendingMobileAskSourceTarget(messages,options) : findHistoryMobileAskSourceTarget(messages,options);
}

export function turnSummary(raw,sessionId:string){
  const parsed=parseMobileTurnChanges(raw,sessionId);
  if(!parsed)return null;
  const paths=raw.files.slice(0, Math.min(parsed.fileCount,50)).map(file=>file?.path).filter(path=>{
    const name=typeof path==='string' && path.split(/[\\/]/).at(-1);
    return name && name!=='.' && name!=='..';
  });
  return {...parsed,paths};
}

export function disclosureFollows(expanding:boolean,remaining:number,height:number,viewport:number){
  return expanding ? height<=viewport : remaining<24;
}

import { startedTaskFromTool } from '../../../mobile/src/session/companionStartedTasks';
import { projectCompanionSilentTurns } from '../../../mobile/src/session/companionSilentTurns';
import { decodeGzipBase64TextBounded } from '../../../mobile/src/utils/gzipBase64';

export function turnHistory(data, sessionId:string){
  if(!data?.ok)return [];
  const rows=typeof data.resultGz==='string'?JSON.parse(decodeGzipBase64TextBounded(data.resultGz,16*1024*1024)):data.result;
  return Array.isArray(rows)?rows.map(row=>turnSummary(row,sessionId)).filter(Boolean):[];
}

function mobileItem(item){
  const {type,key}=item;
  if(type==='message' && item.message){
    const source=item.message;
    const meta=source.agentMeta??{};
    return {type,key,item,message:{source,kind:source.role,body:item.body,files:item.files,media:item.images,
      isSyntheticTrigger:source.isSyntheticTrigger,isStreaming:source.isStreaming,systemCardType:source.systemCardType,
      turnCompleted:source.turnCompleted,failedSamplingAttempt:source.failedSamplingAttempt,rawError:item.rawError||item.errorGuidance,
      explicitDelivery:meta.explicitDelivery,sourceGroup:meta.sourceGroup,modelMismatch:meta.modelMismatch,
      authorization:meta.botAuthorization?.snapshot,hasOpenQuestion:item.hasOpenQuestion,
      errorReason:item.errorReason||meta.errorReason,actionRequired:item.actionRequired||meta.actionRequired,
      cardIds:item.cardIds||meta.cardIds,turnEndCardIds:item.turnEndCardIds||meta.turnEndCardIds,
      orcaCard:item.orcaCard,askUserCard:item.askHistoryCard,voiceCall:source.voiceCall,botStartedTasks:item.orcaDispatch?.map(task=>({...task,created:!task.workerRef})),
      hookSource:source.agentMeta?.hookSource,sourcePlugin:source.agentMeta?.sourcePlugin}};
  }
  if(type==='agent_task')return {type,key,item,update:item.update,toolCall:item.tool?{
    source:{content:{toolName:item.tool.toolName,input:item.tool.inputRaw}},secondaryBody:item.tool.resultText,
    agentTaskStatus:item.tool.agentTaskStatus}:undefined};
  if(type==='work_group'){
    const children=item.children.map(mobileItem);
    const tasks=children.flatMap(row=>row.tasks??[]);
    return {type,key,item,tasks,teammateJournal:!tasks.some(task=>task.created),children,
      isStreaming:item.isStreaming,hasRunningTools:item.hasRunningTools};
  }
  if(type==='tool_group')return {type,key,item,
    tasks:item.tools.map(tool=>startedTaskFromTool(tool.toolName,tool.inputRaw,tool.resultText)).filter(Boolean),
    tools:item.tools.map(tool=>({source:{content:{toolName:tool.toolName,input:tool.inputRaw}},
    secondaryBody:tool.resultText,toolResultIsError:tool.hasError}))};
  return {type,key,item};
}

export function projectTaskTurns(items,summaries,companion,opened,targets,unreadAt=-1,shown=[]){
  if(!summaries.length && !companion)return items;
  const source=items.map(mobileItem);
  const starts=new Set();
  if(companion){
    let hidden=false;
    for(const row of source){
      if(isHiddenTurnBoundary(row)){hidden=true;continue;}
      if(hidden||row.item.startsHiddenTurn)starts.add(row.key);
      hidden=false;
    }
  }
  const mapped=insertMobileTurnChanges(source,summaries);
  const focused=new Set(targets);
  const expanded=new Set(opened);
  const reveal=child=>focused.has(child.message?.clientId)||focused.has(child.message?.id)
    || unreadAt>=0 && child.message?.role==='assistant' && Date.parse(child.message.createdAt)>unreadAt
    || child.children?.some(reveal);
  const keep=new Set(shown);
  const projection=companion?projectCompanionSilentTurns(mapped,{keepOpen:id=>keep.has(id)},starts):null;
  if(projection)for(const id of projection.shownTurnIds)if(!keep.has(id)){keep.add(id);shown.push(id);}
  const projected=projection?.items??mapped;
  const result=[];
  for(const row of projected){
    if(row.type!=='silent_turns'){result.push(row.item??row);continue;}
    const children=row.turns.flatMap(turn=>turn.items.map(child=>child.item));
    const turnIds=row.turns.map(turn=>turn.turnId);
    const open=turnIds.some(id=>expanded.has(id))||children.some(reveal);
    const taskIds=row.turns.flatMap(turn=>turn.items.flatMap(child=>(child.tasks??[]).map(task=>task.sessionId)));
    result.push({key:row.key,type:row.type,preview:row.preview,count:turnIds.length,turnIds,children,open,taskIds});
    if(open)for(const child of children)result.push(child);
  }
  return result;
}

import { richTableColumns } from '../../../../packages/maker-shared/src/richAnswer';
import { commandStepImages, latestWorkFoldImages } from '../../../../packages/maker-shared/src/toolProcessMedia';
import { managedToolMediaKind } from '../../../../packages/maker-shared/src/payloadSummary';
import { selectPluginWindowsForModel } from '../../../../packages/maker-shared/src/pluginEngineQuota';
import { isAntigravityProviderId } from '../../../../packages/maker-shared/src/branding';
import { codexEffortDescription } from '../../../mobile/src/session/modelQuickConfig';
export { latexToUnicodeApproximation } from '../../../../packages/maker-shared/src/mathMarkdown';
export { normalizeModelSpeeds, convergeFastMode } from '../../../../packages/maker-shared/src/agentCapabilities';

export function rejectedRichColumns(node) {
  return node.kind==='table' && Array.isArray(node.props.columns) &&
    richTableColumns(node).length<Math.min(20,node.props.columns.length);
}

export function effortDescription(label:Label,agent:string,efforts:string[],effort:string) {
  return codexEffortDescription(key=>label('v171_effort_'+key.split('.').pop()),agent,efforts,effort)??'';
}

export function sessionPluginWindows(windows,provider:string,id:string,displayName:string) {
  const knownMultiPool=isAntigravityProviderId(provider);
  return selectPluginWindowsForModel(windows,{id,displayName},Date.now(),{
    strictModelMatch:knownMultiPool&&!!id.trim()&&id.trim()!=='default',includeExpired:true,knownMultiPool,
  }).windows;
}

export function foldImageUrls(children, summaries = []) {
  function collect(rows){
    return rows.flatMap(row=>row.type==='work_group'?collect(row.children):
      row.type==='tool_group'?row.tools.flatMap(tool=>commandStepImages(tool.resultText)):[]);
  }
  return latestWorkFoldImages(summaries.flatMap(summary=>summary.images ?? []).concat(collect(children))).map(image=>image.url);
}

export function pluginImageGroups(blocks,excluded:string[]) {
  const groups=[];
  let urls:string[]=[];
  function flush(){
    if(urls.length)groups.push({urls,columns:urls.length===1?1:urls.length===2||urls.length===4?2:3});
    urls=[];
  }
  for(const block of blocks){
    const url=block.data?.url;
    if(excluded.includes(url))continue;
    if(managedToolMediaKind(url)==='image')urls.push(url);
    else flush();
  }
  flush();
  return groups;
}



import { audienceOverLimit, draftOf } from '../../../../packages/plugin-protocol/src/audienceDraft';

export function publicationLimit(scope, facts, audience) {
  return audienceOverLimit(draftOf(scope), {sizeBytes:facts?.sizeBytes,current:audience?.current,...audience?.write});
}

export interface ShareMarkdownRow {
  kind: string;
  body: string;
  names: string[];
}

function portableShareText(text: string, workdir: string): string {
  const base = workdir.replace(/[\\/]+$/, '')
  const home = base.match(/^(?:\/(?:Users|home)\/|[A-Za-z]:[\\/]+Users[\\/]+)[^\\/]+/)?.[0]
  const dirs = [base, home].filter((value): value is string => !!value)
  const known = dirs.map(value => value.replace(/[.*+?^${}()|[\]\\]/g, '\\$&') +
    String.raw`(?=[\\/\s\x60"'<>*|()\[\]，。！？；：、（）【】]|$)[\\/]*|`).join('')
  const users = String.raw`[A-Za-z]:[\\/]+Users[\\/]+(?:[^\r\n\\/:*?"<>|\x60，。！？；：、（）【】]+\\+)?`
  const drive = String.raw`[A-Za-z]:(?=\\[^\s\\/:*?"<>|]+\\[^\s\\])`
  const network = String.raw`\\\\[^\s\\/:*?"<>|]+\\[^\s\\/:*?"<>|]+\\`
  const root = String.raw`(?:${known}/(?:Users|home|private|var|tmp|Volumes|mnt/[A-Za-z]/Users)/|~/|${users}|${drive}|${network})`
  const url = String.raw`(?:https?|ws|wss|ssh|ftp|(?:cindy|xdt|file|content|internal|sandbox)(?:-[\w-]+)?):/+[^\s)\]>"'\x60，。！？；：、（）【】]+`
  const path = String.raw`(?:(?<![a-zA-Z0-9_./\\-])|(?<=\s-[A-Za-z]))(?:(["'\x60])${root}[^\n\r\x60"']*(?:\2)|${root}[^\s\x60"'<>*|()\[\]，。！？；：、（）【】]*)`
  return text.replace(new RegExp('(' + url + ')|' + path, 'g'), (match, link, quote) => {
    if (link && /^(?:wss?|ssh|ftp):/.test(link)) return link
    if (link) return /^https?:/i.test(link) && isPortableHttpMediaUrl(link) &&
      !/^https?:\/\/(?:localhost|127\.\d+\.\d+\.\d+|10\.\d+\.\d+\.\d+|192\.168\.\d+\.\d+|172\.(?:1[6-9]|2\d|3[01])\.\d+\.\d+|\[::1\])(?:[:/?#]|$)/i.test(link) ? link : '…'
    const value = quote ? match.slice(1, -1) : match
    const parts = value.split(/[\\/]+/)
    const hidden = dirs.includes(value) ||
      (parts.length <= 3 && /^(?:\/(?:Users|home|Volumes)\/|[A-Za-z]:[\\/]+Users[\\/]+)/.test(value)) ||
      (parts.length <= 5 && /^\/mnt\/[A-Za-z]\/Users\//.test(value))
    const name = hidden ? '…' : parts.pop() || '…'
    return quote ? quote + name + quote : name
  })
}

export function shareMarkdownFilename(title: string, workdir: string): string {
  return buildConversationShareMarkdownFilename(portableShareText(title, workdir), '')
}

export function shareMarkdown(rows: ShareMarkdownRow[], userLabel: string, assistantLabel: string, attachments: string,
  title = '', workdir = ''): string {
  return formatConversationShareMarkdown(rows.map(row => ({
    kind: row.kind === 'assistant' ? 'assistant' : 'user',
    clientId: '',
    body: portableShareText(row.body, workdir),
    attachments: row.names.map(name => ({ kind: 'file', name })),
  })), { title: portableShareText(title, workdir), userLabel, assistantLabel, formatAttachments: names => attachments + ': ' + names.join(', ') });
}
