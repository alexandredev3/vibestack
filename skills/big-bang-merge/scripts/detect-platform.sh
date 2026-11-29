#!/usr/bin/env bash
# Print where a repo is hosted, as key=value lines on stdout.
#
# Usage: detect-platform.sh [repo-path]
#   repo-path defaults to the current repo.
#
# Keys:
#   host           host parsed from origin's URL (credentials and port removed)
#   platform       github | gitlab | unknown
#   cli            gh | glab | none (the CLI for platform, when installed)
#   authed         yes | no (whether cli is logged in for host)
#   platform_user  the logged-in username, empty when authed=no
#   trunk          default branch: origin/HEAD, else main, else master; empty if none
#
# Exits 1 outside a git repo or without an origin remote. Never prints the
# remote URL, which can carry a token.
set -u

case "${1:-}" in
-h|--help) sed -n '2,/^set -u/p' "$0" | sed '$d; s/^# \{0,1\}//'; exit 0 ;;
esac

repo="${1:-.}"
cd "$repo" 2>/dev/null || { echo "error: no such directory: $repo" >&2; exit 1; }
git rev-parse --git-dir >/dev/null 2>&1 || { echo "error: not a git repo: $repo" >&2; exit 1; }
url=$(git remote get-url origin 2>/dev/null) || { echo "error: no origin remote" >&2; exit 1; }

host=""
case "$url" in
*://*) rest=${url#*://}; rest=${rest#*@}; host=${rest%%/*}; host=${host%%:*} ;;
*@*:*) rest=${url#*@}; host=${rest%%:*} ;;
esac

has() { command -v "$1" >/dev/null 2>&1; }

platform=unknown
case "$host" in
github.com) platform=github ;;
gitlab.com) platform=gitlab ;;
"") ;;
*)
	if has glab && glab auth status --hostname "$host" >/dev/null 2>&1; then platform=gitlab
	elif has gh && gh auth status --hostname "$host" >/dev/null 2>&1; then platform=github
	else
		case "$host" in
		*gitlab*) platform=gitlab ;;
		*github*) platform=github ;;
		esac
	fi
	;;
esac

cli=none
case "$platform" in
github) has gh && cli=gh ;;
gitlab) has glab && cli=glab ;;
esac

platform_user=""
case "$cli" in
gh) platform_user=$(gh api user --hostname "$host" --jq .login 2>/dev/null) ;;
glab)
	json=$(glab api user --hostname "$host" 2>/dev/null)
	if has jq; then platform_user=$(printf '%s' "$json" | jq -r '.username // empty' 2>/dev/null)
	else platform_user=$(printf '%s\n' "$json" | sed -n 's/.*"username": *"\([^"]*\)".*/\1/p' | head -1)
	fi
	;;
esac
authed=no
[ -n "$platform_user" ] && authed=yes

trunk=""
if head_ref=$(git symbolic-ref --quiet --short refs/remotes/origin/HEAD 2>/dev/null); then
	trunk=${head_ref#origin/}
else
	for b in main master; do
		if git show-ref --verify --quiet "refs/remotes/origin/$b"; then trunk=$b; break; fi
	done
	if [ -z "$trunk" ]; then
		for b in main master; do
			if git show-ref --verify --quiet "refs/heads/$b"; then trunk=$b; break; fi
		done
	fi
fi

printf 'host=%s\nplatform=%s\ncli=%s\nauthed=%s\nplatform_user=%s\ntrunk=%s\n' \
	"$host" "$platform" "$cli" "$authed" "$platform_user" "$trunk"
