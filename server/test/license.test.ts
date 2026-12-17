import { describe, expect, it } from "vitest";
import { verifyLicense } from "../src/license.js";
import { makeLicense, testKeys } from "./helpers.js";

const { privateKey, publicKey } = testKeys();

describe("verifyLicense", () => {
  it("accepts a correctly signed licence and upper-cases the machine code", () => {
    const lic = makeLicense(privateKey, { m: "abcde-12345-fffff-00000", r: "Karachi Grill", e: null });
    const r = verifyLicense(lic, new Date(), publicKey);
    expect(r).toEqual({
      ok: true,
      license: { machine: "ABCDE-12345-FFFFF-00000", registeredTo: "Karachi Grill", expires: null },
    });
  });

  it("rejects a licence signed by another key", () => {
    const other = testKeys();
    expect(verifyLicense(makeLicense(other.privateKey), new Date(), publicKey)).toEqual({
      ok: false,
      reason: "bad_signature",
    });
  });

  it("rejects a licence whose payload was edited after signing", () => {
    const [payload, sig] = makeLicense(privateKey).split(".");
    const edited = Buffer.from(
      Buffer.from(payload!, "base64url").toString().replace("Test Cafe", "Free Cafe"),
    ).toString("base64url");
    expect(verifyLicense(`${edited}.${sig}`, new Date(), publicKey).ok).toBe(false);
  });

  it("rejects missing and malformed input", () => {
    for (const bad of [undefined, 42, "", "abc", "a.b.c", "x".repeat(3000)]) {
      expect(verifyLicense(bad, new Date(), publicKey).ok).toBe(false);
    }
  });

  it("rejects a bad machine code even when signed", () => {
    const lic = makeLicense(privateKey, { m: "not-a-code", r: "X", e: null });
    expect(verifyLicense(lic, new Date(), publicKey)).toEqual({ ok: false, reason: "malformed_license" });
  });

  it("honours expiry: valid through the expiry date, never cut off early", () => {
    const lic = makeLicense(privateKey, { m: "ABCDE-12345-FFFFF-00000", r: "X", e: "2027-01-31" });
    expect(verifyLicense(lic, new Date("2027-01-31T20:00:00Z"), publicKey).ok).toBe(true);
    expect(verifyLicense(lic, new Date("2027-02-01T10:00:00Z"), publicKey).ok).toBe(true);
    expect(verifyLicense(lic, new Date("2027-02-01T12:00:01Z"), publicKey)).toEqual({
      ok: false,
      reason: "license_expired",
    });
  });

  it("verifies against the real public key (format check only)", () => {
    // A random licence must fail against the real key, without throwing.
    expect(verifyLicense(makeLicense(privateKey)).ok).toBe(false);
  });
});
