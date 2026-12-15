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

1. `npm test` is green. A hook in `.claude/settings.json` runs it before every `git push` and
   blocks the push if it fails; don't bypass it.
2. If the change touches the Worker's logic (`worker/`), `public/lib/shared.js`, access and
   roles, or how wishes and votes are stored, run the `release-reviewer` agent on the changes
   since the last release and fix what it marks as blocking. Texts, styling, images, docs and
   settings go without it: the review takes minutes.
3. `tools/deploy.sh "what changed"` (same as `npm run deploy`): tests → `wrangler deploy` of the
   Worker → push to the default branch → bot menu button with a fresh `?v=<commit>` address →
   checks the live Worker answers with this version. It needs `.env.local` with
   `CLOUDFLARE_API_TOKEN` and `BOT_TOKEN`. Миша no longer releases from a Mac; in the cloud:
   - The **"HOROVOD apps"** cloud environment injects the Cloudflare key through its proxy (no
     variable holds it). Release the Worker with `npm test`, then from `worker/`:
     `npm install && CLOUDFLARE_API_TOKEN=proxy-injected WRANGLER_SEND_METRICS=false npx wrangler deploy --var VERSION:$(git rev-parse --short HEAD)`,
     then check `GET https://hrvd-wishlist.horovod.workers.dev/` shows that version. First make
     sure the live version (`GET /`) is in the default branch's history and that the `worker/`
     diff from it to what you deploy is only the intended change.
   - **No bot key in the cloud:** Telegram takes it in the request address, so the proxy can't
     add it, and the menu button can't be refreshed from here. Screens go out by pushing to the
     default branch (GitHub Actions stamps `?v=` on the files); tell Миша an old cached copy may
     show until the menu button gets a fresh address.

- **Screens** are published by `.github/workflows/pages.yml` (runs `npm test`, stamps `?v=<commit>`
  on the files, publishes `public/` to `https://horovodart.github.io/hrvdwishlist/`) — only from
  the repository's **default branch**, currently `claude/bold-cerf-acz1wo`, not `main`. Pushing
  there publishes the screens without deploying the Worker, so don't push there to release.
- `apps-script/`, its tests and the Apps Script code still mention the old Pages address
  `popovnehuligan.github.io/hrvdhub/`; that is history, not the live address.
