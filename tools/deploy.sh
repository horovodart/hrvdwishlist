#!/usr/bin/env bash
# Puts the wishlist live, the same way as the bar bot (horovodart/hrvdbarbot):
# tests → server on Cloudflare → screens to the default branch (GitHub Actions publishes them)
# → the bot's menu button with a fresh address → the live server answers with this version.
#
#   tools/deploy.sh "what changed"   — commit the changes, then put everything live
#   tools/deploy.sh                  — put live what is already committed
#
# Needs .env.local (never in git) with CLOUDFLARE_API_TOKEN ("Edit Cloudflare Workers" + D1 Edit)
# and, to refresh the bot's menu button, BOT_TOKEN. Nothing goes out if the tests fail.
# Until 30.09.2026 this script deployed the Google Apps Script backend; that one is frozen now.
set -uo pipefail
cd "$(dirname "$0")/.."

API="https://hrvd-wishlist.horovod.workers.dev/"
PAGES_URL="https://horovodart.github.io/hrvdwishlist/"
MSG="${1:-}"
[ -f .env.local ] && . ./.env.local
export CLOUDFLARE_API_TOKEN="${CLOUDFLARE_API_TOKEN:-}"

die () { echo; echo "✗ $1"; exit 1; }

[ -n "$CLOUDFLARE_API_TOKEN" ] || die "No CLOUDFLARE_API_TOKEN in .env.local: the server can't be deployed."
grep -q "API: '$API'" public/config.js || die "public/config.js doesn't point at $API: nothing was deployed."

# 1. Tests. Nothing else runs if they fail.
npm test >/dev/null 2>&1 || die "Tests failed, nothing was deployed (npm test shows why)."
node tools/build-gs.mjs --check >/dev/null || die "apps-script/Shared.gs is out of date: run node tools/build-gs.mjs."
echo "✓ tests"

# 2. The screens go out from the default branch: make sure this copy has everything that is
#    there before committing or changing anything. (ls-remote: git's own wording is translated.)
DEFAULT="$(git ls-remote --symref origin HEAD 2>/dev/null | sed -n 's#^ref: refs/heads/\(.*\)[[:space:]]HEAD$#\1#p')"
[ -n "$DEFAULT" ] || die "Could not find the repository's default branch."
git fetch -q origin "$DEFAULT" || die "git fetch of $DEFAULT failed."
git merge-base --is-ancestor FETCH_HEAD HEAD \
  || die "$DEFAULT has commits this copy doesn't have: pull them first, nothing was deployed."

# 3. Commit, if there are changes. New files must be added on purpose (git add), so that a
#    stray local file, a secret say, never goes out with a release.
NEW="$(git ls-files --others --exclude-standard)"
[ -z "$NEW" ] || die "New files that aren't in git yet — git add them or put them in .gitignore, nothing was deployed:
$NEW"
if [ -n "$(git status --porcelain)" ]; then
  [ -n "$MSG" ] || die "There are uncommitted changes: pass a message, tools/deploy.sh \"what changed\"."
  git add -u && git commit -q -m "$MSG" || die "Commit failed."
fi
VERSION="$(git rev-parse --short HEAD)"

# 4. The server on Cloudflare first: it must keep answering the screens Telegram still has cached.
#    A wrangler request once hung for 11 minutes, so each attempt gets 3 minutes, three attempts.
#    On timeout the whole process group is stopped, so an abandoned attempt can't finish later
#    and put an older version back.
timeout_group () {   # timeout_group SECONDS command…
  perl -e '
    my $t = shift; my $pid = fork; die "fork: $!" unless defined $pid;
    if (!$pid) { setpgrp(0, 0); exec @ARGV or exit 127 }
    $SIG{ALRM} = sub { kill "TERM", -$pid; sleep 5; kill "KILL", -$pid; exit 124 };
    alarm $t; waitpid($pid, 0);
    exit($? & 127 ? 128 + ($? & 127) : $? >> 8);
  ' "$@"
}
[ -d worker/node_modules ] || (cd worker && npm install --silent) || die "npm install in worker/ failed."
LOG="$(mktemp)"
for try in 1 2 3; do
  (cd worker && timeout_group "${WRANGLER_TIMEOUT:-180}" npx --yes wrangler deploy --var "VERSION:$VERSION" </dev/null >"$LOG" 2>&1) \
    && grep -q "Current Version ID" "$LOG" && break
  echo "  wrangler: attempt $try failed, trying again"
  [ "$try" = 3 ] && { tail -20 "$LOG"; die "wrangler deploy failed."; }
  sleep 5
done
echo "✓ server: $API"

# 5. The screens: GitHub Actions publishes public/ from the default branch.
git push -q origin "HEAD:$DEFAULT" || die "git push to $DEFAULT failed (the server is already updated)."
echo "✓ screens: pushed to $DEFAULT, GitHub publishes $PAGES_URL in a minute or two"

# 6. The bot's menu button with a fresh address, so Telegram doesn't keep an old copy.
if [ -n "${BOT_TOKEN:-}" ]; then
  URL="${PAGES_URL}?v=$VERSION"
  curl -s -X POST "https://api.telegram.org/bot$BOT_TOKEN/setChatMenuButton" -H 'Content-Type: application/json' \
    -d "{\"menu_button\":{\"type\":\"web_app\",\"text\":\"Вишлист\",\"web_app\":{\"url\":\"$URL\"}}}" | grep -q '"ok":true' \
    && echo "✓ bot menu button: $URL" || echo "! Could not update the bot's menu button"
else
  echo "! No BOT_TOKEN in .env.local: the bot's menu button was not refreshed"
fi

# 7. The live server must answer with this version.
for i in 1 2 3 4 5; do
  curl -s --max-time 15 "$API" | grep -q "\"version\":\"$VERSION\"" \
    && { echo "✓ the server answers with version $VERSION"; echo; echo "Done."; exit 0; }
  sleep $((i * 2))
done
die "The server doesn't answer with version $VERSION yet: check $API"
