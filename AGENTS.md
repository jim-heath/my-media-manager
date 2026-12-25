# Deployment

- Deploy interface: `deploy/deploy.sh --env production [--describe]` runs `npm run deploy:prod` (root package.json). There is no build/release.sh here.
- `build/deploy.sh` reads server settings from `deploy/deploy.env` (gitignored; template `deploy/deploy.env.example`; environment values win). It syncs backend source (minus `build/deploy-exclude.txt`) to `DEPLOY_BACKEND_DIR`, rebuilds there and restarts pm2 `DEPLOY_PM2_NAME`; the frontend build goes to `DEPLOY_WEB_DIR`. Never remove `/public/uploads/` or `/.env` from the exclude list. Preview with `DEPLOY_DRY_RUN=1`.
- This is a public repo: never commit server-specific deploy details (hosts, users, server paths, IPs, ports, nginx copies). They belong in `deploy/deploy.env` or `deploy/local/` (both gitignored). Mentioning the public demo URL is fine.
