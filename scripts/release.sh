#!/usr/bin/env bash
# Yeni sürüm çıkarır: pubspec.yaml'daki sürümü günceller, commit + etiket atar ve push'lar.
# GitHub Actions etiketi görünce APK'yı derleyip Releases sayfasına koyar.
#
# Kullanım:  ./scripts/release.sh 1.2.0
set -euo pipefail

VERSION="${1:-}"
VERSION="${VERSION#v}"
if ! [[ "$VERSION" =~ ^([0-9]+)\.([0-9]+)\.([0-9]+)$ ]]; then
  echo "Kullanım: $0 X.Y.Z   (ör. $0 1.2.0)" >&2
  exit 1
fi
BUILD=$(( BASH_REMATCH[1] * 10000 + BASH_REMATCH[2] * 100 + BASH_REMATCH[3] ))
TAG="v$VERSION"

cd "$(dirname "$0")/.."

if [ -n "$(git status --porcelain)" ]; then
  echo "Commit edilmemiş değişiklikler var, önce onları commit'leyin." >&2
  exit 1
fi
if git rev-parse "$TAG" >/dev/null 2>&1; then
  echo "$TAG etiketi zaten var." >&2
  exit 1
fi

sed -i.bak -E "s/^version: .*/version: $VERSION+$BUILD/" pubspec.yaml && rm -f pubspec.yaml.bak
git add pubspec.yaml
git commit -m "Sürüm $VERSION"
git tag -a "$TAG" -m "Çay Ocağı $VERSION"
git push origin HEAD "$TAG"

echo "✅ $TAG gönderildi. Derleme durumunu GitHub > Actions sekmesinden izleyebilirsiniz."
