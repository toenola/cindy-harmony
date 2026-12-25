import { richData, richDisplay, richNumberInput, richSafeUrl, richSendText, richSteps, richResolvedValues, richLabel, richCalculationUnavailable, richTableColumns, richTableRows,
  type RichData, type RichNode, type RichValues } from '../../../../packages/maker-shared/src/richAnswer';

function tableRows(node: RichNode, values: RichValues): Record<string, RichData>[] {
  return richTableRows(node, values) as Record<string, RichData>[];
}

export function projectRichTable(node: RichNode, values: RichValues) {
  const columns = richTableColumns(node);
  const definitions = Array.isArray(node.props.columns) ? node.props.columns as Record<string, unknown>[] : [];
  const editable = typeof node.props.bind === 'string';
  return { headings: columns.map(column => column.label), editable, addLabel: String(node.props.addLabel ?? ''),
    rows: tableRows(node, values).map(row => columns.map(column => {
      const value = row[column.key];
      const link = column.link ? richSafeUrl(row[column.link]) : undefined;
      const align = definitions.find(definition => definition?.key === column.key)?.align;
      const input = editable && column.value === undefined ? column.input ?? '' : '';
      return { text: richDisplay(value) || link || '', link: link ?? '', input,
        inputValue: value === undefined ? '' : String(value), options: input === 'select' ? column.options : [],
        align: align === 'left' || align === 'center' || align === 'right' ? align : typeof value === 'number' ? 'right' : 'left' };
    })) };
}

export function editRichTable(node: RichNode, values: RichValues, row: number, column: number, value: string) {
  const columns = richTableColumns(node);
  const computed = new Set(columns.filter(item => item.value !== undefined).map(item => item.key));
  const rows = tableRows(node, values).map(item => Object.fromEntries(Object.entries(item).filter(([key]) => !computed.has(key))));
  if (row < 0 && rows.length < 200) rows.push({});
  else if (row >= 0 && row < rows.length) {
    if (column < 0) rows.splice(row, 1);
    else {
      const field = columns[column];
      if (field?.input && !computed.has(field.key)) rows[row][field.key] = field.input === 'number' ? richNumberInput(value) : value;
    }
  }
  return JSON.stringify(rows);
}

export function projectRichSteps(node: RichNode, values: RichValues) {
  return richSteps(node, values);
}

export function richContentValues(nodes: Map<string, RichNode>, scalar: Map<string, RichData>, tables: Map<string, RichData>): RichValues {
  const document = { nodes, roots: [], revision: 0, issues: 0, rejectedLines: [], rejectedCount: 0 };
  const edits = new Map<string, RichData | undefined>(scalar);
  tables.forEach((value, key) => edits.set(key, richData(value)));
  return richResolvedValues(document, Object.fromEntries(edits));
}

export function richContentLabel(node: RichNode, values: RichValues): string {
  return richLabel(node, values);
}

export function richContentUnavailable(node: RichNode, values: RichValues): boolean {
  return richCalculationUnavailable(node, values);
}

export function richStructuredSend(node: RichNode, values: RichValues): string | undefined {
  return richSendText(node, values);
}

export { richAction as richStructuredAction, richChart as richStructuredChart } from '../../../../packages/maker-shared/src/richAnswer';
