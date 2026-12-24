import { url } from '@kit.ArkTS';
import { installUrlParser } from './portable/index';

export function installPlatformUrl(): void {
  installUrlParser((value: string): string => {
    const parsed = url.URL.parseURL(value);
    const properties: Record<string, string> = {
      'protocol': parsed.protocol, 'hostname': parsed.hostname, 'host': parsed.host,
      'username': parsed.username, 'password': parsed.password, 'search': parsed.search,
      'hash': parsed.hash, 'pathname': parsed.pathname, 'href': parsed.href, 'origin': parsed.origin,
    };
    return JSON.stringify(properties);
  }, (value: string): string => {
    const params = new url.URLParams(value);
    const fields: Record<string, string> = {};
    for (const key of ['u', 'c', 'o', 's', 'a', 'r', 'g', 'h', 'n']) {
      const field = params.get(key);
      if (field !== null) fields[key] = field;
    }
    return JSON.stringify(fields);
  });
}
