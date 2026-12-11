#!/data/data/com.termux/files/usr/bin/bash
set -e
TAG="${1:-v1.0.0}"
MSG="${2:-release: UK ANIMES webOS $TAG}"

git add -A
if ! git diff --cached --quiet; then
  git commit -m "$MSG"
fi
git push -u origin main
git tag -f "$TAG"
git push -f origin "$TAG"

echo ">>> Waiting for GitHub Actions to pack IPK..."
sleep 6
RUN_ID=$(gh run list --limit 1 --json databaseId --jq '.[0].databaseId')
gh run watch "$RUN_ID" --exit-status

mkdir -p /sdcard/Download/UKAnimes-webOS
rm -f /sdcard/Download/UKAnimes-webOS/*.ipk
gh run download "$RUN_ID" -n UKAnimes-webos-ipk -D /sdcard/Download/UKAnimes-webOS
ls -lh /sdcard/Download/UKAnimes-webOS/
echo ">>> Direct Download Link:"
echo "https://github.com/ukamanboss/uk-animes-webos/releases/latest/download/UK-ANIMES-webos.ipk"
