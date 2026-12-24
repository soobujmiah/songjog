/**
 * Google ID token verification with node:crypto only (no JWT library, same
 * reasoning as session-token.ts).
 *
 * Accepts exactly RS256 tokens signed by a key in Google's published JWKS,
 * issued by Google, for one of our configured OAuth client ids, unexpired,
 * and with a verified e-mail when an e-mail is present. Anything else is
 * rejected; the reason is for logs and tests, never shown to users.
 */

import { createPublicKey, verify, JsonWebKey } from 'node:crypto';

export const GOOGLE_JWKS_URL = 'https://www.googleapis.com/oauth2/v3/certs';
const GOOGLE_ISSUERS = new Set(['accounts.google.com', 'https://accounts.google.com']);
const CLOCK_SKEW_SECONDS = 60;

export interface GoogleIdentity {
  readonly sub: string;
  readonly email: string | null;
  readonly name: string | null;
}

export type GoogleVerification =
  | { readonly valid: true; readonly identity: GoogleIdentity }
  | {
      readonly valid: false;
      readonly reason:
        | 'malformed'
        | 'unsupported_alg'
        | 'unknown_key'
        | 'bad_signature'
        | 'wrong_issuer'
        | 'wrong_audience'
        | 'expired'
        | 'email_unverified';
    };

export type JwksFetcher = () => Promise<JsonWebKey[]>;

function decodePart(part: string): Record<string, unknown> | null {
  try {
    const json = Buffer.from(part, 'base64url').toString('utf8');
    const value: unknown = JSON.parse(json);
    return value !== null && typeof value === 'object'
      ? (value as Record<string, unknown>)
      : null;
  } catch {
    return null;
  }
}

export async function verifyGoogleIdToken(
  idToken: string,
  audiences: readonly string[],
  fetchJwks: JwksFetcher,
  nowSeconds: number = Math.floor(Date.now() / 1000),
): Promise<GoogleVerification> {
  const parts = idToken.split('.');
  if (parts.length !== 3) return { valid: false, reason: 'malformed' };
  const header = decodePart(parts[0]);
  const claims = decodePart(parts[1]);
  if (!header || !claims) return { valid: false, reason: 'malformed' };
  if (header.alg !== 'RS256') return { valid: false, reason: 'unsupported_alg' };

  const keys = await fetchJwks();
  const jwk = keys.find((k) => k.kid === header.kid);
  if (!jwk) return { valid: false, reason: 'unknown_key' };

  const signatureOk = verify(
    'RSA-SHA256',
    Buffer.from(`${parts[0]}.${parts[1]}`),
    createPublicKey({ key: jwk, format: 'jwk' }),
    Buffer.from(parts[2], 'base64url'),
  );
  if (!signatureOk) return { valid: false, reason: 'bad_signature' };

  if (typeof claims.iss !== 'string' || !GOOGLE_ISSUERS.has(claims.iss)) {
    return { valid: false, reason: 'wrong_issuer' };
  }
  const aud = claims.aud;
  const audOk = typeof aud === 'string' ? audiences.includes(aud) : false;
  if (!audOk) return { valid: false, reason: 'wrong_audience' };
  if (typeof claims.exp !== 'number' || claims.exp + CLOCK_SKEW_SECONDS < nowSeconds) {
    return { valid: false, reason: 'expired' };
  }
  if (typeof claims.sub !== 'string' || claims.sub.length === 0) {
    return { valid: false, reason: 'malformed' };
  }
  const email = typeof claims.email === 'string' ? claims.email : null;
  const verifiedFlag = claims.email_verified;
  const emailVerified = verifiedFlag === true || verifiedFlag === 'true';
  if (email !== null && !emailVerified) {
    return { valid: false, reason: 'email_unverified' };
  }
  return {
    valid: true,
    identity: {
      sub: claims.sub,
      email,
      name: typeof claims.name === 'string' ? claims.name : null,
    },
  };
}

/** Fetches and caches Google's signing keys for up to an hour. */
export function cachedGoogleJwks(
  fetchImpl: typeof fetch = fetch,
  ttlMs = 60 * 60 * 1000,
): JwksFetcher {
  let cache: { keys: JsonWebKey[]; at: number } | null = null;
  return async () => {
    if (cache && Date.now() - cache.at < ttlMs) return cache.keys;
    const response = await fetchImpl(GOOGLE_JWKS_URL);
    if (!response.ok) throw new Error(`Google JWKS request failed: ${response.status}`);
    const body = (await response.json()) as { keys?: JsonWebKey[] };
    cache = { keys: body.keys ?? [], at: Date.now() };
    return cache.keys;
  };
}
