import { ServiceUnavailableException } from '@nestjs/common';
import { Pool } from 'pg';

import { HealthController } from './health.controller';

describe('HealthController', () => {
  it('answers ok when the database answers', async () => {
    const pool = { query: jest.fn().mockResolvedValue({ rows: [] }) };
    const controller = new HealthController(pool as unknown as Pool);
    await expect(controller.check()).resolves.toEqual({ status: 'ok' });
  });

  it('reports unavailable when the database does not answer', async () => {
    const pool = { query: jest.fn().mockRejectedValue(new Error('down')) };
    const controller = new HealthController(pool as unknown as Pool);
    await expect(controller.check()).rejects.toBeInstanceOf(ServiceUnavailableException);
  });
});
