# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

HOROVOD Wishlist: a Telegram Mini App where the HOROVOD team keeps what it wants to buy for the
Horovod Hub rehearsal room. `README.md` describes the features, settings and the live setup.

## Language

- The app's screens and the bot's messages are in Russian. README, code comments and commit
  messages are in English.
- Commit subjects say what changed for people, in plain words
  (`Let admins export the raw wishes, for moving the backend`).
- Talk to the owner (Миша) in Russian.

## Commands

```bash
npm test                                          # every test, under a second, no install needed
node --test test/worker.test.js                   # one file
node --test --test-name-pattern="MEMBER_IDS" test/worker.test.js   # one test by name
node tools/build-gs.mjs                           # after editing public/lib/shared.js
node tools/build-gs.mjs --check                   # fails if apps-script/Shared.gs is out of date
cd public && python3 -m http.server 8000          # look at the app; demo mode only if API in config.js is empty
```

## Architecture (the parts that span several files)

- **Request flow.** `public/app.js` (screens) → `public/api.js` (`POST {action, payload, initData}`)
  → `worker/src/index.js` (Cloudflare Worker: Telegram signature check, access, actions) →
  D1 `hrvd-wishlist` (`wishes`, `votes`, `props`, `rids`, see `worker/schema.sql`); photos in KV.
  An hourly cron in the Worker retries group posts that failed, picks up groups the bot was added
  to, and sends the morning "coming up to buy" reminder.
- **One rule file, three runtimes.** `public/lib/shared.js` (wish rules, dates, money) is imported
  by the app and by the Worker, and copied into `apps-script/Shared.gs` by `tools/build-gs.mjs`.
  Because of Apps Script it must stay plain JavaScript: no DOM, Node, `Intl` or `URL`, and no
  `??`, `?.` or `1_000` (`test/apps-script.test.js` checks). Never edit `Shared.gs` by hand.
- **Access.** Members of the HOROVOD Telegram group (and groups in `ACCESS_GROUPS`) may use the
  app; the main group's admins are app admins. `ADMIN_IDS` and `MEMBER_IDS` let people in by id.
  All settings are rows in the D1 `props` table, not code; the bot key is the Worker secret
  `BOT_TOKEN`.
- **Old backends, still in the repo.** `apps-script/` is the Google Apps Script server used until
  30.09.2026; it now only answers cached app copies with the list and `MOVED_TO`. `src/`,
  `scripts/`, `Dockerfile`, `Caddyfile`, `docker-compose.yml` and `test/api|auth|bot|preview.test.js`
  are an earlier own-server version that the app no longer uses. Keep their tests passing; don't
  build on them.

## Going live

- **Screens:** `.github/workflows/pages.yml` runs `npm test`, stamps `?v=<commit>` on the files
  (Telegram keeps old copies otherwise) and publishes `public/` — but only from the repository's
  **default branch**, which is currently `claude/bold-cerf-acz1wo`, not `main`. A push to `main`
  publishes nothing until the default branch is switched in the GitHub settings.
- **Server:** from `worker/`: `npm install`, then
  `npx wrangler deploy --var VERSION:$(git rev-parse --short HEAD)` with `CLOUDFLARE_API_TOKEN`
  set. Cloud sessions don't have that token: leave the change committed and tell Миша the server
  needs a deploy from his Mac.
- **Never run `tools/deploy.sh` / `npm run deploy`.** It is from the Apps Script era: it would
  point `public/config.js` back at the frozen Google server. A hook in `.claude/settings.json`
  blocks it.
- **Before anything goes live:** `npm test` is green (the same hook runs it before every
  `git push` and blocks the push if it fails; don't bypass it), then run the `release-reviewer`
  agent on the changes since the last release and fix what it marks as blocking.
- `README.md` and old scripts give the Pages address as `popovnehuligan.github.io/hrvdhub/`; the
  repository now lives at `horovodart/hrvdwishlist`. Check the live address before relying on it.
