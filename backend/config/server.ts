import cronTasks from "./cron-tasks";

export default ({ env }) => ({
  host: env('HOST', '0.0.0.0'),
  port: env.int('PORT', 1337),
  app: {
    keys: env.array('APP_KEYS'),
  },
  web: {
    enabled: true,
  },
  cron: {
    enabled: env.bool('CRON_ENABLED', true),
    tasks: cronTasks,
  },
  // Trust the reverse proxy: nginx appends the real client IP as the LAST
  // X-Forwarded-For entry, so limit koa to that single entry. Without this a
  // client-supplied XFF could spoof ctx.ip (e.g. the login rate limiter keys
  // on ctx.request.ip, which is otherwise always 127.0.0.1 behind nginx).
  proxy: { koa: true, maxIpsCount: 1 },
});
