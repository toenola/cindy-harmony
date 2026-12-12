export interface DetailRow {
  label: string;
  value: string;
  note?: string;
}
export interface ContextDetails {
  detail: string;
  rows: DetailRow[];
}
export interface ResultCard {
  key: string;
  id: string;
  child: string;
  title: string;
  objective: string;
  body: string;
  error: string;
  root: string;
  status: string;
  failed: boolean;
  paths: string[];
}
export function contextDetails(value: Object | undefined, copy: (key: string) => string): ContextDetails;
export function turnPrice(meta: Record<string, Object>, copy: (key: string) => string): string;
export function costDetails(value: Object | undefined, copy: (key: string) => string): DetailRow[];
export function resultCards(value: Object | undefined): ResultCard[];
