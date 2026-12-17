import { companionActionConfirmed, companionActionFailure, companionSettingsConflict, companionSettingsInput, companionSettingsExit, companionAutomationRollback } from '../main/ets/core/tasks/CompanionSettingsPolicy';
import { DlError } from '../main/ets/core/device-link/DlProtocol';
import { ProfileAction, ProfileField, ProfilePanel } from '../main/ets/core/tasks/CompanionProfile';
import { describe, expect, it } from '@ohos/hypium';
import { companionEditorSections, loadCompanionProfile, parseCompanionProfileData, profileFormDirty } from '../main/ets/core/tasks/CompanionProfile';
import { readObj, readStr, recordOrEmpty } from '../main/ets/core/tasks/TaskModels';

export default function companionProfileTests(): void {
  describe('companionProfile', (): void => {
    it('leaves a clean page without waiting for a read but blocks a write in flight', 0, (): void => {
      expect(companionSettingsExit(false, false, false)).assertEqual('leave');
      expect(companionSettingsExit(true, false, false)).assertEqual('blocked');
    });
    it('offers discard for a failed dirty save without selecting another submit', 0, (): void => {
      expect(companionSettingsExit(false, true, true)).assertEqual('save');
      expect(companionSettingsExit(false, true, false)).assertEqual('discard');
    });
    it('discards rather than opening a save confirmation when leaving a dirty permissions form', 0, (): void => {
      expect(companionSettingsExit(false, true, true, true)).assertEqual('discard');
      expect(companionSettingsExit(false, false, true, true)).assertEqual('leave');
    });
    it('restores the acknowledged automation value without making departure submit again', 0, (): void => {
      const panel = new ProfilePanel(); panel.id = 'automations'; panel.action = new ProfileAction();
      const field = new ProfileField(); field.id = 'routine'; panel.action.fields.push(field);
      panel.values['routine'] = true;
      const draft = companionAutomationRollback(panel); draft['routine'] = false;
      expect(profileFormDirty(panel, draft)).assertTrue();
      const restored = companionAutomationRollback(panel);
      expect(restored['routine']).assertEqual(true);
      expect(companionSettingsExit(false, profileFormDirty(panel, restored), true)).assertEqual('leave');
    });
    it('submits changed declared fields, including an explicitly cleared string', 0, (): void => {
      const panel = new ProfilePanel(); panel.action = new ProfileAction();
      const field = new ProfileField(); field.id = 'identity'; panel.action.fields.push(field);
      panel.values['identity'] = 'previous';
      const draft: Record<string, Object> = {}; draft['identity'] = ''; draft['unlisted'] = 'not sent';
      const input = companionSettingsInput(panel, draft);
      expect(Object.keys(input).join(',')).assertEqual('identity');
      expect(input['identity']).assertEqual('');
    });
    it('requires an exact delete name and separates an unconfirmed operation from rejection', 0, (): void => {
      const panel = new ProfilePanel(); panel.id = 'delete';
      const draft: Record<string, Object> = {}; draft['confirmName'] = 'Buddy ';
      expect(companionActionConfirmed(panel, draft, 'Buddy')).assertFalse();
      draft['confirmName'] = 'Buddy';
      expect(companionActionConfirmed(panel, draft, 'Buddy')).assertTrue();
      expect(companionActionFailure(new DlError('INVOKE_TIMEOUT', 'Timeout', true), true)).assertEqual('unconfirmed');
      expect(companionActionFailure(new DlError('PERMISSION_DENIED', 'Denied'), true)).assertEqual('delete-failed');
    });
    it('keeps edits scoped to the old revision after an action conflict', 0, (): void => {
      expect(companionActionFailure(new Error('[PRECONDITION_FAILED] changed'), false)).assertEqual('conflict');
      expect(companionSettingsConflict(true, 'r1', 'r2')).assertTrue();
      expect(companionSettingsConflict(false, 'r1', 'r2')).assertFalse();
      expect(companionSettingsConflict(true, 'r1', 'r1')).assertFalse();
    });
    it('reads a queried editor and preserves only typed declared form values and editor entries', 0, async (): Promise<void> => {
      const raw = recordOrEmpty(JSON.parse('{' +
        '"ref":{"collectionId":"teammates","kind":"bot","id":"settings:one/skills"},"display":{"title":"Skills"},"revision":"rev1",' +
        '"actions":[{"id":"save","label":"Save","fields":[{"id":"enabled","label":"Enabled","kind":"toggle"}]}],' +
        '"blocks":[{"id":"heading","title":"Skills","primitive":"markdown","fallbackMarkdown":""},' +
        '{"id":"entry","primitive":"list","fallbackMarkdown":"","data":{"entries":[{"id":"skill","title":{"fallback":"Skill","translations":{"zh-CN":"技能"}},"resourceId":"settings:one/skills/item"}]}},' +
        '{"id":"capability","primitive":"form","fallbackMarkdown":"","data":{"actionId":"save","values":{"enabled":false,"unlisted":"exclude"}}},' +
        '{"id":"bad","primitive":"form","fallbackMarkdown":"","data":{"actionId":"save","values":{"enabled":"false"}}}]}') as Object);
      const ref = readObj(raw, 'ref');
      const profile = await loadCompanionProfile(async (device: string, channel: string, request: Record<string, Object>): Promise<Object> => {
        expect(device).assertEqual('pc');
        expect(channel).assertEqual('maker:remote-resources:get');
        expect(readStr(request, 'query')).assertEqual('skill');
        expect(readStr(readObj(request, 'client'), 'locale')).assertEqual('zh-CN');
        return raw;
      }, 'pc', ref, 'zh-CN', ' skill ');
      expect(profile.revision).assertEqual('rev1');
      expect(profile.panels[1].entries[0].title).assertEqual('技能');
      expect(profile.panels[2].values['enabled']).assertEqual(false);
      expect(Object.keys(profile.panels[2].values).length).assertEqual(1);
      expect(profile.panels[3].action === undefined).assertTrue();
      expect(companionEditorSections(profile.panels).length).assertEqual(2);
      const edited: Record<string, Object> = {}; edited['enabled'] = true;
      expect(profileFormDirty(profile.panels[2], edited)).assertTrue();
      const other: Record<string, Object> = {}; other['collectionId'] = 'teammates'; other['kind'] = 'bot'; other['id'] = 'another';
      let rejected = false;
      try { parseCompanionProfileData(raw, other, 'zh-CN'); } catch (_) { rejected = true; }
      expect(rejected).assertTrue();
    });
  });
}
