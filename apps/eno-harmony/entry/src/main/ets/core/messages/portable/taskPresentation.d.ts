export function projectionContainsInput(projection: Record<string,Object>, clientId: string): boolean;
export interface ChatBackoffOptions { baseMs: number; maxMs: number; }
export interface ChatConnectionEnd { closeCode?: number; healthySince?: number; }
export interface ChatReconnectBackoff { nextDelay(end: ChatConnectionEnd): number; reset(): void; }
export function createChatReconnectBackoff(options: ChatBackoffOptions): ChatReconnectBackoff;
export function sharedPermissionRiskSummary(request: Record<string,Object>): string;
export interface PermissionEvidence {
  avatar?: string;
  reason: string;
  title: string;
  scope: string;
  code: string;
  details: string;
}
export function permissionEvidence(request: Record<string,Object>, always: boolean, label: (key:string)=>string): PermissionEvidence;
export function modelGroupText(message: string, label: (key:string)=>string): string;
export function contextOverflow(message: string, reason: string): boolean;
export function queuedModelUnavailable(message: string, projection: Record<string,Object>): boolean;
export function piSubscriptionCatalogMissModel(message: string): string | undefined;
export function taskErrorKey(message: string, reason: string, providerId: string, waiting: string): string;
export interface DeviceVersion { deviceId: string; online: boolean; appVersion: string; }
export function versionNotice(devices: DeviceVersion[], host: string, supplier: string, template: string): string;
export function windowNotice(message: string, current: string, pending: string, devices: DeviceVersion[], host: string, supplier: string, text: string, template: string): string;
export function toolLoopText(details: Object | undefined, label: (key:string)=>string): string;
export function outboxFailureText(message: string, label: (key:string)=>string): string;
export interface TurnSummary {
  id: string;
  anchorClientId: string;
  fileCount: number;
  additions: number;
  deletions: number;
  paths: string[];
  fileNames: string[];
  partial: boolean;
}
export interface QuestionTarget {
  clientId: string;
  kind: string;
  resolveAroundAnchor?: boolean;
}
export interface QuestionSourceOptions {
  persistId?: string;
  requestId: string;
  messageClientId?: string;
  questions: Record<string,Object>[];
  hasUnloadedOlderHistory?: boolean;
}
export interface QuestionResolveOptions {
  anchorClientId: string;
  requestId: string;
  questions: Record<string,Object>[];
  sessionId: string;
  sideChatBoundary?: number;
  clearedAtMs: number | null;
  around: (sessionId: string, clientId: string, options: QuestionRadius) => Promise<Object[] | null>;
  isCurrent: () => boolean;
}
export interface QuestionRadius { radius: number; }
export function askSource(rows: Object[], anchor: QuestionSourceOptions, pending: boolean): QuestionTarget | null;
export function resolveMobileAskQuestionSourceTarget(options: QuestionResolveOptions): Promise<string | null>;
export function isRestoredQuestionAlreadyAnswered(error: Object): boolean;
export function formatAsyncQuestionReplyDisplay(questions: Record<string,Object>[], answers: Record<string,string>): string;
export function turnHistory(data: Object | undefined, sessionId: string): TurnSummary[];
export function turnSummary(data: Object | undefined, sessionId: string): TurnSummary | null;
export function projectTaskTurns(items: Object[], summaries: TurnSummary[], companion: boolean, opened: string[], targets: string[], unreadAt: number, shown: string[]): Object[];
export function disclosureFollows(expanding: boolean, remaining: number, height: number, viewport: number): boolean;
export function rejectedRichColumns(node: Object): boolean;
export function latexToUnicodeApproximation(value: string): string;
export function effortDescription(label: (key: string) => string, agent: string, efforts: string[], effort: string): string;
export function normalizeModelSpeeds(value: Object | undefined): string[] | undefined;
export function convergeFastMode(speeds: string[], value: Object): boolean | string;
export function sessionPluginWindows(windows: Object[], provider: string, id: string, displayName: string): Object[];
export function foldImageUrls(children: Object[], summaries?: Record<string, Object>[]): string[];
export interface ImageGroup { urls: string[]; columns: number; }
export function pluginImageGroups(blocks: Object[], excluded: string[]): ImageGroup[];
export interface PublicationLimit { kind: string; count?: number; max?: number; }
export function publicationLimit(scope: Object, facts?: Object, audience?: Object): PublicationLimit | null;

export interface ShareMarkdownRow {
  kind: string;
  body: string;
  names: string[];
}
export declare function shareMarkdown(rows: ShareMarkdownRow[], userLabel: string, assistantLabel: string, attachments: string, title?: string, workdir?: string): string;
export declare function shareMarkdownFilename(title: string, workdir: string): string;
