import { createPublicKey, verify, type KeyObject } from "node:crypto";

/**
 * Public half of the QuickBill licence key pair (same value as
 * `kPublicKeyBase64` in lib/license_service.dart). Public by design: it can
 * only check signatures, never make them.
 */
export const LICENSE_PUBLIC_KEY_BASE64 =
  "kQVCW8PAhMQ7cPmpjd1opeYIiYWc0kfZ7418iY8jyNk=";

export interface LicenseInfo {
  /** Machine code, e.g. ABCDE-FGHIJ-KLMNO-PQRST (upper case). */
  machine: string;
  /** Business name the licence was issued to. */
  registeredTo: string;
  /** Expiry date YYYY-MM-DD, or null for no expiry. */
  expires: string | null;
}

export type LicenseResult =
  | { ok: true; license: LicenseInfo }
  | { ok: false; reason: string };

function keyFromBase64(raw: string): KeyObject {
  const bytes = Buffer.from(raw, "base64");
  if (bytes.length !== 32) throw new Error("Ed25519 public key must be 32 bytes");
  return createPublicKey({
    key: { kty: "OKP", crv: "Ed25519", x: bytes.toString("base64url") },
    format: "jwk",
  });
}

const defaultKey = keyFromBase64(LICENSE_PUBLIC_KEY_BASE64);

const MACHINE_CODE = /^[0-9A-F]{5}(-[0-9A-F]{5}){3}$/;

/**
 * Checks a licence string `base64url(payload).base64url(signature)` the same
 * way the app does: Ed25519 signature over the payload bytes, payload JSON
 * `{"m": machine, "r": registered to, "e": expiry or null}`, and expiry at
 * the end of that day. [now] is injectable for tests.
 *
 * What this proves: the licence was issued by the key holder. It does not
 * prove the request comes from that machine (see docs/06-security-privacy.md).
 */
export function verifyLicense(
  licenseString: unknown,
  now: Date = new Date(),
  key: KeyObject = defaultKey,
): LicenseResult {
  if (typeof licenseString !== "string" || licenseString.length > 2048) {
    return { ok: false, reason: "missing_license" };
  }
  const parts = licenseString.trim().split(".");
  if (parts.length !== 2 || !parts[0] || !parts[1]) {
    return { ok: false, reason: "malformed_license" };
  }
  const payload = Buffer.from(parts[0], "base64url");
  const signature = Buffer.from(parts[1], "base64url");
  let valid = false;
  try {
    valid = verify(null, payload, key, signature);
  } catch {
    valid = false;
  }
  if (!valid) return { ok: false, reason: "bad_signature" };

  let data: unknown;
  try {
    data = JSON.parse(payload.toString("utf8"));
  } catch {
    return { ok: false, reason: "malformed_license" };
  }
  if (typeof data !== "object" || data === null) {
    return { ok: false, reason: "malformed_license" };
  }
  const { m, r, e } = data as Record<string, unknown>;
  const machine = typeof m === "string" ? m.toUpperCase() : "";
  if (!MACHINE_CODE.test(machine)) return { ok: false, reason: "malformed_license" };

  let expires: string | null = null;
  if (typeof e === "string" && e.length > 0) {
    const match = /^(\d{4})-(\d{2})-(\d{2})/.exec(e);
    if (!match) return { ok: false, reason: "malformed_license" };
    // The app treats the licence as valid until 23:59:59 local time on the
    // expiry date. The server can't know the shop's time zone, so it allows
    // until that date ends in the last time zone on Earth (UTC-12), so it
    // never cuts a shop off earlier than its own app would.
    const endOfDay =
      Date.UTC(+match[1]!, +match[2]! - 1, +match[3]!, 23, 59, 59) + 12 * 3600_000;
    if (now.getTime() > endOfDay) return { ok: false, reason: "license_expired" };
    expires = `${match[1]}-${match[2]}-${match[3]}`;
  }

  return {
    ok: true,
    license: {
      machine,
      registeredTo: typeof r === "string" ? r : "Restaurant",
      expires,
    },
  };
}

/** Exposed for tests that sign licences with a throwaway key. */
export { keyFromBase64 };
