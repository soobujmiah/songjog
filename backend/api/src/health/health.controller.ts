/**
 * Liveness check for the server: answers only when the database answers.
 * Reveals nothing beyond "ok".
 */

import { Controller, Get, Inject, ServiceUnavailableException } from '@nestjs/common';
import { Pool } from 'pg';

import { Public } from '../common/auth/public.decorator';
import { PG_POOL } from '../common/database/pg.provider';

@Controller('health')
export class HealthController {
  constructor(@Inject(PG_POOL) private readonly pool: Pool) {}

  @Public()
  @Get()
  async check(): Promise<{ status: 'ok' }> {
    try {
      await this.pool.query('SELECT 1');
    } catch {
      throw new ServiceUnavailableException('error.health.database_unavailable');
    }
    return { status: 'ok' };
  }
}
