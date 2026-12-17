import { generateKeyPairSync, sign, type KeyObject } from "node:crypto";

/** A throwaway Ed25519 key pair, so tests never need the real private key. */
export function testKeys(): { privateKey: KeyObject; publicKey: KeyObject } {
  return generateKeyPairSync("ed25519");
}

export function makeLicense(
  privateKey: KeyObject,
  payload: Record<string, unknown> = { m: "ABCDE-12345-FFFFF-00000", r: "Test Cafe", e: null },
): string {
  const bytes = Buffer.from(JSON.stringify(payload), "utf8");
  const signature = sign(null, bytes, privateKey);
  return `${bytes.toString("base64url")}.${signature.toString("base64url")}`;
}
