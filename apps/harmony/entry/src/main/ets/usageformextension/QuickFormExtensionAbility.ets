import { Want } from '@kit.AbilityKit';
import { formBindingData, FormExtensionAbility, formInfo } from '@kit.FormKit';

export default class QuickFormExtensionAbility extends FormExtensionAbility {
  onAddForm(want: Want): formBindingData.FormBindingData {
    const id = want.parameters?.[formInfo.FormParam.IDENTITY_KEY];
    const data: Record<string, Object> = { 'formId': id as string };
    return formBindingData.createFormBindingData(JSON.stringify(data));
  }
}
