import request from 'supertest';
import { setupStrapi, cleanupStrapi } from '../helpers/strapi';

let strapiInstance: any;

beforeAll(async () => {
  strapiInstance = await setupStrapi();
});

afterAll(async () => {
  await cleanupStrapi();
});

const http = () => request(strapiInstance.server.httpServer);

describe('Track content API', () => {
  it('GET /api/tracks does not exist (404, not 403)', async () => {
    const res = await http().get('/api/tracks');
    expect(res.status).toBe(404);
  });

  // The route is not registered at all: koa-router answers unregistered
  // paths on this API with 405 (Allow: GET, HEAD) — the same response
  // POST /api/<nonexistent> gets — rather than the 403 a registered,
  // auth-blocked route (e.g. POST /api/albums) returns.
  it('POST /api/tracks is not a registered route (405, not 403)', async () => {
    const res = await http()
      .post('/api/tracks')
      .send({ data: { title: 'x' } });
    expect(res.status).toBe(405);
    expect(res.status).not.toBe(403);
  });
});
