#!/usr/bin/env bash
# Push a stack of branches and open one draft PR (GitHub) or MR (GitLab) per
# branch, each targeting the base on its line. Then add "Part i of n" links
# to the top of every description. Prints mr=<url> lines in stack order.
#
# Usage: open-stack.sh [--dry-run] <stack-file> [repo-path]
#   --dry-run  print every push and gh/glab command instead of running it
#   repo-path  defaults to the current repo; pushes go to origin
#
# stack-file has one tab-separated line per PR/MR, in landing order:
#   <branch>	<base>	<title>	<body-file>
# base is trunk on origin or a branch from an earlier line. body-file holds
# the description without stack links. Relative paths resolve against the
# directory the script was started from. A stack of one gets no links.
#
# Re-running is safe: a branch that already has an open PR/MR reuses it.
#
# Exit codes: 0 opened; 1 bad input or a failed command; 3 pushed, but the
# platform is unknown or its CLI isn't logged in, so nothing was opened. In
# that case the "create" links from the push output print as link=<url>.
set -u

die() { echo "error: $*" >&2; exit 1; }

dry=0
while [ $# -gt 0 ]; do
	case "$1" in
	--dry-run) dry=1; shift ;;
	-h|--help) sed -n '2,/^set -u/p' "$0" | sed '$d; s/^# \{0,1\}//'; exit 0 ;;
	-*) die "unknown option: $1" ;;
	*) break ;;
	esac
done
[ $# -ge 1 ] || die "missing stack-file (see -h)"

orig=$PWD
here=$(cd "$(dirname "$0")" && pwd)
stack=$1
case "$stack" in /*) ;; *) stack="$orig/$stack" ;; esac
[ -f "$stack" ] || die "stack file not found: $stack"
cd "${2:-.}" 2>/dev/null || die "no such directory: ${2:-.}"
git rev-parse --git-dir >/dev/null 2>&1 || die "not a git repo: $PWD"

n=0
idx_of() {
	local i=0
	while [ $i -lt $n ]; do
		[ "${branches[$i]}" = "$1" ] && { echo $i; return 0; }
		i=$((i + 1))
	done
	return 1
}

line=0
while IFS=$'\t' read -r b base title body extra || [ -n "$b" ]; do
	line=$((line + 1))
	[ -z "$b" ] && continue
	{ [ -n "$base" ] && [ -n "$title" ] && [ -n "$body" ] && [ -z "$extra" ]; } ||
		die "line $line: need exactly 4 tab-separated fields"
	case "$body" in /*) ;; *) body="$orig/$body" ;; esac
	[ -f "$body" ] || die "line $line: body file not found: $body"
	git show-ref --verify --quiet "refs/heads/$b" || die "line $line: no local branch $b"
	idx_of "$b" >/dev/null && die "line $line: $b is listed twice"
	if ! idx_of "$base" >/dev/null && ! git show-ref --verify --quiet "refs/remotes/origin/$base"; then
		die "line $line: base $base is neither an earlier branch nor on origin"
	fi
	branches[$n]=$b bases[$n]=$base titles[$n]=$title bodies[$n]=$body
	n=$((n + 1))
done <"$stack"
[ $n -gt 0 ] || die "stack file has no PRs: $stack"

platform=unknown cli=none authed=no
info=$("$here/detect-platform.sh" .) || exit 1
while IFS='=' read -r k v; do
	case "$k" in
	platform) platform=$v ;;
	cli) cli=$v ;;
	authed) authed=$v ;;
	esac
done <<EOF
$info
EOF
case "$platform" in
github) ref="#" ;;
gitlab) ref="!" ;;
*) ref="" ;;
esac

run() {
	if [ $dry = 1 ]; then
		printf '+'; printf ' %q' "$@"; printf '\n'
		return 0
	fi
	"$@"
}

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

links=""
i=0
while [ $i -lt $n ]; do
	if [ $dry = 1 ]; then
		run git push -u origin "${branches[$i]}"
	else
		out=$(git push -u origin "${branches[$i]}" 2>&1) || { printf '%s\n' "$out" >&2; die "push failed: ${branches[$i]}"; }
		found=$(printf '%s\n' "$out" | grep -Eo 'https?://[^ ]+' | grep -E 'merge_requests/new|/pull/new/')
		[ -n "$found" ] && links="$links$found
"
	fi
	i=$((i + 1))
done

if [ "$platform" = unknown ] || [ "$authed" != yes ]; then
	printf '%s' "$links" | sed '/^$/d; s/^/link=/'
	echo "error: pushed only; platform=$platform cli=$cli authed=$authed, so no PR/MR was opened" >&2
	exit 3
fi

mr_ref() { printf '%s%s' "$ref" "${nums[$1]}"; }

# Stack links for entry $1, using the numbers known so far.
header() {
	local i=$1 h base_i kids="" j=0
	[ $n -gt 1 ] || return 0
	h="Part $((i + 1)) of $n."
	if base_i=$(idx_of "${bases[$i]}"); then
		h="$h Merge after $(mr_ref "$base_i") (${titles[$base_i]})."
	fi
	while [ $j -lt $n ]; do
		if [ "${bases[$j]}" = "${branches[$i]}" ] && [ -n "${nums[$j]:-}" ]; then
			kids="${kids:+$kids, }$(mr_ref "$j") (${titles[$j]})"
		fi
		j=$((j + 1))
	done
	[ -n "$kids" ] && h="$h
Next: $kids."
	printf '%s\n\n' "$h"
}

write_body() { { header "$1"; cat "${bodies[$1]}"; } >"$tmp/body-$1.md"; }

existing() {
	case "$cli" in
	gh) gh pr list --head "$1" --state open --json url --jq '.[0].url // empty' 2>/dev/null ;;
	glab) glab mr list --source-branch "$1" -F json --jq '.[0].web_url // empty' 2>/dev/null ;;
	esac
}

create() {
	local i=$1 f="$tmp/body-$1.md"
	case "$cli" in
	gh) run gh pr create --draft --base "${bases[$i]}" --head "${branches[$i]}" --title "${titles[$i]}" --body-file "$f" ;;
	glab) run glab mr create --draft --source-branch "${branches[$i]}" --target-branch "${bases[$i]}" --title "${titles[$i]}" --description-file "$f" --yes ;;
	esac
}

update() {
	local i=$1 f="$tmp/body-$1.md"
	case "$cli" in
	gh) run gh pr edit "${nums[$i]}" --body-file "$f" ;;
	glab) run glab mr update "${nums[$i]}" --description-file "$f" --yes ;;
	esac
}

opened_so_far() {
	local j=0
	while [ $j -lt $n ]; do
		[ -n "${urls[$j]:-}" ] && echo "mr=${urls[$j]}"
		j=$((j + 1))
	done
}

i=0
while [ $i -lt $n ]; do
	write_body $i
	if [ $dry = 1 ]; then
		create $i
		urls[$i]="(dry-run)" nums[$i]="<mr-$((i + 1))>"
	else
		url=$(existing "${branches[$i]}")
		if [ -n "$url" ]; then
			echo "reusing open PR/MR for ${branches[$i]}: $url" >&2
		else
			out=$(create $i 2>&1) || { printf '%s\n' "$out" >&2; opened_so_far; die "could not open PR/MR for ${branches[$i]}"; }
			url=$(printf '%s\n' "$out" | grep -Eo 'https?://[^ ]+/(pull|-/merge_requests)/[0-9]+' | tail -1)
			[ -n "$url" ] || { printf '%s\n' "$out" >&2; opened_so_far; die "no PR/MR URL in output for ${branches[$i]}"; }
		fi
		urls[$i]=$url nums[$i]=${url##*/}
	fi
	i=$((i + 1))
done

if [ $n -gt 1 ]; then
	i=0
	while [ $i -lt $n ]; do
		write_body $i
		out=$(update $i 2>&1) || { printf '%s\n' "$out" >&2; opened_so_far; die "could not add stack links to ${urls[$i]}"; }
		[ $dry = 1 ] && printf '%s\n' "$out"
		i=$((i + 1))
	done
fi

[ $dry = 1 ] && exit 0
opened_so_far
