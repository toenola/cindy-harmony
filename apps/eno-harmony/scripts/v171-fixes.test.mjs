import * as presentation from '../entry/src/main/ets/core/messages/portable/taskPresentation.js'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { stripTypeScriptTypes } from 'node:module'
import test from 'node:test'
import * as homeActions from '../entry/src/main/ets/core/tasks/homeActions.js'

const root = new URL('../entry/src/main/ets/', import.meta.url)
const read = name => readFileSync(new URL(name + '.ets', root), 'utf8')
const clean = source => source.replace(/^import\s[\s\S]*?from ['"][^'"\n]+['"];?\r?\n/gm, '')
  .replace(/^export\s+\{[^\n]+\}\s+from [^\n]+\n/gm, '').replace(/^export /gm, '')
function api(files, names, deps = {}) {
  const source = files.map(file => clean(read('core/' + file))).join('\n')
  return Function(...Object.keys(deps), stripTypeScriptTypes(source, { mode: 'transform' }) +
    '\nreturn {' + names + '}')(...Object.values(deps))
}
const models = api(['tasks/ModelSpeed','tasks/ErrorAttention','tasks/TaskModels'], 'parseSession,readStr,readBool,readObj', homeActions)
const tail = api(['messages/SessionTailPresentation'], 'deriveSessionTailPresentation, agentErrorGuidance', {...models,...presentation})
test('only a matching executor interruption can mark an active turn interrupted', () => {
  for (const interruptedTurnStartedAt of [undefined, 8, 9]) {
    const session = models.parseSession({ status:'active', activeTurnStartedAt:9, lastTurnEndedAt:7, interruptedTurnStartedAt })
    assert.equal(tail.deriveSessionTailPresentation([], session, '', false, false, false, false, [])?.kind,
      interruptedTurnStartedAt === 9 ? 'interrupted' : undefined)
  }
})
test('Windows quotes retain the source path and hide the marker in question previews', () => {
  const {composerDocumentFromPersistedContent,questionPreviewLine} = api(['messages/ComposerDocument','messages/QuestionNavigation'], 'composerDocumentFromPersistedContent,questionPreviewLine')
  const text = '> <!-- cindy-composer-quote -->\r\n> hello\r\n> — source: file\r\n'
  const document = composerDocumentFromPersistedContent(JSON.stringify({text,quotesEncoded:true}))
  assert.equal(document.nodes[0].text,'hello')
  assert.equal(document.nodes[0].sourcePath,'file')
  assert.equal(questionPreviewLine(text,true),'hello')
})
const many = Array(160000).fill({kind:'tool',status:'running',level:1})
test('large history work previews stay bounded', () => {
  const group = api(['messages/WorkGroupPresentation'],'runningHistoryWorkLines,WORK_PREVIEW_LIMIT',models)
  assert.equal(group.runningHistoryWorkLines([{summary:{hasRunningTools:true},lines:many}]).length, group.WORK_PREVIEW_LIMIT)
})
test('dense work rhythms compress over forty clusters without overflowing', () => {
  const rhythm = api(['messages/WorkRhythmPresentation'],'projectWorkRhythm',models)
  const children = Array.from({length:41},()=>({type:'work_group'}))
  const result = rhythm.projectWorkRhythm({children},phase=>phase === children[0] ? many : [many[0]])
  assert.equal(result.totalSteps,many.length+40)
  assert.equal(result.clusters[0].length,40)
})
test('a long uninterrupted thinking phase stays in order', () => {
  const {foldFinishedWorkPhases} = api(['messages/MessageRender'],'foldFinishedWorkPhases')
  const steps = Array(160000).fill({type:'thinking'})
  assert.equal(foldFinishedWorkPhases(steps,0).length,steps.length)
})

test('permission review lists session scope, every file before content and preserves extra input', () => {
  const method = read('pages/TaskPage').match(/  private permissionInputSummary\([\s\S]*?\n  }/)[0]
  const Page = Function('permissionEvidence',stripTypeScriptTypes('class Page {\n'+method+'\n}',{mode:'transform'})+';return Page')(presentation.permissionEvidence)
  const page = Object.assign(new Page(), { requestObj:item=>item.raw.input, permissionCanAlwaysAllow:()=>true,
    v12String:key=>labels[key] })
  const labels = Object.fromEntries(JSON.parse(readFileSync(new URL('../resources/base/element/dev1_171.json',root),'utf8')).string.map(s=>[s.name,s.value]))
  const input={changes:{first:{type:'add',content:'x'.repeat(21000)},second:{type:'delete'},third:{type:'update'}},extra:{unknown:42},grantRoot:'/work'}
  const raw={toolName:'apply_patch',input,suggestions:[{type:'addDirectories',destination:'session',directories:['/work']}]}
  const review=page.permissionInputSummary({raw})
  assert.doesNotMatch(page.permissionInputSummary({raw:{...raw,input:{...input,grantRoot:null}}}).details,/grantRoot/)
  assert.match(review.scope,/访问.*\/work/)
  assert.match(review.code,/共 3 个文件：\n新增 first\n删除 second\n修改 third\n\n新增 first\nx/)
  assert.match(review.code,/还有 \d+ 个字没有显示/)
  assert.equal(review.title,'允许修改文件？')
  assert.ok(review.details.includes('x'.repeat(21000)))
  assert.match(review.details,/extra: [\s\S]*"unknown": 42/)
  assert.match(review.details,/grantRoot: "\/work"/)
  assert.doesNotMatch(review.details,/"changes"|还有 \d+ 个字/)
  assert.equal(page.permissionInputSummary({raw:{toolName:'exec',input:{cmd:'pwd'}}}).title,'允许运行这条命令？')
  assert.equal(page.permissionInputSummary({raw:{toolName:'Bash',input:{command:'pwd'}}}).code,'pwd')
  assert.equal(page.permissionInputSummary({raw:{toolName:'Read',input:{file_path:'/work/a'}}}).code,'/work/a')
})

test('an interrupted question awaiting an answer does not show an exit banner', () => {
  const session=models.parseSession({activeTurnStartedAt:9,interruptedTurnStartedAt:9,interruptedAwaitingAnswerAt:9})
  assert.equal(tail.deriveSessionTailPresentation([],session,'',false,false,false,false,[]),null)
})

function denseTaskPage() {
  const methods = read('pages/TaskPage').match(/  private (?:historyPreviewLines|workRhythm)\([\s\S]*?\n  }/g)
  const Page = Function('historyWorkPreviewLines', 'projectWorkRhythm',
    stripTypeScriptTypes('class Page {\n' + methods.join('\n') + '\n}', {mode:'transform'}) + ';return Page')(
    api(['messages/WorkGroupPresentation'],'historyWorkPreviewLines',models).historyWorkPreviewLines,
    api(['messages/WorkRhythmPresentation'],'projectWorkRhythm',models).projectWorkRhythm)
  return Object.assign(new Page(), { historyPresentations: () => [{lines:many}] })
}

test('task page previews a dense phase without expanding its steps as arguments', () => {
  assert.equal(denseTaskPage().historyPreviewLines({}).length, api(['messages/WorkGroupPresentation'],'WORK_PREVIEW_LIMIT').WORK_PREVIEW_LIMIT)
})

test('task page counts every step in a dense phase', () => {
  assert.equal(denseTaskPage().workRhythm({children:[{type:'work_group'}]}).totalSteps, many.length)
})

function permissionPage() {
  const decisions=api(['interactions/InteractionPresentation'],
    'permissionRiskSummary,permissionCanAlwaysAllow,permissionRequestFingerprint,providerShareTrustLabel,buildPermissionDecision',
    {sharedPermissionRiskSummary:presentation.sharedPermissionRiskSummary})
  const methods=read('pages/TaskPage').match(/  private (?:permissionRiskText|permissionCanAlwaysAllow|handlePermissionDecision|permissionDecision|permissionIsArmed)\([\s\S]*?\n  }/g)
  const app={instance:{isSharedTaskPeer:()=>false,client:{hasScopedPeer:()=>false}}}
  const Page=Function('AppServices',...Object.keys(decisions),stripTypeScriptTypes('class Page {\n'+methods.join('\n')+'\n}',{mode:'transform'})+';return Page')(app,...Object.values(decisions))
  const resolved=[]
  return Object.assign(new Page(),{resolved,interactionBusy:()=>false,resolveInteraction:(_,value)=>resolved.push(value)})
}
for(const toolName of ['Bash','exec','PowerShell']) test(toolName+' requires a second approval for dangerous commands only',()=>{
  const page=permissionPage()
  const command='sudo rm -rf /tmp/permission-fixture'
  const item={requestId:'r',raw:{requestId:'r',toolName,input:toolName==='exec'?{cmd:command}:{command},suggestions:[{destination:'session'}]}}
  assert.match(page.permissionRiskText(item),/这个命令可能修改系统/)
  assert.equal(page.permissionCanAlwaysAllow(item),false)
  page.handlePermissionDecision(item,'allow-once')
  assert.equal(page.resolved.length,0)
  assert.equal(page.permissionIsArmed(item),true)
  page.handlePermissionDecision(item,'allow-once')
  assert.equal(page.resolved.length,1)
  item.raw.input={command:'pwd'}
  assert.equal(page.permissionCanAlwaysAllow(item),true)
  page.handlePermissionDecision(item,'allow-once')
  assert.equal(page.resolved.length,2)
})
test('trusting a shared provider still requires explicit confirmation',()=>{
  const page=permissionPage()
  const update={type:'providerShareCredentialTrustShare',destination:'localSettings'}
  const item={requestId:'r',raw:{requestId:'r',toolName:'tool',suggestions:[update],
    metadata:{hostOwnedConfirmation:'shared_provider_credential',sharedProviderOwnerName:'A'}}}
  page.handlePermissionDecision(item,'trust-share')
  assert.equal(page.resolved.length,0)
  page.handlePermissionDecision(item,'trust-share')
  assert.deepEqual(page.resolved[0].permissionUpdates,[update])
})

for(const [cmd,risk,toolName="exec"] of [
  ["'/runtime-44/zsh' -lc 'rm \\\n -rf /tmp/x'",true],
  ["'/runtime-44/zsh' -lc 'echo '\\''hi'\\''; rm -rf /tmp/x'",true],
  ["'/runtime-44/zsh' -lc 'ls\nsudo rm -rf /x'",true],
  ["ls\nsudo rm -rf /x",true,'Bash'],
  ["zsh -l -c 'sudo ls'",true],
  ["zsh -ilc 'sudo ls'",true],
  ["zsh -lc 'echo '\\''hi'\\''; echo sudo'",false],
  ["zsh -lc 'ls\nrg \"git push\" docs'",false],
  ["echo sudo",false],
  ["'/remote agent/fs/additional/runtime-44/zsh' -lc 'sudo rm -rf /tmp/cindy-v171-none'\n# cwd: /work\n# environment: local",true],
  ['"/custom path/zsh" -lc "sudo rm -rf /tmp/none"',true],
  ["bash -c 'sudo rm -rf /tmp/none'",true],
  ["env '/custom path/sh' -c 'sudo rm -rf /tmp/none'",true],
  [['env','/custom path/bash','-lc','sudo rm -rf /tmp/none'],true],
  ["sh -c 'cd x && sudo rm -rf /tmp/none'",true],
  ["bash -lc 'ls'",false],["zsh -lc 'rg \"git push\" docs'",false]
]) test('exec approval through '+JSON.stringify(cmd),()=>{
  const page=permissionPage()
  const item={requestId:'r',raw:{requestId:'r',toolName,input:{cmd,cwd:'/work',environmentId:'local'},suggestions:[{destination:'session'}]}}
  assert.equal(Boolean(page.permissionRiskText(item)),risk)
  assert.equal(page.permissionCanAlwaysAllow(item),!risk)
  page.handlePermissionDecision(item,'allow-once')
  if(risk){
    assert.equal(page.resolved.length,0)
    assert.equal(page.permissionIsArmed(item),true)
    page.handlePermissionDecision(item,'allow-once')
  }
  assert.equal(page.resolved.length,1)
})
