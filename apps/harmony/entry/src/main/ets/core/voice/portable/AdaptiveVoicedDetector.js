// Source: packages/voice-input-core/src/pcmActivity.ts (ba930fa870).
function measurePcm16Stats(pcm) {
    if (pcm.byteLength % 2 !== 0) return null;
    const sampleCount = pcm.byteLength / 2;
    if (sampleCount === 0) return {
        rms: 0,
        peak: 0,
        sampleCount: 0
    };
    const samples = new Int16Array(pcm);
    let sumSquares = 0;
    let peak = 0;
    for(let i = 0; i < sampleCount; i += 1){
        const s = samples[i];
        const abs = s < 0 ? -s : s;
        if (abs > peak) peak = abs;
        sumSquares += s * s;
    }
    return {
        rms: Math.sqrt(sumSquares / sampleCount),
        peak,
        sampleCount
    };
}
export class AdaptiveVoicedDetector {
    static defaults = {
        initialThresholdRms: 300,
        quietFloorThresholdRms: 180,
        noiseMultiplier: 2.2,
        maxNoiseFloorRms: 800,
        maxThresholdRms: 1_800,
        quietConfirmMs: 200,
        stationaryWindowChunks: 5,
        stationaryRatioCap: 1.65,
        cueEchoHoldMs: 300
    };
    noiseFloorRms = 0;
    hasNoiseFloor = false;
    quietFloorMs = 0;
    cueWindowVoicedMs = 0;
    recentChunkRms = [];
    observe(chunk, options = {}) {
        const stats = measurePcm16Stats(chunk);
        if (!stats || stats.sampleCount === 0) {
            return {
                voiced: false,
                rms: 0,
                thresholdRms: this.currentThresholdRms()
            };
        }
        const d = AdaptiveVoicedDetector.defaults;
        const sampleRate = options.sampleRate ?? 16_000;
        const durationMs = options.durationMs ?? stats.sampleCount * 1000 / Math.max(1, sampleRate);
        const inCueWindow = options.startCueEchoWindow === true;
        if (!inCueWindow) {
            this.updateNoiseFloor(stats.rms, durationMs);
        }
        const thresholdRms = this.currentThresholdRms();
        const aboveThreshold = stats.rms >= thresholdRms;
        if (inCueWindow) {
            if (aboveThreshold) {
                this.cueWindowVoicedMs += durationMs;
                return {
                    voiced: this.cueWindowVoicedMs >= d.cueEchoHoldMs,
                    rms: stats.rms,
                    thresholdRms
                };
            }
            this.cueWindowVoicedMs = 0;
            return {
                voiced: false,
                rms: stats.rms,
                thresholdRms
            };
        }
        this.cueWindowVoicedMs = 0;
        return {
            voiced: aboveThreshold,
            rms: stats.rms,
            thresholdRms
        };
    }
    currentThresholdRms() {
        const d = AdaptiveVoicedDetector.defaults;
        if (!this.hasNoiseFloor) return d.initialThresholdRms;
        if (this.noiseFloorRms < 30 && this.quietFloorMs >= d.quietConfirmMs) {
            return Math.max(d.quietFloorThresholdRms, this.noiseFloorRms * 2.5);
        }
        return Math.min(d.maxThresholdRms, Math.max(d.initialThresholdRms, this.noiseFloorRms * d.noiseMultiplier));
    }
    get estimatedNoiseFloorRms() {
        return this.noiseFloorRms;
    }
    reset() {
        this.noiseFloorRms = 0;
        this.hasNoiseFloor = false;
        this.quietFloorMs = 0;
        this.cueWindowVoicedMs = 0;
        this.recentChunkRms = [];
    }
    updateNoiseFloor(chunkRms, durationMs) {
        const d = AdaptiveVoicedDetector.defaults;
        this.recentChunkRms.push(chunkRms);
        if (this.recentChunkRms.length > d.stationaryWindowChunks) {
            this.recentChunkRms.shift();
        }
        if (chunkRms < 30) {
            this.quietFloorMs += durationMs;
            this.noiseFloorRms = this.hasNoiseFloor ? this.noiseFloorRms * 0.6 + chunkRms * 0.4 : chunkRms;
            this.hasNoiseFloor = true;
            return;
        }
        if (!this.hasNoiseFloor) {
            if (this.recentChunkRms.length >= 4) {
                let min = Infinity;
                let max = 0;
                let sum = 0;
                for (const v of this.recentChunkRms){
                    if (v < min) min = v;
                    if (v > max) max = v;
                    sum += v;
                }
                if (min > 0 && max <= min * d.stationaryRatioCap && min <= d.maxNoiseFloorRms) {
                    this.noiseFloorRms = Math.min(d.maxNoiseFloorRms, sum / this.recentChunkRms.length);
                    this.hasNoiseFloor = true;
                }
            }
            return;
        }
        if (chunkRms < this.noiseFloorRms) {
            this.noiseFloorRms = this.noiseFloorRms * 0.75 + chunkRms * 0.25;
            return;
        }
        if (this.recentChunkRms.length >= d.stationaryWindowChunks) {
            let min = Infinity;
            let max = 0;
            for (const v of this.recentChunkRms){
                if (v < min) min = v;
                if (v > max) max = v;
            }
            if (min > 0 && max <= min * d.stationaryRatioCap && min <= d.maxNoiseFloorRms && (this.quietFloorMs === 0 || min <= this.noiseFloorRms * 3)) {
                this.noiseFloorRms = Math.min(d.maxNoiseFloorRms, this.noiseFloorRms * 0.9 + min * 0.1);
            }
        }
    }
}
