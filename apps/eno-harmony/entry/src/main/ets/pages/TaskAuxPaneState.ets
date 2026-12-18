export class TaskAuxPaneState {
  content: string;
  expanded: boolean;

  constructor(content: string = '', expanded: boolean = false) {
    this.content = content;
    this.expanded = expanded;
  }

  toggle(content: string): TaskAuxPaneState {
    return new TaskAuxPaneState(this.content === content ? '' : content);
  }

  back(): TaskAuxPaneState {
    return new TaskAuxPaneState(this.expanded ? this.content : '');
  }
}
