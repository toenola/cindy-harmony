import { describe, expect, it } from '@ohos/hypium';
import { RemoteMessage } from '../main/ets/core/tasks/TaskModels';
import { AgentTaskUpdate } from '../main/ets/core/messages/AgentTaskStore';
import {
  backgroundTaskSnapshots, hasRunningBackgroundTasks, listSessionBackgroundTasks,
} from '../main/ets/core/messages/SessionBackgroundTasks';

function taskCall(id: string, name: string = 'Agent', background: boolean = false): RemoteMessage {
  const message = new RemoteMessage();
  message.role = 'tool_use';
  message.toolUseId = id;
  const input: Record<string, Object> = {};
  input['description'] = id;
  input['run_in_background'] = background;
  const content: Record<string, Object> = {};
  content['toolName'] = name;
  content['input'] = input;
  message.content = content;
  return message;
}

function taskResult(id: string, text: string): RemoteMessage {
  const message = new RemoteMessage();
  message.role = 'tool_result';
  message.toolUseId = id;
  message.content = text;
  return message;
}

export default function sessionBackgroundTasksTests(): void {
  describe('SessionBackgroundTasks', (): void => {
    it('uses loaded results and persisted terminal states when the host has no snapshot', 0, () => {
      const stopped = taskCall('cancel');
      stopped.agentTaskStatus = 'stopped';
      const messages = [taskCall('done'), taskResult('done', 'ok'), taskCall('error'),
        taskResult('error', '<tool_use_error>failed</tool_use_error>'), stopped, taskCall('foreground', 'Bash')];
      const updates = new Map<string, AgentTaskUpdate>();
      const rows = listSessionBackgroundTasks(messages, updates, false);
      expect(rows.completed.length).assertEqual(3);
      expect(rows.completed[0].status).assertEqual('stopped');
      expect(rows.completed[1].status).assertEqual('failed');
      expect(rows.completed[2].status).assertEqual('completed');
      expect(hasRunningBackgroundTasks(listSessionBackgroundTasks(messages, updates, false))).assertFalse();
    });

    it('merges active bash snapshots by tool ID and lets live terminal updates win', 0, () => {
      const messages = [taskCall('build', 'Bash', true), taskResult('build', 'started')];
      const response = JSON.parse('{"tasks":[{"taskId":"task1","title":"Build","toolUseId":"build","taskType":"local_bash"}]}') as Object;
      const snapshots = backgroundTaskSnapshots(response);
      const updates = new Map<string, AgentTaskUpdate>();
      const rows = listSessionBackgroundTasks(messages, updates, false, snapshots);
      expect(rows.running.length).assertEqual(1);
      expect(hasRunningBackgroundTasks(rows)).assertTrue();
      expect(rows.running[0].title).assertEqual('Build');
      expect(rows.completed.length).assertEqual(0);
      const update = snapshots[0];
      update.status = 'failed';
      updates.set('task1', update);
      const after = listSessionBackgroundTasks(messages, updates, false, backgroundTaskSnapshots(response));
      expect(hasRunningBackgroundTasks(after)).assertFalse();
      expect(after.completed[0].status).assertEqual('failed');
    });

    it('uses the host snapshot before any history arrives and clears the halo on an empty refresh', 0, () => {
      const updates = new Map<string, AgentTaskUpdate>();
      const snapshots = backgroundTaskSnapshots(JSON.parse('{"tasks":[{"taskId":"build","title":"Build"}]}') as Object);
      const rows = listSessionBackgroundTasks([], updates, false, snapshots);
      expect(hasRunningBackgroundTasks(rows)).assertTrue();
      expect(rows.running[0].title).assertEqual('Build');
      expect(hasRunningBackgroundTasks(listSessionBackgroundTasks([], updates, false, []))).assertFalse();
    });

    it('detects running work from existing session data without a panel request', 0, () => {
      const updates = new Map<string, AgentTaskUpdate>();
      const messages = [taskCall('agent')];
      expect(hasRunningBackgroundTasks(listSessionBackgroundTasks(messages, updates, true))).assertTrue();
      expect(hasRunningBackgroundTasks(listSessionBackgroundTasks(messages, updates, false))).assertFalse();
      const update = new AgentTaskUpdate();
      update.taskId = 'workflow1';
      updates.set(update.taskId, update);
      expect(hasRunningBackgroundTasks(listSessionBackgroundTasks([], updates, false))).assertTrue();
      const rows = listSessionBackgroundTasks([taskCall('flow', 'Workflow'),
        taskResult('flow', 'Task ID: workflow1')], updates, false);
      expect(rows.running.length).assertEqual(1);
      expect(rows.completed.length).assertEqual(0);
    });
  });
}
