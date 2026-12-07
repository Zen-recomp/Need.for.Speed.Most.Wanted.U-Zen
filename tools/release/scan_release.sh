#!/bin/bash
# Checks a checkout (default: this one) for anything that must never be shared: game files, keys,
# generated code, built binaries, caches and logs. Run it before you publish. Exit 1 = do not publish.
set -uo pipefail
DIR="${1:-$(cd "$(dirname "$0")/../.." && pwd)}"
cd "$DIR" || exit 2
bad=0
flag() { echo "FOUND: $*"; bad=1; }
if git rev-parse --git-dir >/dev/null 2>&1; then
  FILES="$(git ls-files)"
  HIST="$(git log --all --name-only --format= | sort -u)"
else
  FILES="$(find . -type f ! -path './.git/*' | sed 's#^\./##')"
  HIST=""
fi
pattern='(^|/)(game_wiiu|gen|build-mac|extracted)/|\.(wua|wud|wux|rpx|rpl|app|dylib|o|a|bin|h264|bfsar|bfstm|szs|sarc|gtx|bfres|pipelinecache|metallib)$|(^|/)(keys\.txt|ttt2|title\.tik|title\.tmd|function_table\.cpp|shard_[0-9]+\.cpp|sources\.cmake|pipelines\.list|play\.log)$'
echo "$FILES" | grep -E -i "$pattern" | while read -r f; do [ -n "$f" ] && echo "FOUND file: $f"; done | grep . && bad=1
[ -n "$HIST" ] && echo "$HIST" | grep -E -i "$pattern" | while read -r f; do [ -n "$f" ] && echo "FOUND in git history: $f"; done | grep . && bad=1
# Generated code and Wii U keys look like this inside a file.
echo "$FILES" | grep -v '^tools/release/' | while read -r f; do
  [ -f "$f" ] || continue
  if grep -I -l -E 'PPCContext& ctx\) \{ *// *0x0[0-9A-F]{7}|^\s*sub_0[0-9A-F]{7}\(ctx, base\);$' "$f" >/dev/null 2>&1; then echo "FOUND generated-looking code: $f"; fi
  if grep -I -i -l -E '(common|title)[ _-]?key *[=:] *[0-9a-f]{32}' "$f" >/dev/null 2>&1; then echo "FOUND a key: $f"; fi
done | grep . && bad=1
# Big files are suspicious (the largest file we ship is the patch, under 1 MB).
echo "$FILES" | while read -r f; do [ -f "$f" ] && [ "$(wc -c < "$f")" -gt 2000000 ] && echo "FOUND large file: $f"; done | grep . && bad=1
if [ "$bad" = 0 ]; then echo "scan_release: clean"; else echo "scan_release: NOT clean, do not publish"; exit 1; fi
