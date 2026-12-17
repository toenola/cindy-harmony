import { voicePauseHasAdditionalSentence } from '../main/ets/core/voice/VoicePauseRefinement';
import { describe, expect, it } from '@ohos/hypium';
import { HttpResponseData } from '../main/ets/network/HarmonyHttp';
import { VoiceRefineRequest, VOICE_CN_URL } from '../main/ets/core/voice/VoiceContract';
import { HarmonyVoiceRefiner, VoiceRefineBudget, VoiceRefineTransport, voicePromptContext, voiceAliasMatches } from '../main/ets/core/voice/VoiceRefinement';
import { VoiceLearningInsertion, voiceLearningEvidence } from '../main/ets/core/voice/VoiceDictionaryLearning';

interface VoiceTestMessage { content: string }
interface VoiceTestBody { messages: VoiceTestMessage[] }
interface VoiceTestInput { promptVersion: string }
interface VoiceTestEnvelope { schemaName: string; input: VoiceTestInput }

class RejectedRefinement implements VoiceRefineTransport {
  count: number = 0;
  bodies: string[] = [];
  private status: number;
  constructor(status: number = 429) { this.status = status; }
  async post(_url: string, _token: string, _body: string, _timeout: number): Promise<HttpResponseData> {
    this.count++;
    this.bodies.push(_body);
    return { statusCode: this.status, body: '' };
  }
}

export default function voiceRefinementTests(): void {
  describe('VoiceRefinement', (): void => {
    // Unit: speculative work cannot take the last of two hosted requests; warmup is separate.
    it('reserves the final request and keeps warmup separate', 0, (): void => {
      const budget = new VoiceRefineBudget();
      expect(budget.warm('session', -1)).assertTrue();
      expect(budget.warm('session', -1)).assertFalse();
      expect(budget.reserve('session', -1, false)).assertTrue();
      expect(budget.reserve('session', -1, false)).assertFalse();
      expect(budget.reserve('session', -1, true)).assertTrue();
      expect(budget.reserve('other', 0, true)).assertFalse();
    });
    // Unit: a single 429 cannot retry or lose the ASR result.
    it('returns the original transcript without retrying a rate limit', 0, async (): Promise<void> => {
      const transport = new RejectedRefinement();
      const refiner = new HarmonyVoiceRefiner(transport);
      const input: VoiceRefineRequest = {
        runId: 1, sessionId: 'test', baseUrl: VOICE_CN_URL, language: 'zh-CN', transcript: '原文',
        requestLimit: 2, context: { dictionary: [], history: [], beforeCursor: '', afterCursor: '' },
        accessToken: async (_refresh: boolean): Promise<string> => 'fake-test-token',
        isCurrent: (): boolean => true
      };
      const result = await refiner.refineResult(input);
      expect(result.text).assertEqual('原文');
      expect(result.refined).assertFalse();
      expect(result.fallback).assertTrue();
      expect(transport.count).assertEqual(1);
    });
    it('keeps raw ASR when the service rejects the warmup and refinement envelope', 0, async (): Promise<void> => {
      for (const status of [400, 403]) {
        const transport = new RejectedRefinement(status);
        const refiner = new HarmonyVoiceRefiner(transport);
        const input: VoiceRefineRequest = {
          runId: 1, sessionId: 'fixture', baseUrl: VOICE_CN_URL, language: 'zh-CN', transcript: '原文',
          requestLimit: 2, context: { dictionary: [], history: [], beforeCursor: '', afterCursor: '' },
          accessToken: async (_refresh: boolean): Promise<string> => 'fixture', isCurrent: (): boolean => true
        };
        await refiner.warmup(input);
        const result = await refiner.refineResult(input);
        expect(result.text).assertEqual(input.transcript);
        expect(result.refined).assertFalse();
        expect(result.fallback).assertTrue();
        expect(transport.count).assertEqual(2);
        for (const body of transport.bodies) {
          const parsed = JSON.parse(body) as VoiceTestBody;
          const system = parsed.messages[0].content;
          expect(system).assertEqual(system.trim());
          const envelope = JSON.parse(parsed.messages[1].content) as VoiceTestEnvelope;
          expect(envelope.schemaName).assertEqual('dictation_refinement');
          expect(envelope.input.promptVersion).assertEqual('dictation-refinement.zh.v20');
        }
      }
    });
    // Unit: cached host context uses bullet order and preserves cursor-adjacent whitespace.
    it('formats dictionary and deduplicated old-to-new history', 0, (): void => {
      const context = voicePromptContext('zh-CN', {
        dictionary: [' Cindy ', ''], history: ['new', 'old', 'new'], beforeCursor: 'line\r\n ', afterCursor: ' end',
      });
      expect(context['userDictionary']).assertEqual('- Cindy');
      expect(String(context['voiceInputHistory']).endsWith('- old\n- new')).assertTrue();
      expect(context['selectionBefore']).assertEqual('line\n ');
    });
    it('matches a reported alias and rejects punctuation-only speculative retries', 0, (): void => {
      expect(voiceAliasMatches('辛迪你好', [{ term: 'Cindy', frequency: 2, aliases: [{ text: '辛迪', count: 2 }] }]))
        .assertEqual('- “辛迪” 可能是 “Cindy”');
      expect(voicePauseHasAdditionalSentence('辛迪你好', '辛迪你好。')).assertFalse();
      expect(voicePauseHasAdditionalSentence('辛迪你好。', '辛迪你好。下一句')).assertTrue();
    });
    // Unit: only a rewrite confined to the original inserted range becomes learning evidence.
    it('ignores removal and surrounding draft edits', 0, (): void => {
      const input = new VoiceLearningInsertion();
      input.draft = 'prefix Cindy suffix';
      input.refinedText = 'Cindy';
      input.rawTranscriptText = '辛迪';
      input.start = 7;
      input.end = 12;
      expect(voiceLearningEvidence(input, 'prefix Cindy OS suffix')?.afterText).assertEqual('Cindy OS');
      expect(voiceLearningEvidence(input, 'changed Cindy OS suffix') === null).assertTrue();
      expect(voiceLearningEvidence(input, 'prefix  suffix') === null).assertTrue();
    });
  });
}
