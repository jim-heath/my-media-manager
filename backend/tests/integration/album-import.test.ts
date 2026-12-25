import request from 'supertest';
import { setupStrapi, cleanupStrapi } from '../helpers/strapi';

let strapiInstance: any;
let authHeader: string;

beforeAll(async () => {
  strapiInstance = await setupStrapi();

  // Keep the post-import background enrichment from hitting the network.
  const metadataService = strapiInstance.service('api::metadata.metadata');
  if (metadataService) {
    metadataService.enrichPendingAlbums = async () => {};
  }

  // Grant the Authenticated role permission for the import action, then
  // create a user and issue a JWT.
  const role = await strapiInstance.db
    .query('plugin::users-permissions.role')
    .findOne({ where: { type: 'authenticated' } });
  await strapiInstance.db
    .query('plugin::users-permissions.permission')
    .create({
      data: { action: 'api::album.album.import', role: role.id }
    });
  const user = await strapiInstance.db
    .query('plugin::users-permissions.user')
    .create({
      data: {
        username: 'importtester',
        email: 'import@test.example',
        password: 'Passw0rd!',
        confirmed: true,
        blocked: false,
        provider: 'local',
        role: role.id
      }
    });
  const jwt = strapiInstance
    .plugin('users-permissions')
    .service('jwt')
    .issue({ id: user.id });
  authHeader = `Bearer ${jwt}`;
});

afterAll(async () => {
  await cleanupStrapi();
});

const http = () => request(strapiInstance.server.httpServer);

const importCsv = (csv: string) =>
  http()
    .post('/api/albums/import')
    .set('Authorization', authHeader)
    .attach('file', Buffer.from(csv, 'utf8'), { filename: 'albums.csv', contentType: 'text/csv' });

describe('POST /api/albums/import', () => {
  it('imports a quoted artist containing a comma correctly', async () => {
    const res = await importCsv('upc,artist,title\n012345678901,"Simon, Garfunkel",Bookends');
    expect(res.status).toBe(200);
    expect(res.body.imported).toBe(1);
    expect(res.body.failed).toBe(0);

    const album = await strapiInstance.db
      .query('api::album.album')
      .findOne({ where: { upc: '012345678901' } });
    expect(album).not.toBeNull();
    expect(album.artist).toBe('Simon, Garfunkel');
    expect(album.title).toBe('Bookends');
  });

  it('reports a row with an invalid UPC as failed with the UPC message', async () => {
    const res = await importCsv('upc,artist,title\nabc,Someone,Something');
    expect(res.status).toBe(200);
    expect(res.body.imported).toBe(0);
    expect(res.body.failed).toBe(1);
    expect(res.body.errors[0]).toBe('Line 2: UPC must be 12-14 digits');
  });

  it('stores sanitized artist/title without angle brackets', async () => {
    const res = await importCsv('upc,artist,title\n,<b>Artist</b>,<i>Title</i>');
    expect(res.status).toBe(200);
    expect(res.body.imported).toBe(1);

    const album = await strapiInstance.db
      .query('api::album.album')
      .findOne({ where: { artist: 'bArtist/b', title: 'iTitle/i' } });
    expect(album).not.toBeNull();
  });
});
