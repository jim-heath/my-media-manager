/**
 * Build a client-safe error message. Strapi's own ValidationError messages
 * (e.g. unique-constraint violations) are safe and useful to return; anything
 * else may leak internals, so only the prefix goes to the client.
 */
export function clientErrorMessage(prefix: string, error: any): string {
  return error?.name === 'ValidationError' ? `${prefix}: ${error.message}` : prefix;
}
