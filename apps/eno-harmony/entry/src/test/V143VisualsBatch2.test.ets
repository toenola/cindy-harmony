import { classifyAskUserContent } from '../main/ets/core/interactions/AskUserQuestions';
import { estimatedQuestionLead, longReplyTarget, replyQuestionIndex } from '../main/ets/pages/TaskScrollState';
import { describe, expect, it } from '@ohos/hypium';
import { RemoteImageRef } from '../main/ets/core/attachments/AttachmentModels';
import { agentNetRejectionNoticeShown, agentNetRejoinSheetMode } from '../main/ets/core/device-link/AgentNetRejectionPresentation';
import { RenderItem, RenderMessageItem, RenderWorkGroupItem } from '../main/ets/core/messages/MessageRender';
import { forwardedRequestPreviewText } from '../main/ets/core/messages/MessageSourcePresentation';
import { QuestionEntry, currentQuestionClientId, deriveQuestionEntries, filterQuestionEntries, questionPreviewLine,
  questionSourcesMixed } from '../main/ets/core/messages/QuestionNavigation';
import { galleryDestination, galleryDrag, UserImageNaturalSize, resolveUserImageTileGeometry, userImageTileHeight } from '../main/ets/core/messages/UserImageStrip';
import { hostProjectSymbolNames, hostSupportsProjectIcon, parseProjectSymbolIcon, projectSymbolFilled,
  projectSymbolShowsAccent } from '../main/ets/core/projects/ProjectSymbolPaths';
import { SETTINGS_CATEGORIES, settingsCategoryOwnsScroll, settingsCategoryTitleKey, settingsInitialCategory,
  settingsReturnsToCategory, settingsSplitLayout } from '../main/ets/core/settings/SettingsCategories';
import { TaskStore } from '../main/ets/core/tasks/TaskStore';
import { CachedTaskListDevice } from '../main/ets/core/tasks/TaskListSnapshotStore';
import { deviceDirectoryCoverage, DeviceView, RemoteMessage, RemoteSession } from '../main/ets/core/tasks/TaskModels';
import { AllComputersUsageView, UsageAccountRow, UsageBalanceItem, UsageComputer, UsageComputerPlanSection,
  UsageComputerState, UsageProviderBalanceItem, usageComputers, buildAllComputersUsageView, usageAccountRows } from '../main/ets/core/usage/AllComputersUsage';
import { UsageSnapshot, UsageSource, parseUsageSnapshot } from '../main/ets/core/usage/UsageDashboard';
import { resolveTaskRowRightSlots, taskRightStatusLabelKey } from '../main/ets/pages/TaskListPresentation';

function naturalSize(width: number, height: number): UserImageNaturalSize {
  const size = new UserImageNaturalSize();
  size.width = width;
  size.height = height;
  return size;
}

function meta(json: string): Record<string, Object> {
  return JSON.parse(json) as Record<string, Object>;
}

function userItem(key: string, body: string, agentMeta: Record<string, Object> = meta('{}')): RenderMessageItem {
  const message = new RemoteMessage();
  message.id = key;
  message.clientId = 'c-' + key;
  message.role = 'user';
  message.agentMeta = agentMeta;
  const item = new RenderMessageItem();
  item.type = 'message';
  item.key = key;
  item.kind = 'user';
  item.body = body;
  item.message = message;
  return item;
}

function assistantItem(key: string): RenderMessageItem {
  const message = new RemoteMessage();
  message.id = key;
  message.role = 'assistant';
  const item = new RenderMessageItem();
  item.type = 'message';
  item.key = key;
  item.kind = 'assistant';
  item.body = 'answer';
  item.message = message;
  return item;
}

function imageRef(name: string): RemoteImageRef {
  const image = new RemoteImageRef();
  image.originalName = name;
  return image;
}

function subscription(id: string, stale: boolean = false): UsageSource {
  const source = new UsageSource();
  source.id = id;
  source.kind = 'subscription';
  source.name = id;
  source.stale = stale;
  return source;
}

function balance(id: string, value: string): UsageSource {
  const source = new UsageSource();
  source.id = id;
  source.kind = 'balance';
  source.name = id;
  source.value = value;
  return source;
}

function snapshot(updatedAtMs: number, scope: string, sources: UsageSource[]): UsageSnapshot {
  const value = new UsageSnapshot();
  value.generatedAtMs = updatedAtMs;
  value.updatedAtMs = updatedAtMs;
  value.scope = scope;
  value.sources = sources;
  return value;
}

function computer(id: string): UsageComputer {
  const value = new UsageComputer();
  value.id = id;
  value.name = 'Mac ' + id;
  return value;
}

function snapshotState(value: UsageSnapshot): UsageComputerState {
  const state = new UsageComputerState();
  state.kind = 'snapshot';
  state.snapshot = value;
  state.receivedAtMs = 1;
  return state;
}

function outdatedState(): UsageComputerState {
  const state = new UsageComputerState();
  state.kind = 'update-desktop';
  return state;
}

function questionFixture(): RenderItem[] {
  const own = userItem('m1', '> quoted line\nfirst  line\nsecond line');
  const steer = userItem('m2', 'steer text', meta('{"delivery":"steer"}'));
  const automation = userItem('m3', 'scheduled run\nmore', meta('{"origin":{"kind":"orca","scheduleId":"daily"}}'));
  const hookOwner = userItem('m4', 'raw hook', meta('{"origin":{"kind":"scheduler","scheduleId":"hook:slack"},'
    + '"hookSource":{"im":"feishu","userText":"from owner","origin":{"sender":{"isOwner":true,"name":"Lin"}}}}'));
  const imageOnly = userItem('m5', '');
  imageOnly.images = [imageRef('shot.png')];
  const synthetic = userItem('m6', 'trigger');
  if (synthetic.message !== undefined) synthetic.message.isSyntheticTrigger = true;
  return [own, assistantItem('a1'), steer, automation, assistantItem('a2'), hookOwner, imageOnly, synthetic];
}

export default function v143VisualsBatch2Tests(): void {
  describe('v143VisualsBatch2', () => {
    it('pagesOnlyBeyondHalfAndResistsOutsideGallery', 0, () => {
      expect(galleryDestination(-180, 1, 3, 360)).assertEqual(1);
      expect(galleryDestination(-181, 1, 3, 360)).assertEqual(2);
      expect(galleryDestination(181, 1, 3, 360)).assertEqual(0);
      expect(galleryDrag(360, 0, 3, 360)).assertEqual(90);
      expect(galleryDrag(-360, 2, 3, 360)).assertEqual(-90);
      expect(galleryDrag(-180, 0, 3, 360)).assertEqual(-180);
    });

    it('sizesUserImageRowsByCount', 0, () => {
      expect(userImageTileHeight(1)).assertEqual(176);
      expect(userImageTileHeight(2)).assertEqual(132);
      expect(userImageTileHeight(3)).assertEqual(104);
      expect(userImageTileHeight(4)).assertEqual(104);
    });

    it('usesDefaultRatioBeforeImageLoads', 0, () => {
      const geometry = resolveUserImageTileGeometry(undefined, 132);
      expect(geometry.width).assertEqual(176);
      expect(geometry.height).assertEqual(132);
      expect(geometry.fit).assertEqual('cover');
    });

    it('clampsWideAndTallImages', 0, () => {
      const wide = resolveUserImageTileGeometry(naturalSize(5000, 1000), 176);
      expect(wide.width).assertEqual(422);
      expect(wide.anchor).assertEqual('center');
      const tall = resolveUserImageTileGeometry(naturalSize(400, 2000), 176);
      expect(tall.width).assertEqual(123);
      expect(tall.anchor).assertEqual('top');
      expect(tall.contentHeight).assertEqual(615);
    });

    it('keepsSmallImagesAtNaturalSize', 0, () => {
      const geometry = resolveUserImageTileGeometry(naturalSize(40, 30), 104);
      expect(geometry.fit).assertEqual('natural');
      expect(geometry.width).assertEqual(139);
      expect(geometry.imageWidth).assertEqual(40);
      expect(geometry.imageHeight).assertEqual(30);
    });

    it('placesTaskStatusOnPreviewRow', 0, () => {
      const withPreview = resolveTaskRowRightSlots('running', true);
      expect(withPreview.statusRow).assertEqual('preview');
      expect(withPreview.showTitleTime).assertTrue();
      const runningOnly = resolveTaskRowRightSlots('running', false);
      expect(runningOnly.statusRow).assertEqual('title');
      expect(runningOnly.showTitleTime).assertFalse();
      expect(resolveTaskRowRightSlots('time', false).showTitleTime).assertTrue();
      expect(taskRightStatusLabelKey('waiting')).assertEqual('v143_ui_status_waiting');
      expect(taskRightStatusLabelKey('time')).assertEqual('');
    });

    it('gatesBrandProjectSymbolsBySettingsVersion', 0, () => {
      expect(parseProjectSymbolIcon('symbol:CindyMark')?.color).assertEqual('');
      expect(parseProjectSymbolIcon('symbol:CindyMark:blue')?.color).assertEqual('blue');
      expect(parseProjectSymbolIcon('symbol:Unknown')).assertNull();
      expect(hostProjectSymbolNames(9).indexOf('CindyMark')).assertEqual(-1);
      expect(hostProjectSymbolNames(10).indexOf('BrandArrow') >= 0).assertTrue();
      expect(hostSupportsProjectIcon('symbol:BrandArrow', 9)).assertFalse();
      expect(hostSupportsProjectIcon('symbol:BrandArrow', 10)).assertTrue();
      expect(hostSupportsProjectIcon('emoji:x', 1)).assertTrue();
      expect(projectSymbolFilled('CindyMark')).assertTrue();
      expect(projectSymbolShowsAccent('CindyMark', 'default')).assertTrue();
      expect(projectSymbolShowsAccent('CindyMark', 'blue')).assertFalse();
    });

    it('anchorsOnlyMeasuredQuestionsThatLeaveRoomForTheReply', 0, () => {
      const rows: RenderItem[] = [userItem('u', 'question'), assistantItem('a')];
      expect(replyQuestionIndex(rows, 1)).assertEqual(0);
      expect(longReplyTarget(1, 0, estimatedQuestionLead(rows, 0, 1), 600, 500)).assertEqual(0);
      const work = new RenderWorkGroupItem(); work.type = 'work_group'; work.key = 'work';
      const grouped: RenderItem[] = [rows[0], work, rows[1]];
      expect(estimatedQuestionLead(grouped, 0, 2) > 0).assertTrue();
      expect(estimatedQuestionLead(grouped, 0, 2, ['work'])).assertEqual(0);
      work.isStreaming = true; expect(estimatedQuestionLead(grouped, 0, 2)).assertEqual(0);
      expect(longReplyTarget(1, 0, 100, 200, 500)).assertEqual(-1);
      expect(longReplyTarget(1, 0, 100, 400, 500)).assertEqual(0);
      expect(longReplyTarget(1, 0, 365, 600, 500)).assertEqual(1);
      expect(longReplyTarget(1, 0, 0, 600, 500)).assertEqual(1);
    });
    it('navigatesOnceToAnsweredCardAndOmitsCollapsedTimer', 0, () => {
      const card = assistantItem('card');
      const content = meta('{"status":"answered","requestId":"r","questions":[{"id":"a","question":"A"},{"id":"b","question":"B"}],"answers":{"b":"Blue","a":"Red"}}');
      const message = new RemoteMessage();
      message.role = 'ask_user'; message.content = content; message.clientId = 'answer';
      card.message = message; card.askHistoryCard = classifyAskUserContent(content);
      const timer = userItem('timer', 'run', meta('{"origin":{"kind":"scheduler","scheduleId":"daily"}}'));
      const entries = deriveQuestionEntries([timer, card, card]);
      expect(entries.length).assertEqual(1);
      expect(entries[0].rowKey).assertEqual('card');
      expect(entries[0].preview).assertEqual('Red · Blue');
      const reply = userItem('sent', 'answer');
      if (reply.message && card.askHistoryCard && timer.message) {
        timer.message.automationOrigin = true; timer.message.agentMeta = meta('{}');
        for (const id of ['r', 'async-question:abc:0']) {
          card.askHistoryCard.requestId = id;
          for (const suffix of ['', ':digest']) {
            reply.message.clientId = 'question-reply:' + id + suffix;
            const rows = deriveQuestionEntries([timer, card, reply]);
            expect(rows.length).assertEqual(1); expect(rows[0].rowKey).assertEqual('sent');
          }
        }
        card.askHistoryCard.withdrawalReason = 'closed';
        expect(deriveQuestionEntries([card]).length).assertEqual(0);
      }
    });
    it('projectsQuestionsFromUserTurns', 0, () => {
      const questions = deriveQuestionEntries(questionFixture());
      expect(questions.map((question: QuestionEntry): string => question.rowKey).join(',')).assertEqual('m1,m3,m4,m5');
      expect(questions[0].preview).assertEqual('first line second line');
      expect(questions[0].isOwn).assertTrue();
      expect(questions[1].isOwn).assertFalse();
      expect(questions[1].sourceKind).assertEqual('automation');
      expect(questions[1].preview).assertEqual('scheduled run');
      expect(questions[2].isOwn).assertTrue();
      expect(questions[2].preview).assertEqual('from owner');
      expect(questions[3].attachmentKind).assertEqual('image');
      expect(questions[3].preview).assertEqual('shot.png');
    });

    it('keepsQuestionKeysUnique', 0, () => {
      const first = userItem('d1', 'first ask');
      const replay = userItem('d2', 'same turn replayed');
      if (replay.message !== undefined) replay.message.clientId = 'c-d1';
      const items: RenderItem[] = questionFixture().concat([first, replay, userItem('d3', 'third ask')]);
      const keys = deriveQuestionEntries(items).map((question: QuestionEntry): string => question.clientId);
      expect(new Set<string>(keys).size).assertEqual(keys.length);
      expect(keys.length).assertEqual(6);
      expect(keys.indexOf('c-d1') >= 0 && keys.indexOf('c-d3') >= 0).assertTrue();
    });

    it('stripsComposerQuoteMarker', 0, () => {
      expect(questionPreviewLine('> <!-- cindy-composer-quote -->\n> cited\nmine', true)).assertEqual('mine');
      expect(questionPreviewLine('> only quote', false)).assertEqual('only quote');
    });

    it('findsCurrentQuestionFromReadingAnchor', 0, () => {
      const items = questionFixture();
      const questions = deriveQuestionEntries(items);
      expect(currentQuestionClientId(questions, items, 4, false)).assertEqual('c-m3');
      expect(currentQuestionClientId(questions, items, 1, false)).assertEqual('c-m1');
      expect(currentQuestionClientId(questions, items, 1, true)).assertEqual('c-m5');
      expect(currentQuestionClientId([], items, 1, false)).assertEqual('');
    });

    it('filtersMixedQuestionsToOwn', 0, () => {
      const questions = deriveQuestionEntries(questionFixture());
      expect(questionSourcesMixed(questions)).assertTrue();
      expect(filterQuestionEntries(questions, true).length).assertEqual(3);
      expect(filterQuestionEntries(questions, false).length).assertEqual(4);
      const ownOnly = questions.filter((question: QuestionEntry): boolean => question.isOwn);
      expect(filterQuestionEntries(ownOnly, true).length).assertEqual(3);
    });

    it('previewsForwardedRequestSupplement', 0, () => {
      const body = '[Source] Task A\nUser’s original words:"hello"\nAgent supplement:"look here"';
      expect(forwardedRequestPreviewText(body)).assertEqual('look here');
      expect(forwardedRequestPreviewText('plain')).assertEqual('plain');
    });

    it('keepsColdStartComputerAndSessionsUntilCompleteRouteDirectory', 0, () => {
      const store = new TaskStore();
      const cached = new CachedTaskListDevice();
      cached.deviceId = 'b';
      cached.sessions = [new RemoteSession()];
      store.hydrateTaskListSnapshot([cached]);
      const a = new DeviceView();
      a.deviceId = 'a';
      a.platform = 'darwin';
      a.remoteControlKnown = true;
      a.remoteControlEnabled = true;
      const response: Record<string, Object> = { 'devices': [a], 'partial': true };
      const partial = deviceDirectoryCoverage(response, [a], false, true);
      store.mergeServerDevices([a], true, partial.route, partial.account);
      expect(store.deviceList.length).assertEqual(2);
      expect(store.getSessions('b').length).assertEqual(1);
      expect(usageComputers(store.usageDevices, []).some((row: UsageComputer): boolean => row.id === 'b')).assertTrue();
      response['partial'] = false;
      expect(deviceDirectoryCoverage(response, [a], false, false).route).assertFalse();
      const complete = deviceDirectoryCoverage(response, [a], false, true);
      expect(complete.account).assertTrue();
      store.mergeServerDevices([a], true, complete.route, complete.account);
      expect(store.deviceList.length).assertEqual(1);
      expect(store.getSessions('b').length).assertEqual(0);
    });

    it('prunesDeletedCachedComputersOnCustomRoutesWithoutReplacingAccountUsage', 0, () => {
      const store = new TaskStore();
      const cached = new CachedTaskListDevice();
      cached.deviceId = 'removed';
      cached.sessions = [new RemoteSession()];
      store.hydrateTaskListSnapshot([cached]);
      const known = new DeviceView();
      known.deviceId = 'known';
      known.platform = 'linux';
      known.remoteControlKnown = true;
      known.remoteControlEnabled = true;
      store.mergeServerDevices([known], true, false);
      const rows: DeviceView[] = [];
      const encrypted: Record<string, Object> = { 'devices': rows, 'encryptedOnly': true };
      expect(deviceDirectoryCoverage(encrypted, rows, false, true).route).assertTrue();
      expect(deviceDirectoryCoverage(encrypted, rows, false, true).account).assertFalse();
      const coverage = deviceDirectoryCoverage(rows, rows, true, true);
      expect(coverage.account).assertFalse();
      store.mergeServerDevices(rows, true, coverage.route, coverage.account);
      expect(store.getSessions('removed').length).assertEqual(0);
      expect(store.deviceList.length).assertEqual(1);
      expect(store.usageDevices[0].deviceId).assertEqual('known');
    });

    it('retains_usage_on_partial_directory_only_until_removal_or_revocation', 0, () => {
      const store = new TaskStore();
      const a = new DeviceView(), b = new DeviceView();
      a.deviceId = 'a'; b.deviceId = 'b';
      for (const row of [a, b]) {
        row.platform = 'darwin'; row.online = true; row.remoteControlKnown = true; row.remoteControlEnabled = true;
      }
      store.mergeServerDevices([a, b]);
      store.mergeServerDevices([a], true, false);
      const retained = usageComputers(store.usageDevices, []);
      expect(retained.some((row: UsageComputer): boolean => row.id === 'b')).assertTrue();
      const states = new Map<string, UsageComputerState>();
      states.set('b', snapshotState(snapshot(100, 'all', [subscription('plan'), balance('api', '$3')])));
      expect(buildAllComputersUsageView(retained, states).balances[0].source.value).assertEqual('$3');
      store.mergeServerDevices([a]);
      expect(usageComputers(store.usageDevices, retained).length).assertEqual(1);
      store.mergeServerDevices([a, b]);
      b.remoteControlEnabled = false;
      store.mergeServerDevices([b], true, false);
      expect(usageComputers(store.usageDevices, retained).length).assertEqual(1);
    });
    it('aggregatesUsageAcrossComputers', 0, () => {
      const states = new Map<string, UsageComputerState>();
      states.set('a', snapshotState(snapshot(100, 'local', [subscription('claude'), subscription('share:1'),
        balance('cindy', '$5'), balance('openrouter', '$3')])));
      states.set('b', snapshotState(snapshot(200, 'all', [subscription('share:1'), subscription('remote:a:claude'),
        balance('openrouter', '$4'), balance('cindy', '$6')])));
      states.set('c', outdatedState());
      const view: AllComputersUsageView = buildAllComputersUsageView(
        [computer('a'), computer('b'), computer('c'), computer('d')], states);
      expect(view.snapshotCount).assertEqual(2);
      expect(view.planSections.map((section: UsageComputerPlanSection): string =>
        section.deviceId + '=' + section.sources.map((source: UsageSource): string => source.id).join('+')).join(','))
        .assertEqual('a=claude,b=share:1');
      expect(view.tokenDeviceId).assertEqual('b');
      expect(view.outdatedDevices[0].id).assertEqual('c');
      expect(view.waitingDevices[0].id).assertEqual('d');
      expect(view.balances.map((item: UsageBalanceItem): string => item.key + '=' + item.source.value).join(','))
        .assertEqual('cindy=$6,a:openrouter=$3,b:openrouter=$4');
      expect(view.balances[1].disambiguateDevice).assertTrue();
      expect(view.latestUpdatedAtMs).assertEqual(200);
    });

    it('listsProviderBalancesByComputerAndCurrencyAndStaysEmptyForOlderComputers', 0, () => {
      const read = (balances: string): UsageSnapshot => parseUsageSnapshot(JSON.parse(
        '{"version":1,"sources":[],"usage":{"days":[],"daily":[]}' + balances + '}') as Object) as UsageSnapshot;
      const rows = ',"providerBalances":[{"providerId":"ds","name":"DeepSeek","currency":"USD","totalBalance":"0","fetchedAtMs":5},'
        + '{"providerId":"ds","name":"DeepSeek","currency":"CNY","totalBalance":"8.20","fetchedAtMs":6}]';
      const states = new Map<string, UsageComputerState>();
      states.set('a', snapshotState(read(rows)));
      states.set('b', snapshotState(read(rows)));
      states.set('c', snapshotState(read('')));
      const view = buildAllComputersUsageView([computer('a'), computer('b'), computer('c')], states);
      expect(view.providerBalances.map((item: UsageProviderBalanceItem): string => [item.balance.name, item.deviceName,
        item.balance.currency, item.balance.totalBalance, String(item.balance.fetchedAtMs)].join(' ')).join(','))
        .assertEqual('DeepSeek Mac a USD 0 5,DeepSeek Mac a CNY 8.20 6,DeepSeek Mac b USD 0 5,DeepSeek Mac b CNY 8.20 6');
      expect(view.balances.length).assertEqual(0);
    });

    it('mergesEveryComputerIntoOneAccountListAndNamesTheComputerOnlyForSameNames', 0, () => {
      const states = new Map<string, UsageComputerState>();
      states.set('a', snapshotState(snapshot(100, 'local', [subscription('claude'), subscription('share:1'), subscription('kimi')])));
      states.set('b', snapshotState(snapshot(200, 'all', [subscription('claude'), subscription('share:1'),
        subscription('remote:a:claude'), subscription('remote:c:codex')])));
      const computers = [computer('a'), computer('b'), computer('c')];
      const rows = usageAccountRows(buildAllComputersUsageView(computers, states), computers);
      expect(rows.map((row: UsageAccountRow): string => row.key + (row.sameName ? '@' + row.deviceName : '')).join(','))
        .assertEqual('a:claude@Mac a,a:kimi,b:claude@Mac b,b:share:1,b:remote:c:codex');
      expect(rows[4].deviceName).assertEqual('Mac c');
    });

    it('splitsSettingsOnWideWindows', 0, () => {
      expect(settingsSplitLayout(599)).assertFalse();
      expect(settingsSplitLayout(600)).assertTrue();
      expect(settingsCategoryTitleKey('voice')).assertEqual('v143_ui_settings_voice');
      expect(settingsCategoryTitleKey('unknown')).assertEqual('');
      expect(settingsInitialCategory(true)).assertEqual('connection');
      expect(settingsInitialCategory(false)).assertEqual('usage');
      expect(settingsReturnsToCategory('voice')).assertTrue();
      expect(settingsReturnsToCategory('')).assertFalse();
    });

    it('keeps account switching in the first group with the standard category title and scroll', 0, () => {
      expect(settingsCategoryTitleKey('accounts')).assertEqual('acct_switch');
      expect(settingsReturnsToCategory('accounts')).assertTrue();
      expect(settingsCategoryOwnsScroll('accounts')).assertFalse();
      expect(SETTINGS_CATEGORIES.includes('accounts')).assertFalse();
    });

    it('listsEverySettingsGroupAsCategory', 0, () => {
      expect(SETTINGS_CATEGORIES.join(',')).assertEqual(
        'usage,notifications,appearance,voice,general,connection,sharing,about,developer');
      expect(settingsCategoryTitleKey('general')).assertEqual('v143_ui_settings_general');
      expect(settingsCategoryTitleKey('sharing')).assertEqual('v143_ui_settings_sharing');
      expect(settingsCategoryTitleKey('developer')).assertEqual('v143_ui_settings_developer');
      expect(settingsCategoryOwnsScroll('sharing')).assertTrue();
      expect(settingsCategoryOwnsScroll('developer')).assertFalse();
    });

    it('showsAgentNetRejectionOnlyForIdentityCodes', 0, () => {
      expect(agentNetRejectionNoticeShown('AGENT_NET_CLOSED_4401')).assertTrue();
      expect(agentNetRejectionNoticeShown('AGENT_NET_CLOSED_4403')).assertTrue();
      expect(agentNetRejectionNoticeShown('AGENT_NET_CLOSED_4410')).assertTrue();
      expect(agentNetRejectionNoticeShown('AGENT_NET_UPGRADE_403')).assertTrue();
      expect(agentNetRejectionNoticeShown('AGENT_NET_CLOSED_4409')).assertFalse();
      expect(agentNetRejectionNoticeShown('AGENT_NET_CLOSED_1006')).assertFalse();
      expect(agentNetRejectionNoticeShown('')).assertFalse();
    });

    it('reusesOpenJoinSheetForRejoin', 0, () => {
      expect(agentNetRejoinSheetMode('', true)).assertEqual('offer');
      expect(agentNetRejoinSheetMode('', false)).assertEqual('link');
      expect(agentNetRejoinSheetMode('current', false)).assertEqual('link');
      expect(agentNetRejoinSheetMode('link', true)).assertEqual('link');
      expect(agentNetRejoinSheetMode('offer', false)).assertEqual('offer');
    });
  });
}
