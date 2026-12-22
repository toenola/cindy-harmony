import { describe, expect, it } from '@ohos/hypium';
import { canSupplementSingleAsk, encodeSingleAskAnswer, parseAskAnswerItems,
  restoreSingleAskSelection } from '../main/ets/core/interactions/AskUserQuestions';
import { AskUserDraft, InteractionStore } from '../main/ets/core/interactions/InteractionStore';
import { DeliveredFile, distinctShareNames, extractTurnFiles } from '../main/ets/core/messages/DeliveredFiles';
import { buildRenderItems, RenderItem, RenderToolMediaItem } from '../main/ets/core/messages/MessageRender';
import { parseMessage, RemoteMessage } from '../main/ets/core/tasks/TaskModels';

function message(id: string, role: string, content: Object, toolUseId: string = ''): RemoteMessage {
  const row: Record<string, Object> = {
    'id': id, 'clientId': id, 'sessionId': 'conversation', 'role': role,
    'content': content, 'toolUseId': toolUseId,
  };
  return parseMessage(row);
}

function fileNamed(name: string): DeliveredFile {
  const file = new DeliveredFile();
  file.name = name;
  return file;
}

export default function v167ConversationTests(): void {
  describe('V167Conversation', () => {
    it('restores a blocking single answer with the original option and supplemental text', 0, () => {
      const question = JSON.parse('{"question":"Where?","options":[{"label":"Local"},{"label":"Remote"}]}') as Record<string, Object>;
      const answer = encodeSingleAskAnswer('Remote', '  use staging  ', canSupplementSingleAsk(question, undefined));
      expect(answer).assertEqual('["Remote","use staging"]');
      const restored = restoreSingleAskSelection(answer, question, ['Local', 'Remote'], undefined);
      expect(restored.selectedLabels.join(',')).assertEqual('Remote');
      expect(restored.customInput).assertEqual('use staging');
      expect(parseAskAnswerItems(answer, question).join('|')).assertEqual('Remote|use staging');
      expect(canSupplementSingleAsk(question, 'withdrawn')).assertFalse();
      question['multiSelect'] = true;
      expect(canSupplementSingleAsk(question, undefined)).assertFalse();
      question['multiSelect'] = false;
      const constraints: Record<string, Object> = { 'required': true };
      question['answerConstraints'] = constraints;
      expect(canSupplementSingleAsk(question, undefined)).assertFalse();
    });

    it('converts a protected async draft to follow-up text only when the host withdraws the question', 0, () => {
      const store = new InteractionStore();
      const request = JSON.parse('{"requestId":"r","kind":"ask_user_question","delivery":"async",'
        + '"questions":[{"question":"Where?","options":[{"label":"Remote"}]}]}') as Record<string, Object>;
      const push: Record<string, Object> = { 'request': request, 'sessionId': 's' };
      store.handleInteractionRequest(push, 'device');
      const draft = new AskUserDraft();
      draft.selectedLabels = ['Remote'];
      draft.customInput = 'use staging';
      store.saveAskDraft('r', draft, 'device', 's');
      const protectedDraft = store.getPending('s', 'device')[0];
      expect(protectedDraft.retainedDraft).assertTrue();
      const questions = protectedDraft.raw['questions'] as Record<string, Object>[];
      expect(canSupplementSingleAsk(questions[0], protectedDraft.raw['withdrawalReason'])).assertTrue();

      const dismissed = JSON.parse('{"sessionId":"s","requestId":"r","reason":"question_withdrawn",'
        + '"withdrawalReason":"agent_resumed"}') as Record<string, Object>;
      store.handleInteractionDismissed(dismissed, 'device');
      const withdrawn = store.getPending('s', 'device')[0];
      expect(canSupplementSingleAsk(questions[0], withdrawn.raw['withdrawalReason'])).assertFalse();
      const saved = store.readAskDraft('r', 'device', 's');
      expect(saved?.selectedLabels.length).assertEqual(0);
      expect(saved?.customInput).assertEqual('Remote\nuse staging');
    });

    it('keeps only recognized successful delivery records with supported absolute paths', 0, () => {
      const receipt = '{"ok":true,"xdt_delivered_files":['
        + '{"url":"https://example.invalid/report.pdf"},'
        + '{"url":"xdt-file://open?path=relative.pdf"},'
        + '{"url":"xdt-file://open?path=%2F%2Fhost%2Freport.pdf"},'
        + '{"url":"xdt-file:///tmp/%00report.pdf"},'
        + '{"url":"xdt-file:///tmp/report.pdf","title":" Monthly report ","size":1024}]}';
      const files = extractTurnFiles('mcp__cindy__deliver_files', receipt);
      expect(files.length).assertEqual(1);
      expect(files[0].name).assertEqual('report.pdf');
      expect(files[0].title).assertEqual('Monthly report');
      expect(files[0].bytes).assertEqual(1024);
      expect(extractTurnFiles('mcp__other__deliver_files', receipt).length).assertEqual(0);
      expect(extractTurnFiles('deliver_files', receipt.replace('"ok":true', '"ok":false')).length).assertEqual(0);
      expect(extractTurnFiles('ghost_call', '{"ok":true,"result":{"xdt_saved_files":'
        + '[{"url":"xdt-file:///tmp/nested.pdf"}]}}').length).assertEqual(0);

      const document = extractTurnFiles('mcp:cindy_docs:make_xlsx',
        '{"ok":true,"result":{"path":"C:\\\\Temp\\\\report (final).xlsx","bytes":42}}');
      expect(document.length).assertEqual(1);
      expect(document[0].url).assertEqual('xdt-file://open?path=C%3A%5CTemp%5Creport%20%28final%29.xlsx');
      expect(document[0].delivery).assertEqual('document');
      expect(document[0].bytes).assertEqual(42);
    });

    it('renders explicit and compacted saved files once at the end of their turn', 0, () => {
      const ghost = '{"toolUseId":"ghost","toolName":"ghost_call","mcpToolName":"mcp__cindy__ghost_call"}';
      const deliver = '{"toolUseId":"deliver","toolName":"deliver_files"}';
      const saved = '{"ok":true,"truncated":true,"text":"Output shortened","xdt_saved_files":'
        + '[{"url":"xdt-file:///tmp/report.pdf","title":"Saved name"},{"url":"xdt-file:///tmp/other.pdf"}]}';
      const explicit = '{"ok":true,"xdt_delivered_files":[{"url":"xdt-file:///tmp/report.pdf","title":"Delivered name"}]}';
      const rows = buildRenderItems([
        message('first', 'user', 'Prepare a report'),
        message('ghost', 'tool_use', JSON.parse(ghost) as Object),
        message('saved', 'tool_result', JSON.parse(saved) as Object, 'ghost'),
        message('deliver', 'tool_use', JSON.parse(deliver) as Object),
        message('explicit', 'tool_result', explicit, 'deliver'),
        message('answer', 'assistant', 'Report ready'),
        message('next', 'user', 'Next question'),
      ]);
      const index = rows.findIndex((row: RenderItem): boolean => row.key === 'turn-end-media-ghost');
      expect(index > 0).assertTrue();
      const media = rows[index] as RenderToolMediaItem;
      expect(rows[index - 1].key).assertEqual('answer');
      expect(rows[index + 1].key).assertEqual('next');
      expect(media.files.map((file: DeliveredFile): string => file.title).join('|'))
        .assertEqual('Delivered name|other.pdf');
    });

    it('assigns distinct share names across case and Unicode normalization collisions', 0, () => {
      const names = distinctShareNames([
        fileNamed('Café.pdf'), fileNamed('CAFE\u0301.pdf'), fileNamed('café (2).pdf'), fileNamed('café.pdf'),
      ]);
      expect(names.join('|')).assertEqual('Café.pdf|CAFE\u0301 (2).pdf|café (2) (2).pdf|café (3).pdf');
    });
  });
}
