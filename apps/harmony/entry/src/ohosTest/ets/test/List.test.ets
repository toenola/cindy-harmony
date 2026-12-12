import rawPutTest from './RawPut.test';
import abilityTest from './Ability.test';
import systemProbeTest from './SystemProbe.test';

export default function testsuite() {
  abilityTest();
  rawPutTest();
  systemProbeTest();
}