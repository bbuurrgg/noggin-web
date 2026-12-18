#!/usr/bin/env bash
# Deploy the Noggin Flutter web build to cranesofttechnologies.com/noggin over FTPS.
# Completely separate from Cebu Courts: own settings file, own folder.
#
# Usage (Git Bash, from the repo folder):
#   bash tools/deploy_web.sh              # dry run: build and list files
#   bash tools/deploy_web.sh --go         # build and upload
#   bash tools/deploy_web.sh --go --no-build   # upload existing build/web
#
# Settings: ~/.noggin_deploy (FTP_HOST, FTP_USER, FTP_PASS, FTP_ROOT, FTP_TLS, FTP_INSECURE).
# Never commit that file. Uploads only add/overwrite files; nothing on the server is deleted.
set -euo pipefail

SETTINGS="${NOGGIN_DEPLOY_SETTINGS:-$HOME/.noggin_deploy}"
BASE_HREF="/noggin/"
GO=0; BUILD=1
for arg in "$@"; do
  case "$arg" in
    --go) GO=1 ;;
    --no-build) BUILD=0 ;;
    *) echo "Unknown option: $arg" >&2; exit 2 ;;
  esac
done

[ -f "$SETTINGS" ] || { echo "Missing settings file: $SETTINGS" >&2; exit 1; }
set -a; . "$SETTINGS"; set +a
: "${FTP_HOST:?}" "${FTP_USER:?}" "${FTP_PASS:?}"
# FTP_ROOT may be empty when the FTP account's home folder is the site folder.
FTP_ROOT="${FTP_ROOT:-}"
REMOTE="ftp://$FTP_HOST/${FTP_ROOT:+$FTP_ROOT/}"

# Git Bash's own curl can fail on TLS; prefer Windows curl when present.
CURL=curl
[ -x /c/Windows/system32/curl ] && CURL=/c/Windows/system32/curl
CURL_OPTS=(-sS --ssl-reqd --ftp-create-dirs --retry 2 --user "$FTP_USER:$FTP_PASS")
[ "${FTP_INSECURE:-0}" = 1 ] && CURL_OPTS+=(-k)

if [ "$BUILD" = 1 ]; then
  # MSYS_NO_PATHCONV stops Git Bash rewriting /noggin/ into C:/Program Files/Git/noggin/.
  MSYS_NO_PATHCONV=1 flutter build web --base-href "$BASE_HREF" --no-wasm-dry-run
fi
[ -f build/web/index.html ] || { echo "No build/web/index.html" >&2; exit 1; }
grep -q "<base href=\"$BASE_HREF\">" build/web/index.html \
  || { echo "build/web was not built with --base-href $BASE_HREF" >&2; exit 1; }

mapfile -t FILES < <(cd build/web && find . -type f | sed 's|^\./||' | sort)
echo "Target: $REMOTE  (${#FILES[@]} files)"

if [ "$GO" = 0 ]; then
  printf '  %s\n' "${FILES[@]}"
  echo "Dry run. Re-run with --go to upload."
  exit 0
fi

# Back up every server file this deploy will replace, so it can be undone.
BACKUP="$HOME/noggin_backups/$(date +%Y%m%d_%H%M%S)"
mkdir -p "$BACKUP"
echo "Backing up files that will be replaced to $BACKUP"
b=0
for f in "${FILES[@]}" ; do
  mkdir -p "$BACKUP/$(dirname "$f")"
  if "$CURL" "${CURL_OPTS[@]}" -s -o "$BACKUP/$f" "$REMOTE$f" 2>/dev/null; then
    b=$((b+1))
  else
    rm -f "$BACKUP/$f"   # not on the server yet: nothing to back up
  fi
done
echo "  backed up $b existing file(s)"
echo "  to undo: upload the contents of that folder back to the same place"

# Upload index.html last so visitors never get a new index pointing at missing files.
n=0
for f in "${FILES[@]}" ; do
  [ "$f" = index.html ] && continue
  "$CURL" "${CURL_OPTS[@]}" -T "build/web/$f" "$REMOTE$f"
  n=$((n+1)); printf '\r  uploaded %d/%d' "$n" "${#FILES[@]}"
done
"$CURL" "${CURL_OPTS[@]}" -T build/web/index.html "${REMOTE}index.html"
n=$((n+1)); printf '\r  uploaded %d/%d\n' "$n" "${#FILES[@]}"
echo "Done: https://cranesofttechnologies.com$BASE_HREF"
