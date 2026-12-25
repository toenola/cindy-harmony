import { richDisplay, richNumberInput, richSafeUrl, richSendText, richSteps, richTableColumns, richTableRows,
  type RichData, type RichNode, type RichValues } from '../../../../packages/maker-shared/src/richAnswer';

function tableRows(node: RichNode, values: RichValues): Record<string, RichData>[] {
  const bind = typeof node.props.bind === 'string' ? node.props.bind : '';
  const props = { ...node.props, bind: undefined, rows: bind ? values[bind] ?? node.props.default : node.props.rows };
  return richTableRows({ ...node, props }, values) as Record<string, RichData>[];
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

export function richContentValues(scalar: Map<string, RichData | undefined>, tables: Map<string, RichData>): RichValues {
  return Object.fromEntries([...scalar, ...tables]);
}

export function richStructuredSend(node: RichNode, values: RichValues): string | undefined {
  return richSendText(node, values);
}
