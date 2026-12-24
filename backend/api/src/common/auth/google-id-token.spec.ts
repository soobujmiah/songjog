/**
 * Google ID token verification: signature, issuer, audience, expiry and
 * e-mail verification, using a locally generated RSA key as "Google".
 */

import { createSign, generateKeyPairSync, JsonWebKey } from 'node:crypto';

import { cachedGoogleJwks, verifyGoogleIdToken } from './google-id-token';

const CLIENT_ID = 'test-client.apps.googleusercontent.com';
const NOW = 1_800_000_000;

const { privateKey, publicKey } = generateKeyPairSync('rsa', { modulusLength: 2048 });
const jwk: JsonWebKey = {
  ...publicKey.export({ format: 'jwk' }),
  kid: 'k1',
  alg: 'RS256',
};
const jwks = async () => [jwk];

function token(
  claims: Record<string, unknown>,
  header: Record<string, unknown> = { alg: 'RS256', kid: 'k1' },
): string {
  const head = Buffer.from(JSON.stringify(header)).toString('base64url');
  const body = Buffer.from(JSON.stringify(claims)).toString('base64url');
  const signer = createSign('RSA-SHA256');
  signer.update(`${head}.${body}`);
  return `${head}.${body}.${signer.sign(privateKey).toString('base64url')}`;
}

const good = {
  iss: 'https://accounts.google.com',
  aud: CLIENT_ID,
  sub: '1234567890',
  email: 'learner@example.com',
  email_verified: true,
  name: 'Learner',
  exp: NOW + 3600,
};

describe('verifyGoogleIdToken', () => {
  it('accepts a valid token and returns the identity', async () => {
    const result = await verifyGoogleIdToken(token(good), [CLIENT_ID], jwks, NOW);
    expect(result).toEqual({
      valid: true,
      identity: { sub: '1234567890', email: 'learner@example.com', name: 'Learner' },
    });
  });

  it.each([
    ['wrong_audience', { ...good, aud: 'someone-else' }],
    ['wrong_issuer', { ...good, iss: 'https://evil.example' }],
    ['expired', { ...good, exp: NOW - 3600 }],
    ['email_unverified', { ...good, email_verified: false }],
    ['malformed', { ...good, sub: '' }],
  ])('rejects %s', async (reason, claims) => {
    const result = await verifyGoogleIdToken(token(claims), [CLIENT_ID], jwks, NOW);
    expect(result).toEqual({ valid: false, reason });
  });

  it('rejects a tampered payload', async () => {
    const [head, , sig] = token(good).split('.');
    const forged = Buffer.from(JSON.stringify({ ...good, sub: 'attacker' })).toString(
      'base64url',
    );
    const forgedToken = `${head}.${forged}.${sig}`;
    const result = await verifyGoogleIdToken(forgedToken, [CLIENT_ID], jwks, NOW);
    expect(result).toEqual({ valid: false, reason: 'bad_signature' });
  });

  it('rejects alg none and unknown keys', async () => {
    const none = token(good, { alg: 'none', kid: 'k1' });
    expect(await verifyGoogleIdToken(none, [CLIENT_ID], jwks, NOW)).toEqual({
      valid: false,
      reason: 'unsupported_alg',
    });
    const unknown = token(good, { alg: 'RS256', kid: 'other' });
    expect(await verifyGoogleIdToken(unknown, [CLIENT_ID], jwks, NOW)).toEqual({
      valid: false,
      reason: 'unknown_key',
    });
    expect(await verifyGoogleIdToken('not-a-jwt', [CLIENT_ID], jwks, NOW)).toEqual({
      valid: false,
      reason: 'malformed',
    });
  });
});

describe('cachedGoogleJwks', () => {
  it('fetches once within the cache window', async () => {
    let calls = 0;
    const fake = (async () => {
      calls += 1;
      return { ok: true, json: async () => ({ keys: [jwk] }) };
    }) as unknown as typeof fetch;
    const fetcher = cachedGoogleJwks(fake);
    await fetcher();
    await fetcher();
    expect(calls).toBe(1);
  });
});
