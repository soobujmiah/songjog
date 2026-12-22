/**
 * Central account sign-in with Google.
 *
 * The Flutter app obtains a Google ID token for our OAuth client and sends
 * it here. We verify it ourselves (google-id-token.ts), find or create the
 * account by Google's immutable subject id, and mint the same session token
 * phone sign-in uses. Configure the accepted client ids with
 * GOOGLE_CLIENT_IDS (comma-separated); with none configured the endpoint
 * reports `not_configured` rather than accepting anything.
 */

import { Inject, Injectable, Logger } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';

import {
  cachedGoogleJwks,
  JwksFetcher,
  verifyGoogleIdToken,
} from '../common/auth/google-id-token';
import { issueSessionToken } from '../common/auth/session-token';
import { UNIT_OF_WORK, UnitOfWork } from '../common/database/unit-of-work';
import {
  RATE_LIMITER,
  RATE_LIMITS,
  RateLimiter,
} from '../common/rate-limit/rate-limiter';

import { AccountProfile, UserRepository } from './user.repository';

export const GOOGLE_JWKS = Symbol('GOOGLE_JWKS');

export type GoogleSignInResult =
  | { status: 'authenticated'; token: string; userId: string }
  | { status: 'rejected' }
  | { status: 'not_configured' }
  | { status: 'rate_limited'; retryAfterSeconds: number };

@Injectable()
export class GoogleAuthService {
  private readonly logger = new Logger(GoogleAuthService.name);

  constructor(
    @Inject(UNIT_OF_WORK) private readonly uow: UnitOfWork,
    @Inject(RATE_LIMITER) private readonly rateLimiter: RateLimiter,
    @Inject(GOOGLE_JWKS) private readonly jwks: JwksFetcher,
    private readonly users: UserRepository,
    private readonly config: ConfigService,
  ) {}

  private audiences(): string[] {
    return (this.config.get<string>('GOOGLE_CLIENT_IDS') ?? '')
      .split(',')
      .map((id) => id.trim())
      .filter((id) => id.length > 0);
  }

  async signIn(idToken: string, clientKey: string): Promise<GoogleSignInResult> {
    const audiences = this.audiences();
    if (audiences.length === 0) return { status: 'not_configured' };

    const policy = RATE_LIMITS.googleSignIn;
    const decision = await this.rateLimiter.hit(
      `google:signin:${clientKey}`,
      policy.limit,
      policy.windowSeconds,
    );
    if (!decision.allowed) {
      return { status: 'rate_limited', retryAfterSeconds: decision.resetSeconds };
    }

    const verification = await verifyGoogleIdToken(idToken, audiences, this.jwks);
    if (!verification.valid) {
      this.logger.warn(`Google sign-in rejected: ${verification.reason}`);
      return { status: 'rejected' };
    }

    const { sub, email, name } = verification.identity;
    const userId = await this.uow.withTransaction((tx) =>
      this.users.findOrCreateByGoogle(tx, sub, email, name),
    );
    const token = issueSessionToken(userId, null, this.sessionSecret());
    return { status: 'authenticated', token, userId };
  }

  async profile(userId: string): Promise<AccountProfile | null> {
    return this.uow.withTransaction((tx) => this.users.findProfile(tx, userId));
  }

  private sessionSecret(): string {
    const secret = this.config.get<string>('SESSION_SECRET');
    if (!secret) throw new Error('SESSION_SECRET is not configured');
    return secret;
  }
}

export const googleJwksProvider = {
  provide: GOOGLE_JWKS,
  useFactory: () => cachedGoogleJwks(),
};
