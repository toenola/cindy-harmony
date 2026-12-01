// Source: packages/voice-input-core/src/pauseRefinement.ts (ba930fa870).
function sentenceCount(text) {
    return text.split(/[。！？!?]+|\.(?=\s|$)/u).filter((part)=>/[\p{L}\p{N}]/u.test(part)).length;
}
export function hasAdditionalSentence(previous, current) {
    const contentLength = (text)=>(text.match(/[\p{L}\p{N}]/gu) ?? []).length;
    return contentLength(current) > contentLength(previous) && sentenceCount(current) > sentenceCount(previous);
}
export const DEFAULT_MAX_REFINE_CHUNK_CHARS = 600;
export const LEGACY_MANAGED_REFINE_REQUEST_LIMIT = 2;
export function resolveManagedRefineRequestLimit(value) {
    return typeof value === 'number' && Number.isInteger(value) && value >= 1 ? value : LEGACY_MANAGED_REFINE_REQUEST_LIMIT;
}
export function endsWithSentenceBoundary(text) {
    const trimmed = text.trim();
    if (!trimmed) return false;
    let cursor = trimmed.length - 1;
    while(cursor >= 0 && '"”’\'）】》」』'.includes(trimmed[cursor]))cursor -= 1;
    return cursor >= 0 && '。！？!?….'.includes(trimmed[cursor]);
}
export function sliceUnrefinedDelta(frozenRawPrefix, currentRaw) {
    const normalizedCurrent = currentRaw.replace(/\s+/g, ' ').trim();
    const normalizedFrozen = frozenRawPrefix.replace(/\s+/g, ' ').trim();
    if (!normalizedFrozen) return normalizedCurrent;
    if (!normalizedCurrent.startsWith(normalizedFrozen)) return null;
    return normalizedCurrent.slice(normalizedFrozen.length).trim();
}
export function stripLeadingJoinPunctuation(rawDelta, precedingRefined) {
    const trimmed = rawDelta.trim();
    if (!trimmed || !precedingRefined.trim()) return trimmed;
    if (!/[。！？!?，,；;：:…]["”’'）】》」』]*$/u.test(precedingRefined.trim())) {
        return trimmed;
    }
    const stripped = trimmed.replace(/^[。！？!?，,；;：:、\s]+/u, '').trim();
    return /[\p{L}\p{N}]/u.test(stripped) ? stripped : trimmed;
}
export function extractRecentRefinedContext(cumulativeRefined, maxSentences = 2, maxChars = 240) {
    const trimmed = cumulativeRefined.trim();
    if (!trimmed || maxSentences <= 0 || maxChars <= 0) return '';
    const sentences = [];
    let cursor = 0;
    while(cursor < trimmed.length){
        while(cursor < trimmed.length && '。！？!?\n'.includes(trimmed[cursor]))cursor += 1;
        const start = cursor;
        while(cursor < trimmed.length && !'。！？!?\n'.includes(trimmed[cursor]))cursor += 1;
        if (start === cursor) break;
        if (cursor < trimmed.length) {
            const boundary = trimmed[cursor] === '\n' ? '\n' : 'punctuation';
            while(cursor < trimmed.length && (boundary === '\n' ? trimmed[cursor] === '\n' : '。！？!?'.includes(trimmed[cursor])))cursor += 1;
        }
        const sentence = trimmed.slice(start, cursor).trim();
        if (sentence) {
            sentences.push(sentence);
            if (sentences.length > maxSentences) sentences.shift();
        }
    }
    if (sentences.length === 0) sentences.push(trimmed);
    const tail = sentences.slice(-maxSentences).join(' ').trim();
    if (tail.length <= maxChars) return tail;
    return tail.slice(tail.length - maxChars).trim();
}
function contentChars(text) {
    return (text.match(/[\p{L}\p{N}]/gu) ?? []).join('').toLocaleLowerCase();
}
export function stripAccidentalPrecedingOverlap(precedingRefined, nextRefined, rawDelta) {
    const prev = precedingRefined.trimEnd();
    const next = nextRefined.trimStart();
    if (!prev || !next) return next;
    const maxCheck = Math.min(prev.length, next.length, 64);
    const rawHeadContent = rawDelta ? contentChars(rawDelta.slice(0, 48)) : '';
    for(let len = maxCheck; len >= 4; len -= 1){
        const candidate = next.slice(0, len);
        if (!prev.endsWith(candidate)) continue;
        const candidateContent = contentChars(candidate);
        if (candidateContent.length < 4) continue;
        if (rawHeadContent && rawHeadContent.startsWith(candidateContent)) {
            return next;
        }
        const remainder = next.slice(len).replace(/^[ \t]+/, '');
        if (/[\p{L}\p{N}]/u.test(remainder)) {
            return remainder;
        }
    }
    return next;
}
export function joinRefinedSegments(precedingRefined, nextRefined, rawDelta) {
    const prev = precedingRefined.trimEnd();
    const next = stripAccidentalPrecedingOverlap(prev, nextRefined.trimStart(), rawDelta);
    if (!prev) return next;
    if (!next) return prev;
    if (prev.endsWith('\n') || next.startsWith('\n')) return `${prev}${next}`;
    const needsSpace = /[A-Za-z0-9,.;:!?)%]$/.test(prev) && /^[A-Za-z0-9("'[]/.test(next);
    return needsSpace ? `${prev} ${next}` : `${prev}${next}`;
}
export function splitLongDeltaForRefinement(rawDelta, maxChunkChars = DEFAULT_MAX_REFINE_CHUNK_CHARS) {
    const normalized = rawDelta.replace(/\s+/g, ' ').trim();
    if (!normalized) return [];
    if (normalized.length <= maxChunkChars) return [
        normalized
    ];
    const chunks = [];
    let cursor = 0;
    while(cursor < normalized.length){
        const remaining = normalized.length - cursor;
        if (remaining <= maxChunkChars) {
            const tail = normalized.slice(cursor).trim();
            if (tail) chunks.push(tail);
            break;
        }
        const windowEnd = cursor + maxChunkChars;
        const slice = normalized.slice(cursor, windowEnd);
        const minSplit = Math.floor(maxChunkChars * 0.4);
        let splitAt = -1;
        const patterns = [
            /[。！？!?]+(?=["”’'）】》」』]*)|\.(?=\s)/gu,
            /[，,;；：:、]/gu,
            /\s+/gu
        ];
        for (const pattern of patterns){
            let lastEnd = -1;
            let match;
            while((match = pattern.exec(slice)) !== null){
                const end = match.index + match[0].length;
                if (end >= minSplit) lastEnd = end;
            }
            if (lastEnd >= minSplit) {
                splitAt = cursor + lastEnd;
                break;
            }
        }
        if (splitAt <= cursor) splitAt = windowEnd;
        const piece = normalized.slice(cursor, splitAt).trim();
        if (piece) chunks.push(piece);
        cursor = splitAt;
        while(cursor < normalized.length && normalized[cursor] === ' ')cursor += 1;
    }
    return chunks;
}
