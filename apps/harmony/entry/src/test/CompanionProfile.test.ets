import { describe, expect, it } from '@ohos/hypium';
import { companionEditorSections, loadCompanionProfile, parseCompanionProfileData, profileFormDirty } from '../main/ets/core/tasks/CompanionProfile';
import { readObj, readStr, recordOrEmpty } from '../main/ets/core/tasks/TaskModels';

export default function companionProfileTests(): void {
  describe('companionProfile', (): void => {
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
