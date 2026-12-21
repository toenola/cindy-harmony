import { QuestionEntry } from '../../core/messages/QuestionNavigation';

const QUESTION_EARLIER_KEY = 'question-earlier';

export class QuestionNavigatorRow {
  key: string = '';
  question?: QuestionEntry;
}

export class QuestionNavigatorDataSource implements IDataSource {
  private rows: QuestionNavigatorRow[] = [];
  private listeners: DataChangeListener[] = [];

  totalCount(): number { return this.rows.length; }

  getData(index: number): QuestionNavigatorRow { return this.rows[index]; }

  registerDataChangeListener(listener: DataChangeListener): void {
    if (!this.listeners.includes(listener)) this.listeners.push(listener);
  }

  unregisterDataChangeListener(listener: DataChangeListener): void {
    const index = this.listeners.indexOf(listener);
    if (index >= 0) this.listeners.splice(index, 1);
  }

  indexOf(key: string): number {
    return this.rows.findIndex((row: QuestionNavigatorRow): boolean => row.key === key);
  }

  replace(questions: QuestionEntry[], hasOlder: boolean): void {
    const next: QuestionNavigatorRow[] = [];
    if (hasOlder) {
      const earlier = new QuestionNavigatorRow();
      earlier.key = QUESTION_EARLIER_KEY;
      next.push(earlier);
    }
    for (const question of questions) {
      const row = new QuestionNavigatorRow();
      row.key = 'question:' + question.clientId;
      row.question = question;
      next.push(row);
    }

    const keys = new Set(next.map((row: QuestionNavigatorRow): string => row.key));
    for (let index = this.rows.length - 1; index >= 0; index--) {
      if (keys.has(this.rows[index].key)) continue;
      this.rows.splice(index, 1);
      for (const listener of this.listeners) listener.onDataDelete(index);
    }
    const existing = new Set(this.rows.map((row: QuestionNavigatorRow): string => row.key));
    for (let index = 0; index < next.length; index++) {
      const row = next[index];
      if (this.rows[index]?.key === row.key) {
        if (this.rows[index].question !== row.question) {
          this.rows[index] = row;
          for (const listener of this.listeners) listener.onDataChange(index);
        }
        continue;
      }
      if (existing.has(row.key)) {
        const oldIndex = this.indexOf(row.key);
        this.rows.splice(oldIndex, 1);
        for (const listener of this.listeners) listener.onDataDelete(oldIndex);
      }
      this.rows.splice(index, 0, row);
      for (const listener of this.listeners) listener.onDataAdd(index);
    }
  }
}
