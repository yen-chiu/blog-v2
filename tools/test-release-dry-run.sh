#!/usr/bin/env bash
# Test the release analysis and notes generation in a disposable local Git repo.
# Never use the real production branch, credentials, publishing hooks or remote.
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
fixture="$(mktemp -d "$root/.release-smoke.XXXXXX")"
trap 'rm -rf "$fixture"' EXIT
export GIT_CONFIG_NOSYSTEM=1
export GIT_CONFIG_GLOBAL=/dev/null
export GIT_TERMINAL_PROMPT=0
unset GH_TOKEN GITHUB_TOKEN NPM_TOKEN NODE_AUTH_TOKEN GEM_HOST_API_KEY || true
mkdir -p "$fixture/home"
git init --bare --quiet -b main "$fixture/remote.git"
git init --quiet -b main "$fixture/work"
cd "$fixture/work"
git config user.name "Release smoke test"
git config user.email "release-smoke@example.invalid"
remote_url="file://$fixture/remote.git"
git remote add origin "$remote_url"
cat > package.json <<'JSON'
{
  "name": "release-smoke-fixture",
  "version": "1.0.0",
  "private": true,
  "release": {
    "branches": ["main"],
    "plugins": [
      ["@semantic-release/commit-analyzer", {"preset": "conventionalcommits"}],
      ["@semantic-release/release-notes-generator", {"preset": "conventionalcommits", "host": "https://example.invalid", "linkCompare": false, "linkReferences": false}]
    ]
  }
}
JSON
git add package.json
git commit --quiet -m "chore: initialize release fixture"
git tag v1.0.0
git commit --quiet --allow-empty -m "fix: verify release analysis"
git push --quiet --tags origin main
env -i PATH="$PATH" HOME="$fixture/home" LANG=C.UTF-8 \
  GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null GIT_TERMINAL_PROMPT=0 \
  "$root/node_modules/.bin/semantic-release" --dry-run --no-ci --repository-url "$remote_url" 2>&1 | tee "$fixture/dry-run.log"
grep -F "The next release version is 1.0.1" "$fixture/dry-run.log"
grep -E "^[[:space:]]*[*-][[:space:]]+verify release analysis" "$fixture/dry-run.log"
if git rev-parse --verify refs/tags/v1.0.1 >/dev/null 2>&1 || git --git-dir="$fixture/remote.git" rev-parse --verify refs/tags/v1.0.1 >/dev/null 2>&1; then
  echo "Dry run unexpectedly created a release tag" >&2
  exit 1
fi
