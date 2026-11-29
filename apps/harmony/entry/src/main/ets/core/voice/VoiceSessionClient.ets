import { voiceTicketDiagnostic } from './VoiceDiagnostics'
import { http } from '@kit.NetworkKit'
import { AppConfig } from '../../AppConfig'
import { AppServices } from '../AppServices'
import { VOICE_CN_URL, VOICE_GLOBAL_URL } from './VoiceContract'
import { ConnectionTicket } from './portable/HostedAsrAdapters'

interface AsrEndpoint { provider: string; websocketUrl: string; sampleRate: number }
interface RefinerConfig { enabled: boolean; maxRefineRequests?: number }
interface SessionResponse { sessionId: string; ticket: string; asr: AsrEndpoint; refiner?: RefinerConfig }
interface RequestBody { mode: string; language: string; client: string; clientVersion: string; asrProvider: string; refinerProvider?: string }

export class VoiceSessionClient {
  readonly epoch: number = AppServices.instance.auth.sessionEpoch
  readonly baseUrl: string = AppConfig.region === 'cn' && AppConfig.authApiBaseUrl === 'https://auth.cindy.com.cn' ?
    VOICE_CN_URL : AppConfig.region === 'global' && AppConfig.authApiBaseUrl === 'https://auth.cindy.app' ? VOICE_GLOBAL_URL : ''
  sessionId: string = ''
  limit: number = 0
  retryAfterMs: number = 0
  private legacy: boolean = false
  private request?: http.HttpRequest
  private language: string
  private current: () => boolean
  constructor(language: string, current: () => boolean) {
    this.language = language
    this.current = current
  }
  async token(refresh: boolean): Promise<string> {
    if (!this.current() || !this.sameAccount()) throw new Error('cancelled')
    const auth = AppServices.instance.auth
    const token = refresh ? await auth.forceRefreshToken() : await auth.getAccessToken()
    if (!this.current() || !this.sameAccount()) throw new Error('cancelled')
    if (!token) throw new Error('login')
    return token
  }
  sameAccount(): boolean { return AppServices.instance.auth.sessionEpoch === this.epoch }
  close(): void { this.request?.destroy(); this.request = undefined }
  async connect(provider: string): Promise<ConnectionTicket> {
    if (!this.baseUrl) throw new Error('region')
    let didRefresh = false
    let refresh = false
    let fallback = this.legacy
    while (true) {
      const bearer = await this.token(refresh)
      refresh = false
      const body: RequestBody = { mode: 'dictation', language: this.language, client: 'mobile',
        clientVersion: AppConfig.appVersion, asrProvider: provider, refinerProvider: fallback ? undefined : 'auto' }
      const request = http.createHttp()
      this.request = request
      let response: http.HttpResponse
      try {
        response = await request.request(this.baseUrl + '/api/voice/sessions', {
          method: http.RequestMethod.POST, header: { 'Content-Type': 'application/json', 'Authorization': 'Bearer ' + bearer },
          extraData: JSON.stringify(body), connectTimeout: 10000, readTimeout: 10000,
          expectDataType: http.HttpDataType.STRING, usingCache: false, maxRedirects: 0
        })
      } catch (_) { voiceTicketDiagnostic(provider, 0); throw new Error('network')
      } finally { if (this.request === request) this.close() }
      if (!this.current() || !this.sameAccount()) throw new Error('cancelled')
      const status = response.responseCode
      voiceTicketDiagnostic(provider, status)
      if (status === 429) {
        const headers = response.header as Record<string, string>
        const key = Object.keys(headers).find((name: string) => name.toLowerCase() === 'retry-after')
        const raw = key ? headers[key] : ''
        const duration = /^\d+$/.test(raw) ? Number(raw) * 1000 : Date.parse(raw) - Date.now()
        this.retryAfterMs = Number.isFinite(duration) ? Math.max(0, duration) : 0
        throw new Error('rateLimit')
      }
      if (status === 401 && !didRefresh) { didRefresh = true; refresh = true; continue }
      if (status === 401 || status === 403) throw new Error('login')
      if (status === 400 && !fallback && /"code"\s*:\s*"INVALID_PARAMS"/.test(String(response.result))) {
        fallback = true
        continue
      }
      if (status < 200 || status >= 300) throw new Error('network')
      const session = JSON.parse(String(response.result)) as SessionResponse
      if (!session.sessionId || !session.ticket || session.asr?.provider !== provider ||
        !session.asr.websocketUrl.startsWith('wss://') || session.asr.sampleRate !== 16000) throw new Error('recognition')
      this.sessionId = session.sessionId
      this.legacy = fallback
      this.limit = !fallback && session.refiner?.enabled ? Math.max(0, Math.floor(session.refiner.maxRefineRequests ?? 2)) : 0
      return { websocketUrl: session.asr.websocketUrl, authorizationToken: session.ticket }
    }
  }
}
