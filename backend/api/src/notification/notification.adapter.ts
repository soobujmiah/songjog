/**
 * Notification adapter — implements NotificationPort.
 *
 * Writes outbox rows inside the caller's transaction. One row per required
 * channel, so a push failure can never suppress the mandatory SMS.
 */

import { Injectable } from '@nestjs/common';

import { TransactionContext } from '../common/database/unit-of-work';
import { NotificationPort, NotificationRequest } from '../common/ports/notification.port';

import { channelsFor, templateKeyFor } from './domain/channel-policy';
import { NotificationRepository } from './notification.repository';

interface RecipientRow {
  /** Null for Google-only accounts (migration 004). */
  phone_e164: string | null;
  language_preference: string;
}

@Injectable()
export class NotificationAdapter implements NotificationPort {
  // No pool here on purpose: every read and write goes through the caller's
  // TransactionContext, so the outbox row commits atomically with the state
  // change that caused it.
  constructor(private readonly outbox: NotificationRepository) {}

  async enqueue(tx: TransactionContext, request: NotificationRequest): Promise<void> {
    // Read the recipient through the transaction: if the caller's work rolls
    // back, this read was never meaningful anyway.
    const rows = await tx.query<RecipientRow>(
      'SELECT phone_e164, language_preference FROM app_user WHERE id = $1',
      [request.userId],
    );

    const recipient = rows[0];
    if (!recipient) {
      // Developer-facing: a notification for a nonexistent user means the
      // caller passed a bad id, which should surface loudly.
      throw new Error(`Cannot notify unknown user: ${request.userId}`);
    }

    if (recipient.phone_e164 === null) {
      // SMS is mandatory for these events (non-functional requirements), so
      // an account without a phone number cannot receive them. Fail before
      // writing anything; flows that notify must collect a phone first.
      throw new Error(`Cannot notify user without a phone number: ${request.userId}`);
    }
    const phoneE164 = recipient.phone_e164;

    const templateKey = templateKeyFor(request.event);

    // One row per channel. Separate rows mean a failing push cannot take the
    // SMS down with it, and each retries independently.
    for (const channel of channelsFor(request.event)) {
      await this.outbox.enqueue(tx, {
        userId: request.userId,
        phoneE164,
        language: recipient.language_preference,
        channel,
        templateKey,
        params: request.params,
        orderId: request.orderId ?? null,
        // Channel-scoped so push and SMS for the same event do not collide
        // on the UNIQUE constraint.
        dedupeKey: `${request.dedupeKey}:${channel}`,
      });
    }
  }
}
