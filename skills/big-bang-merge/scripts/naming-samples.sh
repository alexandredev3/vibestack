#!/usr/bin/env bash
# Sample branch names, commit subjects, and PR/MR titles, so new branches and
# commits can copy the user's own naming style, else the project's.
#
# Usage: naming-samples.sh [-n count] [repo-path]
#   -n         samples of each kind (default 10)
#   repo-path  defaults to the current repo
#
# Output, key=value lines:
#   user_email     git config user.email
#   platform_user  from detect-platform.sh; empty when the CLI isn't logged in
#   source         user | project | none
#   branch=...     one line per sampled branch name
#   commit=...     one line per sampled commit subject
#   mr_title=...   one line per sampled PR/MR title (needs a logged-in CLI)
#
# source=user needs 3 or more of the user's own branches. They come from the
# user's PRs/MRs when the CLI is logged in, which keeps the names of merged
# and deleted branches, and from local and origin branches whose tip commit
# has the user's email. With fewer than 3, the same lookup runs over everyone
# else for source=project. With fewer than 3 again, source=none and no
# samples are printed.
set -u

n=10
while [ $# -gt 0 ]; do
	case "$1" in
	-n) [ $# -ge 2 ] || { echo "error: -n needs a number" >&2; exit 2; }; n=$2; shift 2 ;;
	-h|--help) sed -n '2,/^set -u/p' "$0" | sed '$d; s/^# \{0,1\}//'; exit 0 ;;
	-*) echo "error: unknown option: $1" >&2; exit 2 ;;
	*) break ;;
	esac
done
case "$n" in ''|*[!0-9]*) echo "error: -n needs a number" >&2; exit 2 ;; esac

here=$(cd "$(dirname "$0")" && pwd)
repo="${1:-.}"
cd "$repo" 2>/dev/null || { echo "error: no such directory: $repo" >&2; exit 1; }
git rev-parse --git-dir >/dev/null 2>&1 || { echo "error: not a git repo: $repo" >&2; exit 1; }

cli=none authed=no platform_user="" trunk=""
if info=$("$here/detect-platform.sh" . 2>/dev/null); then
	while IFS='=' read -r k v; do
		case "$k" in
		cli) cli=$v ;;
		authed) authed=$v ;;
		platform_user) platform_user=$v ;;
		trunk) trunk=$v ;;
		esac
	done <<EOF
$info
EOF
fi
email=$(git config user.email 2>/dev/null)

# branch= and mr_title= lines from the user's PRs/MRs ($1=user) or everyone
# else's ($1=project).
cli_samples() {
	[ "$authed" = yes ] || return 0
	case "$cli" in
	gh)
		if [ "$1" = user ]; then
			gh pr list --author @me --state all --limit "$n" --json headRefName,title \
				--jq '.[] | "branch=" + .headRefName, "mr_title=" + .title' 2>/dev/null
		else
			gh pr list --state all --limit "$n" --json headRefName,title,author \
				--jq '.[] | select(.author.login != "'"$platform_user"'") | "branch=" + .headRefName, "mr_title=" + .title' 2>/dev/null
		fi
		;;
	glab)
		if [ "$1" = user ]; then
			glab mr list --author "$platform_user" --all --per-page "$n" -F json \
				--jq '.[] | "branch=" + .source_branch, "mr_title=" + .title' 2>/dev/null
		else
			glab mr list --all --per-page "$n" -F json \
				--jq '.[] | select(.author.username != "'"$platform_user"'") | "branch=" + .source_branch, "mr_title=" + .title' 2>/dev/null
		fi
		;;
	esac
}

# branch= lines from local and origin branches, newest first, split by
# whether the tip commit carries the user's email.
git_branches() {
	git for-each-ref --sort=-committerdate --format='%(authoremail)%09%(refname)' refs/heads refs/remotes/origin 2>/dev/null |
		awk -F'\t' -v me="<$email>" -v who="$1" -v trunk="$trunk" '
			{ name = $2; sub("^refs/heads/", "", name); sub("^refs/remotes/origin/", "", name) }
			name == "HEAD" || name == trunk || name == "main" || name == "master" { next }
			{ mine = (me != "<>" && tolower($1) == tolower(me)) }
			(who == "user" && mine) || (who == "project" && !mine) { print "branch=" name }'
}

git_commits() {
	git log --all --no-merges --format='%ae%x09%s' -n 500 2>/dev/null |
		awk -F'\t' -v me="$email" -v who="$1" -v n="$n" '
			{ mine = (me != "" && tolower($1) == tolower(me)) }
			((who == "user" && mine) || (who == "project" && !mine)) && c < n { print "commit=" $2; c++ }'
}

collect() {
	{ cli_samples "$1"; git_branches "$1"; } |
		awk -v n="$n" '
			/^branch=/ { b = substr($0, 8); if (seen[b]++ || nb >= n) next; nb++; print; next }
			/^mr_title=/ { if (nt >= n) next; nt++; print }'
}

count_branches() { printf '%s\n' "$1" | grep -c '^branch=' || true; }

source=none lines="" commits=""
user_lines=$(collect user)
if [ "$(count_branches "$user_lines")" -ge 3 ]; then
	source=user lines=$user_lines commits=$(git_commits user)
else
	project_lines=$(collect project)
	if [ "$(count_branches "$project_lines")" -ge 3 ]; then
		source=project lines=$project_lines commits=$(git_commits project)
	fi
fi

printf 'user_email=%s\nplatform_user=%s\nsource=%s\n' "$email" "$platform_user" "$source"
[ "$source" = none ] && exit 0
printf '%s\n' "$lines" | grep '^branch='
[ -n "$commits" ] && printf '%s\n' "$commits"
printf '%s\n' "$lines" | grep '^mr_title='
exit 0
