#!/usr/bin/env bash
# Shared container build recipe for Habitica, used by BOTH the Dockerfile and
# rockcraft.yaml, so the two images are built from a single source of truth.
# If you change the build, change it here — both images pick it up.
#
# Usage: scripts/container-build.sh <deps|build>
#   deps  — install backend + client dependencies (production only)
#   build — assets, config.json, compile server and client
#
# The split into two phases exists so the Dockerfile can run `deps` before
# copying the full source tree (preserving its dependency layer caching);
# the rock build simply runs both phases in sequence.

set -euo pipefail

# Always run from the repository root, regardless of the invoking directory
cd "$(dirname "${BASH_SOURCE[0]}")/.."

# Production installs: dev dependencies (test frameworks) are omitted from the
# start — all build tooling (gulp, vite, ...) lives in `dependencies`
export NODE_ENV=production
export CI=true

deps() {
  # Ensure git clones over https
  git config --global url."https://".insteadOf git://

  # Install backend deps, skipping the postinstall script
  npm pkg set scripts.postinstall='echo "Skipping postinstall"'
  npm install

  # Install client deps, also skipping its postinstall script
  (
    cd website/client
    npm pkg set scripts.postinstall='echo "Skipping postinstall"'
    npm install
  )
}

build() {
  # Populate the habitica-images submodule if it is missing and the git
  # metadata is available (Docker build contexts exclude .git via
  # .dockerignore, so there the working tree must already contain it)
  if [ -d .git ] && [ -z "$(ls -A habitica-images 2>/dev/null)" ]; then
    git submodule update --init --depth 1 habitica-images
  fi

  # Overlay images that are missing upstream (habitica-images-missing/) onto habitica-images,
  # so that they are also picked up by the sprite build. Existing files are kept.
  cp -rn habitica-images-missing/. habitica-images/

  # Copy assets into the public directory for being included in the release
  mkdir -p website/client/public/static/mobileApp/images/
  find habitica-images \( -iname "*.gif" -o -iname "*.png" \) -exec cp -t website/client/public/static/mobileApp/images/ {} \;

  # Fail the build if referenced images are missing (checked before the URL rewrite below)
  ./scripts/check-images.sh . habitica-images

  # Replace media URLs to AWS with relative paths
  # NB: `|| true` + `xargs -r` keep the build alive when nothing matches
  # (grep exits non-zero and this script runs with `set -o pipefail`)
  { grep -rl --exclude-dir=.git --exclude-dir=node_modules "https://habitica-assets.s3.amazonaws.com/" . || true; } | xargs -r sed -i 's#https://habitica-assets.s3.amazonaws.com/#/static/#g'

  # Replace mobile app sound paths with static audio paths
  { grep -rl --exclude-dir=.git --exclude-dir=node_modules "/static/mobileApp/sounds/" . || true; } | xargs -r sed -i 's#/static/mobileApp/sounds/#/static/audio/#g'

  # Create configuration file (some values are needed for the client build already)
  cat > config.json << 'EOF'
{
"BASE_URL": "http://localhost:3000",
"NODE_ENV": "production",
"PORT": 3000,
"CRON_SAFE_MODE": "false",
"CRON_SEMI_SAFE_MODE": "false",
"DISABLE_REQUEST_LOGGING": "true",
"ENABLE_ADMIN_PANEL": "true",
"EMAIL_SERVER_AUTH_PASSWORD": "",
"EMAIL_SERVER_AUTH_USER": "",
"EMAIL_SERVER_URL": null,
"ENABLE_CONSOLE_LOGS_IN_PROD": "true",
"ENABLE_CONSOLE_LOGS_IN_TEST": "false",
"FLAG_REPORT_EMAIL": "",
"IGNORE_REDIRECT": "true",
"INVITE_ONLY": "false",
"MAINTENANCE_MODE": "false",
"MONGODB_POOL_SIZE": "10",
"PATH": "bin:node_modules/.bin:/usr/local/bin:/usr/bin:/bin",
"PUSH_CONFIGS_APN_ENABLED": "false",
"SESSION_SECRET": "YOUR SECRET HERE",
"SESSION_SECRET_IV": "12345678912345678912345678912345",
"SESSION_SECRET_KEY": "1234567891234567891234567891234567891234567891234567891234567891",
"TRUSTED_DOMAINS": "",
"WEB_CONCURRENCY": 1,
"ENABLE_STACKDRIVER_TRACING": "false",
"BLOCKED_IPS": "",
"LOG_AMPLITUDE_EVENTS": "false",
"RATE_LIMITER_ENABLED": "false",
"CONTENT_SWITCHOVER_TIME_OFFSET": 8
}
EOF

  # Build the server and web components
  ./node_modules/.bin/gulp build:prod
  npm run client:build
}

case "${1:-}" in
  deps) deps ;;
  build) build ;;
  *) echo "usage: $0 <deps|build>" >&2; exit 2 ;;
esac
