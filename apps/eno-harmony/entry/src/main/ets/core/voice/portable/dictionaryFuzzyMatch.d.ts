export interface FuzzyAlias { text: string; count: number }
export interface DictionaryHint { term: string; frequency: number; aliases: FuzzyAlias[] }
export function buildFuzzyUserDictionaryMatches(text: string, hints: DictionaryHint[], dictionary?: string): string | undefined
