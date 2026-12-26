// Tier 1: #14390/#14777/#15815. Exercise the production reader and display projection.
// Minimal failures: an unknown model quota, two accounts, and a different model's exhausted limit.
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import test from 'node:test';
const root = new URL('../entry/src/main/ets/', import.meta.url);
const read = path => readFileSync(new URL(path, root), 'utf8').replace(/^import .*$/gm, '').replace(/^export /gm, '');
const helpers = {
  readNum: (r,k,d) => typeof r[k] === 'number' ? r[k] : d,
  readStr: (r,k) => typeof r[k] === 'string' ? r[k] : '',
  readObj: (r,k) => r[k] && typeof r[k] === 'object' ? r[k] : {},
  recordOrEmpty: r => r && typeof r === 'object' ? r : {},
};
const code = stripTypeScriptTypes(read('core/messages/AccountUsage.ets') + read('core/messages/ModelQuotaPool.ets') + read('core/messages/ModelPickerQuota.ets'));
const api = Function(...Object.keys(helpers), code + ';return {readModelPickerQuotas,modelQuotaLine};')(...Object.values(helpers));
const now = 1800000000000, reset = now / 1000 + 3600;
const option = {id:'claude-fable-5-2',label:'Fable 5.2',providerId:'anthropic',agentDeviceId:'',subscription:true};
const account = (id, used, extra={}) => ({id, usage:{claude:{fiveHour:{utilization:used,resetsAt:reset},...extra}}});
async function quotas(accounts) {
  let calls = 0;
  const values = await api.readModelPickerQuotas('pc',[option, {...option,id:'other'}],async () => {
    calls++; return {providerId:'anthropic',boundAccountId:'a',accounts};
  });
  assert.equal(calls,1);return values;
}
test('multiple accounts use their average rather than the host bound account',async()=>{
  const values = await quotas([account('a',100),account('b',0)]);
  assert.equal(api.modelQuotaLine(option,'pc',values,now),'剩余 50%');
});
test('current model includes its scoped limit and ignores another model',async()=>{
  const values = await quotas([account('a',10,{scoped:[
    {modelId:'claude-opus-4',modelDisplayName:'Opus',utilization:100,resetsAt:reset},
    {modelId:option.id,modelDisplayName:'Fable 5.2',utilization:40,resetsAt:reset},
  ]})]);
  assert.equal(api.modelQuotaLine(option,'pc',values,now),`剩余 60% · 尽情用 · 账号 · ${new Date(reset*1000).toLocaleString()} 重置`);
});
test('unknown and expired readings stay unknown; valid exhaustion stays zero',async()=>{
  for (const accounts of [[{id:'a',usage:{}}],[account('a',100,{fiveHour:{utilization:100,resetsAt:now/1000-1}})]]) {
    assert.equal(api.modelQuotaLine(option,'pc',await quotas(accounts),now),'');
  }
  assert.equal(api.modelQuotaLine(option,'pc',await quotas([account('a',100)]),now),'剩余 0%');
});
test('paused accounts do not dilute a multi-account source',async()=>{
  const values=await quotas([account('a',20),{...account('b',100),paused:true}]);
  assert.equal(api.modelQuotaLine(option,'pc',values,now),'剩余 80%');
});
const routeCode = stripTypeScriptTypes(read('core/model-routing/ModelRoutingModels.ets'));
const routes = Function(...Object.keys(helpers),routeCode+';return {routeDefaultEffort,routeEffortOverride,parseModelRoutingCatalog};')(...Object.values(helpers));
test('route default display and explicit override remain separate',()=>{
  const route={routeEffort:'high',effort:'low',candidateEfforts:[]};
  assert.equal(routes.routeDefaultEffort(route),'high');
  assert.equal(routes.routeEffortOverride(route,'high'),'');
  route.candidateEfforts=['low','high'];
  assert.equal(routes.routeEffortOverride(route,'high'),'high');
});

// Tier 1: a route's merged seed used to be mistaken for its bound account.
const routeApi = Function(...Object.keys(helpers),'ComposerModelOption','ModelQuotaCopy','ModelPickerQuota','ModelQuotaSummary',
  'QuotaMemberReading','ModelQuotaExpiry','averageModelQuota','modelQuotaKey','modelQuotaSummaryLine','projectModelQuota',
  stripTypeScriptTypes(read('core/model-routing/ModelRouteQuota.ets').replace(/^\s*projectModelQuota.*$/gm,''))
  + ';return {projectModelRouteQuota,readModelRouteQuotas};');
const fullQuota = Function(...Object.keys(helpers),code + ';return {ModelQuotaCopy,ModelPickerQuota,ModelQuotaSummary,QuotaMemberReading,ModelQuotaExpiry,averageModelQuota,modelQuotaKey,modelQuotaSummaryLine,projectModelQuota};')(...Object.values(helpers));
const mixed = routeApi(...Object.values(helpers),class {},fullQuota.ModelQuotaCopy,fullQuota.ModelPickerQuota,fullQuota.ModelQuotaSummary,
  fullQuota.QuotaMemberReading,fullQuota.ModelQuotaExpiry,fullQuota.averageModelQuota,fullQuota.modelQuotaKey,fullQuota.modelQuotaSummaryLine,fullQuota.projectModelQuota);
const candidate = (provider,model,accountId='') => ({providerId:provider,model,accountId,agentDeviceId:'',mergedRouteId:'',mergedModel:''});
test('merged route counts providers once and only its selected accounts',async()=>{
  const pools=await quotas([account('a',100),account('b',0),account('not-in-route',0)]);
  const row={id:'expanded',name:'Fable 5.2',parentId:'merged',candidates:[candidate('anthropic',option.id,'a'),candidate('anthropic',option.id,'b')]};
  const catalog={routes:[],expandedRoutes:[row],sourceRoutes:[{id:'merged',sources:[]}]};
  assert.equal(mixed.projectModelRouteQuota(row,catalog,'pc',pools,now).left,50);
});
test('a missing merged model stays unknown instead of using its seed account',async()=>{
  const row={id:'user',name:'Quick',parentId:'',candidates:[{...candidate('anthropic',option.id,'a'),mergedRouteId:'missing',mergedModel:'fable'}]};
  assert.equal(mixed.projectModelRouteQuota(row,{expandedRoutes:[],sourceRoutes:[]},'pc',await quotas([account('a',100)]),now).left,null);
});
test('passive snapshots are read only for unreadable members and expired samples are excluded',async()=>{
  const row={id:'expanded',name:'Fable',parentId:'merged',candidates:[candidate('plugin:remote',option.id)]};
  const catalog={routes:[],expandedRoutes:[row],sourceRoutes:[]};
  const requested=new Set();let calls=0;
  const samples=await mixed.readModelRouteQuotas('pc',catalog,[],requested,async (device,channel,args)=>{
    calls++;assert.equal(channel,'model-groups:resolve');assert.deepEqual(args[0],{selection:{type:'route',id:'expanded'},dryRun:true,cachedQuota:true,passiveQuota:true});
    return {trace:[{providerId:'plugin:remote',model:option.id,quota:{usedPercent:40,resetAtMs:now+1000}}]};
  });
  assert.equal(mixed.projectModelRouteQuota(row,catalog,'pc',samples,now).left,60);
  assert.equal(mixed.projectModelRouteQuota(row,catalog,'pc',samples,now+1000).left,null);
  await mixed.readModelRouteQuotas('pc',catalog,samples,requested,async()=>{calls++;});assert.equal(calls,1);
});

// Tier 1: catalog names survive cold start while provider/account ownership stays exact.
const cacheCode=stripTypeScriptTypes(read('core/tasks/ModelDisplayNameCache.ets'));
const Cache=Function(cacheCode+';return ModelDisplayNameCache;')();
test('friendly names survive cold start, stay source-scoped, and clear on account change',async()=>{
  const disk=new Map(), storage={get:async(k,d)=>disk.get(k)??d,set:async(k,v)=>{disk.set(k,v);}};
  const cache=new Cache(storage);await cache.setAccountScope('owner');
  cache.record('pc','codex',[{id:'wire/id',label:'Friendly',providerId:'p',agentDeviceId:''}]);await cache.writes;
  const cold=new Cache(storage);await cold.setAccountScope('owner');
  assert.equal(cold.read('pc','p','codex','wire/id'),'Friendly');
  assert.equal(cold.read('pc','other','codex','wire/id'),'');
  assert.equal(cold.read('other','p','codex','wire/id'),'');
  await cold.setAccountScope('other-owner');assert.equal(cold.read('pc','p','codex','wire/id'),'');
  await cold.setAccountScope('owner');assert.equal(cold.read('pc','p','codex','wire/id'),'');
});

test('raw host candidate efforts retain the difference between follow-route and explicit default',()=>{
  const catalog=routes.parseModelRoutingCatalog({routes:[{id:'r',name:'Route',effort:'high',candidates:[
    {...candidate('anthropic','fable'),agentKind:'cc',effort:'low'},
    {...candidate('openai','gpt'),agentKind:'codex',effort:'high'},
  ]}]});
  assert.equal(routes.routeDefaultEffort(catalog.routes[0]),'high');
  assert.equal(routes.routeEffortOverride(catalog.routes[0],'high'),'high');
});
test('cached names are only borrowed while the catalog is pending',async()=>{
  const cache=new Cache({get:async()=> '[]',set:async()=>{}});await cache.setAccountScope('owner');
  cache.record('pc','codex',[{id:'wire',label:'Friendly',providerId:'p',agentDeviceId:''}]);
  assert.equal(cache.display('pc','p','codex','wire','',true),'Friendly');
  assert.equal(cache.display('pc','p','codex','wire','',false),'wire');
  assert.equal(cache.display('pc','p','codex','wire','Authoritative',true),'Authoritative');
});

test('a simultaneous catalog refresh does not invalidate an in-flight quota read',async()=>{
  const source=readFileSync(new URL('pages/NewSessionPage.ets',root),'utf8');
  const start=source.indexOf('  private async refreshModelQuotas()');
  const method=source.slice(start,source.indexOf('\n  }',start)+4);
  let release;const pending=new Promise(resolve=>{release=resolve;});
  const app={auth:{cacheAccountId:'owner'},modelRouting:{load:async()=>{},snapshot:()=>({catalog:null})},
    openLink:async()=>{},client:{invoke:async()=>{await pending;return {providerId:'anthropic',accounts:[account('a',20)]};}}};
  const Page=Function('AppServices','readModelPickerQuotas','readModelRouteQuotas','modelQuotaKey','DlInvokeOptions','unwrapInvokeResult',
    stripTypeScriptTypes('class Page {'+method+'}')+';return Page')({instance:app},api.readModelPickerQuotas,async()=>[],fullQuota.modelQuotaKey,class{},v=>v);
  const page=Object.assign(new Page(),{modelQuotaGeneration:0,selectedDeviceId:'pc',pageActive:true,composerModelPopupOpen:true,
    modelQuotaRequested:new Set(),modelQuotaValues:[],visibleModelOptions:()=>[option]});
  const first=page.refreshModelQuotas();await Promise.resolve();await Promise.resolve();
  const second=page.refreshModelQuotas();await second;release();await first;
  assert.equal(page.modelQuotaValues.length,1);
});
