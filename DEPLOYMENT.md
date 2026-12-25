# Deployment Guide

How to deploy My Media Manager (Angular frontend + Strapi backend) to a single
server behind nginx with a local MySQL database.

Replace the placeholders below with your own values:

| Placeholder            | Meaning                                   | Example                          |
| ---------------------- | ----------------------------------------- | -------------------------------- |
| `your-domain.com`      | Public domain for the app                 | `mmm.example.com`                |
| `/path/to/app`         | Server checkout of this repo              | `/var/www/myapp`                 |
| `/path/to/webroot`     | Directory nginx serves the frontend from  | `/var/www/myapp-static`          |
| `<DB_NAME>`            | MySQL database name                       | `media_manager`                  |
| `<DB_USER>`            | MySQL user                                | `media_manager`                  |
| `<DB_PASSWORD>`        | MySQL password                            | (strong secret)                  |
| `<BACKEND_PORT>`       | Local port Strapi listens on              | `1337`                           |

## Architecture

Single-origin deployment: nginx serves the Angular static build at `/` and
reverse-proxies `/api`, `/uploads`, and `/admin` to the Strapi backend running
locally on `127.0.0.1:<BACKEND_PORT>`. Because everything is same-origin, the
frontend uses relative API requests and no CORS configuration is required.

- **App checkout** `/path/to/app` — full repo; the backend is built and run here.
- **Web root** `/path/to/webroot` — only the Angular static build is copied here.

## Prerequisites

On the server: Node.js 18–20, npm, git, nginx, MySQL, and a process manager
(`pm2` recommended: `npm i -g pm2`).

## 1. Clone the repository

```bash
git clone <YOUR_REPO_URL> /path/to/app
```

## 2. Create the MySQL database and user

```sql
CREATE DATABASE `<DB_NAME>` CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
CREATE USER '<DB_USER>'@'localhost' IDENTIFIED BY '<DB_PASSWORD>';
GRANT ALL PRIVILEGES ON `<DB_NAME>`.* TO '<DB_USER>'@'localhost';
FLUSH PRIVILEGES;
```

## 3. Configure the backend environment

Create `/path/to/app/backend/.env` (never commit this file). See
`backend/.env.example` for the full list of options.

```bash
HOST=127.0.0.1
PORT=<BACKEND_PORT>
NODE_ENV=production

# Generate each value with:
#   node -e "console.log(require('crypto').randomBytes(32).toString('base64'))"
APP_KEYS=key1,key2,key3,key4
API_TOKEN_SALT=
ADMIN_JWT_SECRET=
TRANSFER_TOKEN_SALT=
JWT_SECRET=

CORS_ORIGINS=https://your-domain.com

DATABASE_CLIENT=mysql
DATABASE_HOST=localhost
DATABASE_PORT=3306
DATABASE_NAME=<DB_NAME>
DATABASE_USERNAME=<DB_USER>
DATABASE_PASSWORD=<DB_PASSWORD>
DATABASE_SSL=false

# MusicBrainz requires a real contact or it rate-limits/blocks requests
APP_USER_AGENT=MyMediaManager/1.0 (you@your-domain.com)

# Optional API keys
DISCOGS_TOKEN=
SPOTIFY_CLIENT_ID=
SPOTIFY_CLIENT_SECRET=
```

> Use fresh, unique secrets in production — do not reuse development values.

## 4. Configure DNS

Point an `A` record for `your-domain.com` at the server's public IP.

## 5. Configure nginx

Templates live in `build/nginx/`:

- `your-domain.com.conf` -> `/etc/nginx/sites-available/your-domain.com`
- `mmm-security-headers.conf` and `mmm-strapi-proxy.conf` -> `/etc/nginx/snippets/`

Replace the domain, certificate paths, web root, backend port (`<BACKEND_PORT>`,
in `mmm-strapi-proxy.conf`) and `<ADMIN_IP>`. What it does:

- Serves the Angular build at `/` with HSTS and a Content-Security-Policy. The
  CSP's `script-src-attr` hash only allows the `onload="this.media='all'"`
  handler Angular's critical-CSS inlining adds; if the build ever emits a
  different inline handler, update the hash or the stylesheet will not apply.
- Proxies `/uploads/` (public cover images), `/api` and the admin paths to
  Strapi. The admin panel and admin APIs are restricted to one IP.
- Rate-limits `/api/auth/` (5/min, burst 5) and the import/export endpoints.
- Overwrites `X-Forwarded-For` with the real client address; Strapi trusts it
  via `proxy: { koa: true, maxIpsCount: 1 }` in `config/server.ts`.

Notes:
- Obtain a TLS certificate however you prefer (e.g. `certbot --nginx -d your-domain.com`).

Create the web root and enable the site:

```bash
sudo mkdir -p /path/to/webroot
sudo ln -s /etc/nginx/sites-available/your-domain.com /etc/nginx/sites-enabled/
```

## 6. Build and run the backend

```bash
npm --prefix /path/to/app/backend ci
npm --prefix /path/to/app/backend run build
pm2 start npm --name app-backend --cwd /path/to/app/backend -- run start
pm2 save
```

Strapi auto-creates its tables on first boot. Visit
`https://your-domain.com/admin` to create the first admin account.

## 7. (Optional) Migrate existing data and uploads

To move content and uploaded images from another instance (e.g. a development
SQLite database), use Strapi's data transfer feature. The export bundles both
the data and the upload assets, and migrates cleanly across database engines.

On the source instance (server stopped):

```bash
npx strapi export --no-encrypt --file data-export
```

Copy `data-export.tar.gz` to the server, then on the target (server stopped):

```bash
npx strapi import --file data-export.tar.gz
```

Import replaces the target database, so only run it on a fresh deployment.
Both instances must run the same Strapi version.

## 8. Build and publish the frontend

`frontend/src/environments/environment.prod.ts` uses an empty `apiBaseUrl` so
requests stay same-origin behind the proxy.

```bash
npm --prefix /path/to/app/frontend ci
npm --prefix /path/to/app/frontend run build
sudo rm -rf /path/to/webroot/*
sudo cp -r /path/to/app/frontend/dist/my-media-manager/* /path/to/webroot/
```

## 9. Reload nginx and verify

```bash
sudo nginx -t
sudo systemctl reload nginx

curl -I https://your-domain.com
curl -o /dev/null -s -w "%{http_code}\n" https://your-domain.com/api/albums
```

The site should return `200`; protected write endpoints (e.g.
`/api/albums/import`) should return `401` without authentication.
</CodeContent>
<parameter name="EmptyFile">false

## Scripted redeploys (from the workstation)

After the one-time setup above, redeploy both halves from this checkout.
Copy `deploy/deploy.env.example` to `deploy/deploy.env` (gitignored) and fill
in the server's host, ssh user, backend directory, web root and pm2 process
name, then:

```bash
DEPLOY_DRY_RUN=1 npm run deploy:prod
npm run deploy:prod
```

`deploy:prod` builds the frontend locally, then `build/deploy.sh`:
- rsyncs `backend/` to `DEPLOY_BACKEND_DIR` (skipping everything in
  `build/deploy-exclude.txt`: `.env`, `node_modules`, `dist`, `public/uploads`,
  local databases, tests), runs `npm ci` only when package files changed, runs
  `npm run build` and `pm2 restart $DEPLOY_PM2_NAME` when anything changed;
- rsyncs `frontend/dist/my-media-manager/` to `DEPLOY_WEB_DIR` with `--delete`.

Options: `DEPLOY_PARTS=backend` or `DEPLOY_PARTS=frontend` to deploy one half,
`DEPLOY_DELETE=1`, `DEPLOY_FORCE_BUILD=1`, `DEPLOY_NO_RELOAD=1` (see the
header of `build/deploy.sh`). `deploy/deploy.sh --env production` is the
non-interactive entry point for build tooling (`--describe` lists its options).
