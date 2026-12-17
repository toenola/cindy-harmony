export function extractRecentRefinedContext(text: string): string
export function splitLongDeltaForRefinement(text: string): string[]
export function joinRefinedSegments(prefix: string, next: string, raw?: string): string
export function sliceUnrefinedDelta(prefix: string, raw: string): string | null
export function stripLeadingJoinPunctuation(delta: string, preceding: string): string
