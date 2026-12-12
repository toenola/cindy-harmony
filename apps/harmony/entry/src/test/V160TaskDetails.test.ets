import { describe, expect, it } from '@ohos/hypium';
import { contextDetails, costDetails, resultCards, turnPrice } from '../main/ets/core/tasks/portable/details';
import { ModelRouteRow, ModelRoutingCatalog } from '../main/ets/core/model-routing/ModelRoutingModels';
import { ModelRoutingSnapshot } from '../main/ets/core/model-routing/ModelRoutingStore';
import { searchedRoutes } from '../main/ets/core/model-routing/ModelPickerSearch';

export default function v160TaskDetailsTests(): void {
  describe('V160TaskDetails', () => {
    it('searches expanded routes without changing the original catalog', 0, () => {
      const snapshot = new ModelRoutingSnapshot();
      const catalog = new ModelRoutingCatalog();
      const row = new ModelRouteRow();
      row.parentName = 'Claude';
      catalog.expandedRoutes = [row];
      snapshot.catalog = catalog;
      expect(searchedRoutes(snapshot, ' CLAUDE ').catalog?.expandedRoutes.length).assertEqual(1);
      expect(searchedRoutes(snapshot, 'other').catalog?.expandedRoutes.length).assertEqual(0);
      expect(searchedRoutes(snapshot, '').catalog?.expandedRoutes.length).assertEqual(1);
    });
    it('uses raw context capacity and fractional percentages', 0, () => {
      expect(contextDetails(JSON.parse('{"totalTokens":3,"rawMaxTokens":20,"maxTokens":10,"percent":0.15}')).detail)
        .assertEqual('3 / 20 tokens · 15%');
    });
    it('prefers the user turn price and retains explicit zero cost rows', 0, () => {
      expect(turnPrice(JSON.parse('{"turnCostUsd":4,"userTurnCostUsd":0.002,"userTurnCostIsEstimate":true}')))
        .assertEqual('价值 $0.002');
      expect(costDetails(JSON.parse('[{"model":"m","category":"conversation","money":{"amount":0,"currency":"USD","kind":"actual-cost"}}]'))[1].value)
        .assertEqual('$0.00');
    });
    it('deduplicates companion results by delegation and run', 0, () => {
      const card = '{"v":1,"role":"delegation-result","delegationId":"d","fromBotId":"f","fromBotName":"F","toBotId":null,"toBotName":"T","objective":"go","parentSessionId":"p","childSessionId":"s","result":{"runSequence":1,"status":"completed","text":"ok","artifacts":[]}}';
      expect(resultCards(JSON.parse('[' + card + ',' + card + ',{}]')).length).assertEqual(1);
    });
  });
}
