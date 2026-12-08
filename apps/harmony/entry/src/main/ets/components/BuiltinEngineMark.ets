/** Built-in identity marks, separate from provider and plugin branding. */
export function builtinEngineMarkKey(kind: string): string {
  if (kind === 'pi') return 'pi';
  if (kind === 'codex') return 'codex';
  if (kind === 'cc' || kind === 'claude-code' || kind === 'claude') return 'claude';
  return '';
}

export function builtinEngineMark(kind: string): ResourceStr {
  const key = builtinEngineMarkKey(kind);
  if (key === 'pi') return $r('app.media.agent_pi');
  if (key === 'codex') return $r('app.media.usage_provider_openai');
  if (key === 'claude') return $r('app.media.usage_provider_anthropic');
  return '';
}

export function agentHarnessMark(kind: string): ResourceStr {
  const key = builtinEngineMarkKey(kind);
  if (key === 'pi') return $r('app.media.agent_pi');
  if (key === 'codex') return $r('app.media.agent_codex');
  if (key === 'claude') return $r('app.media.agent_claude_code');
  return '';
}
