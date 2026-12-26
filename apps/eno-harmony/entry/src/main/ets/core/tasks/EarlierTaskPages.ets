import { recordOrEmpty } from './TaskModels';

export const TASK_PAGE_LIMIT = 200;
export const EARLIER_TASK_BATCHES_PER_TAP = 5;

export type EarlierTasksState = 'idle' | 'loading' | 'retry';

export interface TaskPageCursor {
  id: string;
  updatedAt: number;
}

export class TaskPage {
  rows: Object[] = [];
  next?: TaskPageCursor;
}

export class EarlierTaskPages {
  connection: string;
  before?: TaskPageCursor;
  expanded: boolean = false;
  state: EarlierTasksState = 'idle';
  readonly removed: Set<string> = new Set();

  constructor(connection: string, before?: TaskPageCursor) {
    this.connection = connection;
    this.before = before;
  }
}

export function readTaskPage(result: Object | undefined, previous?: TaskPageCursor): TaskPage {
  const raw = recordOrEmpty(result);
  const rows = raw['sessions'];
  if (!Array.isArray(rows)) throw new Error('Invalid remote task page');
  const page = new TaskPage();
  page.rows = rows as Object[];
  if (raw['nextCursor'] === null) return page;
  const value = recordOrEmpty(raw['nextCursor']);
  const id = value['id'];
  const updatedAt = value['updatedAt'];
  if (typeof id !== 'string' || !id || typeof updatedAt !== 'number' || !Number.isSafeInteger(updatedAt) || updatedAt < 0
    || !page.rows.some((row: Object): boolean => recordOrEmpty(row)['id'] === id)
    || (previous !== undefined && (updatedAt > previous.updatedAt || (updatedAt === previous.updatedAt && id >= previous.id)))) {
    throw new Error('Invalid remote task cursor');
  }
  page.next = { id: id, updatedAt: updatedAt };
  return page;
}
