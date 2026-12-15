/**
 * The rental phones never see the plain-text master PIN. They cache a salted
 * SHA-256 (settings/devicePin) so the owner can unlock a phone fully OFFLINE.
 * Same algorithm as mobile/lib/core/pin.dart: hex(sha256(`${salt}:${pin}`)).
 */
export async function hashPin(pin: string, salt: string): Promise<string> {
  const data = new TextEncoder().encode(`${salt}:${pin}`);
  const digest = await crypto.subtle.digest('SHA-256', data);
  return Array.from(new Uint8Array(digest))
    .map((b) => b.toString(16).padStart(2, '0'))
    .join('');
}

export function randomSalt(bytes = 16): string {
  const arr = new Uint8Array(bytes);
  crypto.getRandomValues(arr);
  return Array.from(arr)
    .map((b) => b.toString(16).padStart(2, '0'))
    .join('');
}

export function isValidPin(pin: string): boolean {
  return /^\d{4,8}$/.test(pin);
}

/** Protection password (removes anti-uninstall / anti-factory-reset on a phone): 6–64 characters. */
export function isValidProtectionPassword(p: string): boolean {
  return p.length >= 6 && p.length <= 64;
}
