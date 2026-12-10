import { describe, expect, it } from '@ohos/hypium';
import { attachCompanionReplyQuotes } from '../main/ets/core/messages/CompanionReplyQuote';
import { buildRenderItems, RenderItem, RenderMessageItem } from '../main/ets/core/messages/MessageRender';
import { MessageStore } from '../main/ets/core/messages/MessageStore';
import { CompanionReplyTargetPreference } from '../main/ets/core/messages/CompanionReplyTargetPreference';
import { companionArtifactRows } from '../main/ets/core/tasks/CompanionArtifacts';
import { companionChannelRequest, companionChannelConnections, companionChannelsSupported,
  companionChannelResult } from '../main/ets/core/tasks/CompanionChannelReads';
import { parseMessage, RemoteMessage } from '../main/ets/core/tasks/TaskModels';
import { messageListItemPresentationState } from '../main/ets/pages/TaskScrollState';

function payload(value: string): Record<string, Object> {
  return JSON.parse(value) as Record<string, Object>;
}

function rendered(items: RenderItem[], clientId: string): RenderMessageItem {
  return items.find((item: RenderItem): boolean => item.type === 'message'
    && (item as RenderMessageItem).message?.clientId === clientId) as RenderMessageItem;
}

export default function v151CompanionSettingsTests(): void {
  describe('V151CompanionSettings', (): void => {
    it('shows the quote only on the latest answer targeting a visible user message', 0, (): void => {
      const messages: RemoteMessage[] = [
        parseMessage(payload('{"id":"user","role":"user","content":"Two   lines\\nplease"}')),
        parseMessage(payload('{"clientId":"early","role":"assistant","content":"Thinking.","agentMeta":{"replyToClientId":"user"}}')),
        parseMessage(payload('{"clientId":"last","role":"assistant","content":"Done.","agentMeta":{"replyToClientId":"user"}}')),
        parseMessage(payload('{"clientId":"legacy","role":"assistant","content":"An old reply."}')),
      ];
      const items = buildRenderItems(messages);
      const last = rendered(items, 'last');
      const keyBeforeQuote = messageListItemPresentationState(last);

      attachCompanionReplyQuotes(items);

      expect(rendered(items, 'early').companionReplyQuote === null).assertTrue();
      expect(last.companionReplyQuote?.clientId).assertEqual('user');
      expect(last.companionReplyQuote?.excerpt).assertEqual('Two lines please');
      expect(messageListItemPresentationState(last) !== keyBeforeQuote).assertTrue();
      expect(rendered(items, 'legacy').companionReplyQuote === null).assertTrue();
    });

    it('does not quote an off-window message or input from a message platform', 0, (): void => {
      const messages: RemoteMessage[] = [
        parseMessage(payload('{"clientId":"im","role":"user","content":"Incoming","agentMeta":{"imSource":{"im":"wecom"}}}')),
        parseMessage(payload('{"clientId":"im-reply","role":"assistant","content":"Sent","agentMeta":{"replyToClientId":"im"}}')),
        parseMessage(payload('{"clientId":"older-reply","role":"assistant","content":"Sent","agentMeta":{"replyToClientId":"older"}}')),
      ];
      const items = buildRenderItems(messages);
      attachCompanionReplyQuotes(items);
      expect(rendered(items, 'im-reply').companionReplyQuote === null).assertTrue();
      expect(rendered(items, 'older-reply').companionReplyQuote === null).assertTrue();
    });

    it('keeps explicit reply targets on the live reply and its materialized block', 0, (): void => {
      const store = new MessageStore();
      const user = parseMessage(payload('{"clientId":"input","role":"user","content":"Check this."}'));
      store.handleMakerEvent('s', payload('{"type":"text","data":{"text":"Checking."},"agentMeta":{"replyToClientId":"input"}}'), 'reply');
      let items = buildRenderItems([user, ...store.getMessagesWithStreaming('s')]);
      attachCompanionReplyQuotes(items);
      expect(rendered(items, 'reply').companionReplyQuote?.clientId).assertEqual('input');

      store.handleMakerEvent('s', payload('{"type":"text","data":{"text":"Unattributed."}}'), 'other');
      items = buildRenderItems([user, ...store.getMessagesWithStreaming('s')]);
      attachCompanionReplyQuotes(items);
      expect(rendered(items, 'reply').companionReplyQuote?.clientId).assertEqual('input');
      expect(rendered(items, 'other').companionReplyQuote === null).assertTrue();
    });

    it('starts with the device-wide reply target preference off', 0, (): void => {
      expect(new CompanionReplyTargetPreference().enabled).assertFalse();
    });

    it('keeps only changed relative artifact paths for the selected companion', 0, (): void => {
      const result = payload('{"ok":true,"delegations":['
        + '{"id":"mine","requestingBotId":"bot","title":"Report","childSessionId":"source","artifacts":['
        + '{"path":"out/a.md","status":"added"},{"path":"out/b.md","status":"renamed"},'
        + '{"path":"out/c.md","status":"deleted"},{"path":"../private","status":"modified"},'
        + '{"path":"out/..\\\\private","status":"modified"},{"path":"/private","status":"added"},'
        + '{"path":"C:private","status":"added"}]},'
        + '{"id":"other","requestingBotId":"different","artifacts":[{"path":"out/c.md","status":"modified"}]}]}');
      const rows = companionArtifactRows(result, 'bot');
      expect(rows.length).assertEqual(1);
      expect(rows[0].childSessionId).assertEqual('source');
      expect(rows[0].files.join(',')).assertEqual('out/a.md,out/b.md');
    });

    it('requires both platform read capabilities and scopes lane calls to the selected connection', 0, (): void => {
      const caps = companionChannelResult(payload('{"result":{"ok":true,"value":{"ops":["channels.im.list"]}}}'));
      expect(companionChannelsSupported(caps)).assertFalse();
      const both = companionChannelResult(payload('{"result":{"ok":true,"value":{"ops":["channels.im.list","channels.im.listLanes"]}}}'));
      expect(companionChannelsSupported(both)).assertTrue();
      const connections = companionChannelResult(payload('{"result":{"ok":true,"value":{"connections":['
        + '{"id":"mine","botId":"bot","channel":"feishu","service":"lark"},'
        + '{"id":"other","botId":"not-mine","channel":"telegram"}]}}}'));
      expect(companionChannelConnections(connections, 'bot').length).assertEqual(1);
      expect(JSON.stringify(companionChannelRequest('channels.im.listLanes', 'bot', 'mine'))).assertEqual(
        '[{"client":{"protocolVersion":1,"primitives":[]},"collectionId":"teammates","actionId":"management:settings",'
        + '"input":{"v":1,"op":"channels.im.listLanes","args":{"id":"mine"}},'
        + '"resourceRef":{"collectionId":"teammates","kind":"bot","id":"bot"}}]');
    });
  });
}
