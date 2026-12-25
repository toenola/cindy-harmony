interface RichNode {
  id: string;
  kind: string;
  props: Record<string, Object>;
  children: string[];
}

export interface RichTableOption {
  label: string;
  value: string;
}

export interface RichTableCell {
  text: string;
  link: string;
  input: string;
  inputValue: string;
  options: RichTableOption[];
  align: string;
}

export interface RichTableContent {
  headings: string[];
  editable: boolean;
  addLabel: string;
  rows: RichTableCell[][];
}

export interface RichStepContent {
  label: string;
  detail: string;
  status: string;
}

export function projectRichTable(node: RichNode, values: Record<string, Object>): RichTableContent;
export function projectRichSteps(node: RichNode, values: Record<string, Object>): RichStepContent[];

export function editRichTable(node: RichNode, values: Record<string, Object>, row: number, column: number, value: string): string;

export function richContentValues(nodes: Map<string, RichNode>, scalar: Map<string, string | number | boolean>,
  tables: Map<string, Object>): Record<string, Object>;
export function richStructuredSend(node: RichNode, values: Record<string, Object>): string | undefined;

export function richContentLabel(node: RichNode, values: Record<string, Object>): string;
export function richContentUnavailable(node: RichNode, values: Record<string, Object>): boolean;

export interface RichStructuredChartPoint {
  label: string;
  value: number;
}

export function richStructuredChart(node: RichNode, values: Record<string, Object>): RichStructuredChartPoint[];
export function richStructuredAction(node: RichNode, values: Record<string, Object>): Record<string, Object>;
