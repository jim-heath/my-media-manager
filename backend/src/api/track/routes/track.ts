import { factories } from '@strapi/strapi';

// No content-API routes: tracks are only written through the album controller
// (saveTracks) and read via album populate. Registering none keeps
// /api/tracks endpoints from existing at all.
export default factories.createCoreRouter('api::track.track', { only: [] });
