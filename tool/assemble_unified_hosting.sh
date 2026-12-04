#!/usr/bin/env bash
# Assemble Flutter admin + Vite marketplace into one static tree:
#   {SITE_PREFIX}/admin/  → Flutter dashboard
#   {SITE_PREFIX}/shop/   → marketplace storefront
#   {SITE_PREFIX}/        → marketing landing (site root of the deploy folder)
#
# Firebase Hosting (default):
#   SITE_PREFIX=  OUT=hosting-unified
#   → https://jon-sport.web.app/admin/  and  /shop/
#
# GitHub Pages project site:
#   SITE_PREFIX=/binisoft-ad  OUT=build/web
#   → https://kresha325.github.io/binisoft-ad/admin/  and  .../shop/
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
MARKETPLACE_DIR="${MARKETPLACE_DIR:-$ROOT/../Binisoft-marketplace}"
OUT="${OUT:-$ROOT/hosting-unified}"
# No trailing slash. Empty = site root (Firebase). Project Pages: /binisoft-ad
SITE_PREFIX="${SITE_PREFIX:-}"
SITE_PREFIX="${SITE_PREFIX%/}"

ADMIN_HREF="${SITE_PREFIX}/admin/"
SHOP_BASE="${SITE_PREFIX}/shop/"
# Absolute path links for marketing (work on both hosts)
ADMIN_LOGIN_LINK="${ADMIN_HREF}#/login"
ADMIN_REGISTER_LINK="${ADMIN_HREF}#/register"
SHOP_HOME_LINK="${SHOP_BASE}"

if [[ ! -d "$MARKETPLACE_DIR" ]]; then
  echo "Marketplace repo not found at: $MARKETPLACE_DIR"
  echo "Set MARKETPLACE_DIR=/path/to/Binisoft-marketplace"
  exit 1
fi

FLUTTER_FIREBASE_ARGS=()
PWA_STRATEGY=offline-first
if [[ -n "${FIREBASE_WEB_CONFIG:-}" ]]; then
  FIREBASE_WEB_CONFIG="$(python3 -c 'from pathlib import Path; import sys; print(Path(sys.argv[1]).resolve())' "$FIREBASE_WEB_CONFIG")"
  CONFIG_VALUES="$(python3 - "$FIREBASE_WEB_CONFIG" <<'CONFIG'
import json
import re
import sys

with open(sys.argv[1], encoding="utf-8") as source:
    config = json.load(source)
for key in ("projectId", "apiKey", "appId", "messagingSenderId", "authDomain", "storageBucket"):
    value = config.get(key)
    if not isinstance(value, str) or not re.fullmatch(r"[a-zA-Z0-9_.:-]+", value):
        sys.exit(f"Missing or invalid Firebase web configuration field: {key}")
    print(value)
CONFIG
)"
  FIREBASE_VALUES=()
  while IFS= read -r value; do
    FIREBASE_VALUES+=("$value")
  done <<< "$CONFIG_VALUES"
  export VITE_FIREBASE_PROJECT_ID="${FIREBASE_VALUES[0]}"
  export VITE_FIREBASE_API_KEY="${FIREBASE_VALUES[1]}"
  export VITE_FIREBASE_APP_ID="${FIREBASE_VALUES[2]}"
  export VITE_FIREBASE_MESSAGING_SENDER_ID="${FIREBASE_VALUES[3]}"
  export VITE_FIREBASE_AUTH_DOMAIN="${FIREBASE_VALUES[4]}"
  export VITE_FIREBASE_STORAGE_BUCKET="${FIREBASE_VALUES[5]}"
  for field in PROJECT_ID API_KEY APP_ID MESSAGING_SENDER_ID AUTH_DOMAIN STORAGE_BUCKET; do
    variable="VITE_FIREBASE_$field"
    FLUTTER_FIREBASE_ARGS+=("--dart-define=BINISOFT_FIREBASE_$field=${!variable}")
  done
  export VITE_DASHBOARD_APP_URL="${ADMIN_HREF}#"
  PWA_STRATEGY=none
fi

echo "==> Cleaning $OUT"
rm -rf "$OUT"
mkdir -p "$OUT/admin" "$OUT/shop"

# Keep Flutter output outside $OUT so `cp` never copies a directory onto itself
# (OUT=build/web on GitHub Pages would collide with --output build/web/admin).
FLUTTER_OUT="$ROOT/build/flutter-admin"
rm -rf "$FLUTTER_OUT"

echo "==> Building Flutter admin (base-href ${ADMIN_HREF})"
cd "$ROOT"
flutter pub get
flutter build web \
  --release \
  --pwa-strategy="$PWA_STRATEGY" \
  --no-web-resources-cdn \
  --base-href "${ADMIN_HREF}" \
  --output "$FLUTTER_OUT" ${FLUTTER_FIREBASE_ARGS[@]+"${FLUTTER_FIREBASE_ARGS[@]}"}
dart run tool/patch_web_bootstrap.dart "$FLUTTER_OUT/flutter_bootstrap.js"
# Optional sharp favicon when tool exists
if [[ -f "$ROOT/tool/generate_app_icon_square.dart" ]]; then
  dart run tool/generate_app_icon_square.dart 2>/dev/null || true
fi
cp -R "$FLUTTER_OUT/." "$OUT/admin/"
if [[ -n "${FIREBASE_WEB_CONFIG:-}" ]]; then
  python3 - "$FIREBASE_WEB_CONFIG" "$OUT/admin/firebase_early.js" <<'CONFIG'
import json
import sys
from pathlib import Path

configuration = json.loads(Path(sys.argv[1]).read_text(encoding="utf-8"))
script = Path(sys.argv[2])
script.write_text(
    "window.__BINISOFT_FIREBASE_CONFIG = " + json.dumps(configuration) + ";\n"
    + script.read_text(encoding="utf-8"),
    encoding="utf-8",
)
CONFIG
fi

echo "==> Building marketplace (BASE_PATH=${SHOP_BASE})"
cd "$MARKETPLACE_DIR"
if [[ -f package-lock.json ]]; then
  npm ci --prefer-offline 2>/dev/null || npm install
else
  npm install
fi
# Browser uses cloudfunctions on github.io; same-origin on Firebase when unset.
# Always bake cloud API as fallback via runtime detect in config.js.
BASE_PATH="${SHOP_BASE}" npm run build
if [[ -n "$SITE_PREFIX" ]]; then
  BASE_PATH="${SHOP_BASE}" node tool/generate-store-paths.mjs
fi
cp dist/index.html dist/404.html 2>/dev/null || true
cp -R dist/. "$OUT/shop/"

echo "==> Marketing + privacy at site root"
cp "$ROOT/web/marketing/index.html" "$OUT/index.html"
cp "$ROOT/web/marketing/privacy.html" "$OUT/privacy.html"

python3 - "$OUT/index.html" "$SITE_PREFIX" <<'PY'
import sys
from pathlib import Path
path = Path(sys.argv[1])
prefix = sys.argv[2].rstrip("/")  # "" or "/binisoft-ad"
html = path.read_text(encoding="utf-8")
# Legacy absolute marketplace URL → local shop path
html = html.replace("https://kresha325.github.io/Binisoft-marketplace/", "shop/")
# Legacy app/ paths → admin/
html = html.replace("app/#/login", "admin/#/login")
html = html.replace("app/#/register", "admin/#/register")
path.write_text(html, encoding="utf-8")
print(f"Patched marketing links (prefix={prefix or '/'})")
PY

# Legacy /app → /admin (bookmark compatibility)
mkdir -p "$OUT/app"
cat > "$OUT/app/index.html" <<EOF
<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="utf-8">
  <meta http-equiv="refresh" content="0;url=../admin/#/login">
  <link rel="canonical" href="../admin/#/login">
  <title>Redirecting…</title>
  <script>location.replace('../admin/' + (location.hash || '#/login'));</script>
</head>
<body>
  <p>Moved to <a href="../admin/#/login">admin</a>.</p>
</body>
</html>
EOF

if [[ -d "$OUT/admin/icons" ]]; then
  cp -R "$OUT/admin/icons" "$OUT/icons" 2>/dev/null || true
fi
if [[ -f "$OUT/admin/favicon.png" ]]; then
  cp "$OUT/admin/favicon.png" "$OUT/favicon.png" 2>/dev/null || true
fi

cat > "$OUT/404.html" <<EOF
<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="utf-8">
  <title>Not found</title>
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <style>body{font-family:system-ui;padding:2rem;max-width:32rem;margin:auto}</style>
</head>
<body>
  <h1>Not found</h1>
  <p><a href="${SHOP_BASE}">Marketplace</a> · <a href="${ADMIN_HREF}#/login">Admin</a></p>
</body>
</html>
EOF

touch "$OUT/.nojekyll"

echo "==> Done: $OUT"
du -sh "$OUT" "$OUT/admin" "$OUT/shop" 2>/dev/null || true
if [[ -n "$SITE_PREFIX" ]]; then
  echo "    Admin:  https://kresha325.github.io${ADMIN_HREF}#/login"
  echo "    Shop:   https://kresha325.github.io${SHOP_BASE}"
elif [[ -n "${FIREBASE_WEB_CONFIG:-}" ]]; then
  echo "    Admin:  https://${VITE_FIREBASE_PROJECT_ID}.web.app/admin/#/login"
  echo "    Shop:   https://${VITE_FIREBASE_PROJECT_ID}.web.app/shop/"
else
  echo "    Admin:  https://jon-sport.web.app/admin/#/login"
  echo "    Shop:   https://jon-sport.web.app/shop/"
  echo "Deploy: firebase deploy --only hosting:admin --project jon-sport"
fi
