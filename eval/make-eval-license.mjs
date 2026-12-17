// Makes a throwaway Ed25519 key pair and a licence signed with it, for one
// eval run. Prints JSON {publicKey, license}. The real licence key is never
// used or needed; the dev server trusts this key only when
// EVAL_LICENSE_PUBLIC_KEY is set, and only on 127.0.0.1.
import { generateKeyPairSync, sign } from "node:crypto";

const { privateKey, publicKey } = generateKeyPairSync("ed25519");
const raw = Buffer.from(publicKey.export({ format: "jwk" }).x, "base64url");
const payload = Buffer.from(JSON.stringify({ m: "E0A10-00000-00000-00001", r: "Eval Kitchen", e: null }), "utf8");
const license = `${payload.toString("base64url")}.${sign(null, payload, privateKey).toString("base64url")}`;
console.log(JSON.stringify({ publicKey: raw.toString("base64"), license }));
