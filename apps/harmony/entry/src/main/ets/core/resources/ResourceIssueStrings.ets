/** All unknown failures use a translated recovery message, never a raw protocol code. */
export function resourceLanguageIndex(locale: string): number {
  const value = locale.toLowerCase();
  if (value.startsWith('zh')) return value.includes('tw') || value.includes('hk') || value.includes('hant') ? 1 : 0;
  return 2;
}
export function resourceIssueText(issue: string, locale: string): string {
  if (!issue) return '';
  const index = resourceLanguageIndex(locale);
  switch (issue) {
    case "offline": return ["电脑离线", "電腦離線", "Computer offline"][index];
    case "unavailable": return ["资源已不可用或访问被撤销", "資源已無法使用或存取已撤銷", "Resource unavailable or access revoked"][index];
    case "failed": return ["读取失败，请重试", "讀取失敗，請重試", "Could not load. Try again."][index];
    case "unknown": return ["结果未确认，请先在电脑检查，避免重复创建", "結果尚未確認，請先在電腦檢查，避免重複建立", "Result unknown. Check the computer before creating again."][index];
    case "invalid": return ["请检查填写内容", "請檢查填寫內容", "Check your input"][index];
    case "confirmation": return ["请先确认此操作", "請先確認此操作", "Confirm this action first"][index];
    case "unsupported": return ["暂不支持", "尚不支援", "Not supported"][index];
    default: return ["读取失败，请重试", "讀取失敗，請重試", "Could not load. Try again."][index];
  }
}
