#!/usr/bin/env bash
# Get one PR (GitHub) or MR (GitLab) ready to brief. Read-only toward the
# platform and toward the user's checkout: it reads the platform with GET
# requests (plus one read-only GraphQL query on GitHub), fetches the head into
# the clone's object store, and checks it out in the MR folder's own worktree
# with hooks off. It never touches the clone's working tree, index or branches.
#
# Usage: prepare.sh [--data DIR] [--fresh] [--area AREA] [--unlock] [<number>|<url>]
#   --data    the plugin data folder; MR folders live under
#             DIR/pr-brief/<host>/<repo>/<number>/. Required in Claude Code
#             unless CLAUDE_PLUGIN_DATA is set. Other hosts default to
#             vibestack under XDG_DATA_HOME (default ~/.local/share).
#   --fresh   run a full brief even when the head and base didn't move
#   --area    get the saved brief ready for "go deeper" on AREA
#   --unlock  take the lock from a live session; ask the user first
#   With no number or URL, it uses the PR/MR of the current branch. A number
#   means a PR/MR of the `upstream` remote when there is one, else `origin`.
#
# Run it inside a clone. Before it reads anything, it takes the MR folder's
# lock and runs the cleanup pass: an unlocked MR folder is removed when it
# was untouched for 7 days, or when it belongs to this clone's repos and its
# PR/MR is no longer open.
#
# Prints run_id= for lock.sh --run and save.sh --run, then the following
# key=value lines, also saved to <folder>/inputs/meta.env:
#   mode            full | reuse | deeper
#   folder worktree inputs stage previous
#   platform host repo number kind remote web_url title state draft
#   head_sha base_sha target_branch target_ref target_sha
#   delta_from force_push commits_since   (full runs whose head moved)
#   threads open_threads threads_truncated removed
#
# Exit codes: 0 ready, and this session holds the lock; 1 bad input or a
# failed command; 2 gh/glab missing or not logged in (prints login=...);
# 3 the PR/MR can't be resolved (no matching remote, not found, or the
# current branch has none); 4 another run holds the lock (prints owner=...
# and a hint if in this session); 5 --area can't run (no saved brief, or
# the head moved).
set -u

case "${1:-}" in
-h | --help) sed -n '2,/^set -u/p' "$0" | sed '$d; s/^# \{0,1\}//'; exit 0 ;;
esac

here=$(cd "$(dirname "$0")" && pwd)
. "$here/lib.sh"

data="" fresh=0 area="" unlock=0 target=""
while [ $# -gt 0 ]; do
	case "$1" in
	--data) [ $# -ge 2 ] || die "--data needs a folder"; data=$2; shift 2 ;;
	--fresh) fresh=1; shift ;;
	--area) area=${2:-}; [ -n "$area" ] || die "--area needs an area"; shift 2 ;;
	--unlock) unlock=1; shift ;;
	-*) die "unknown option: $1" ;;
	*) [ -z "$target" ] || die "more than one PR/MR given: $target $1"; target=$1; shift ;;
	esac
done
[ -n "$data" ] || data=${CLAUDE_PLUGIN_DATA:-}
if [ -z "$data" ]; then
	if [ "${CLAUDECODE:-}" = 1 ] || [ -n "${CLAUDE_PID:-}${CLAUDE_CODE_SESSION_ID:-}${CLAUDE_PLUGIN_ROOT:-}" ]; then
		die "in Claude Code, pass the expanded CLAUDE_PLUGIN_DATA path with --data"
	fi
	case "${XDG_DATA_HOME:-}" in
	/*) data="$XDG_DATA_HOME/vibestack" ;;
	*) data="${HOME:?missing home directory}/.local/share/vibestack" ;;
	esac
fi
mkdir -p "$data/pr-brief" || die "cannot create $data/pr-brief"
root=$(cd "$data/pr-brief" && pwd -P)

top=$(git rev-parse --show-toplevel 2>/dev/null) || die "run prepare.sh inside a clone of the repo" 3
cd "$top" || exit 1
real() { (cd "$1" 2>/dev/null && pwd -P); }
common=$(real "$(git rev-parse --path-format=absolute --git-common-dir)")

tmpd=$(mktemp -d)
folder="" locked=0 ok=0
finish() {
	local rc=$?
	if [ $ok = 0 ] && [ $locked = 1 ]; then lock_release "$folder" >/dev/null 2>&1; fi
	rm -rf "$tmpd"
	exit $rc
}
trap finish EXIT

git_ro() { git -c core.hooksPath=/dev/null "$@"; }
enc() { printf '%s' "$1" | sed 's#/#%2F#g'; }
key_of_remote() { ts remote-key "$(git config --get "remote.$1.url")"; }
# read_kv <file> <prefix>: set <prefix><key> for each key=value line
read_kv() {
	local k v
	while IFS='=' read -r k v; do
		case "$k" in '' | *[!a-z_]*) continue ;; esac
		printf -v "$2$k" '%s' "$v"
	done <"$1"
}

guess_platform() {
	case "$1" in
	github.com) echo github ;;
	gitlab.com) echo gitlab ;;
	*gitlab*) echo gitlab ;;
	*github*) echo github ;;
	*)
		if command -v glab >/dev/null 2>&1 && glab auth status --hostname "$1" >/dev/null 2>&1; then echo gitlab
		elif command -v gh >/dev/null 2>&1 && gh auth status --hostname "$1" >/dev/null 2>&1; then echo github
		fi
		;;
	esac
}

# ---------- which PR/MR ----------

host="" repo="" number="" platform=""
from_url() {
	ts url "$1" >"$tmpd/url.env" 2>"$tmpd/url.err" || die "$(cat "$tmpd/url.err")" 3
	read_kv "$tmpd/url.env" u_
	host=$u_host repo=$u_repo number=$u_number platform=$u_platform
}

case "$target" in
http://* | https://*) from_url "$target" ;;
*)
	"$here/../../big-bang-merge/scripts/detect-platform.sh" "$top" >"$tmpd/origin.env" 2>/dev/null ||
		die "this clone has no origin remote" 3
	read_kv "$tmpd/origin.env" o_
	if [ -n "$target" ]; then
		number=${target#!}
		number=${number#\#}
		case "$number" in '' | *[!0-9]*) die "not a PR/MR number or URL: $target" ;; esac
		r=origin
		git config --get remote.upstream.url >/dev/null 2>&1 && r=upstream
		key=$(key_of_remote "$r")
		[ -n "$key" ] || die "remote $r has no host/repo URL" 3
		host=${key%%/*} repo=${key#*/}
		if [ "$host" = "${o_host:-}" ] && [ "${o_platform:-unknown}" != unknown ]; then platform=$o_platform
		else platform=$(guess_platform "$host")
		fi
	else
		case "${o_platform:-unknown}" in
		github) gh pr view --json url >"$tmpd/current.json" 2>/dev/null ;;
		gitlab) glab mr view -F json >"$tmpd/current.json" 2>/dev/null ;;
		*) false ;;
		esac || die "the current branch has no open PR/MR here; pass a number or URL" 3
		url=$(ts get "$tmpd/current.json" url)
		[ -n "$url" ] || url=$(ts get "$tmpd/current.json" web_url)
		[ -n "$url" ] || die "the current branch has no open PR/MR here; pass a number or URL" 3
		from_url "$url"
	fi
	;;
esac

case "$platform" in
github) cli=gh kind=pr ;;
gitlab) cli=glab kind=mr ;;
*) die "can't tell whether $host is GitHub or GitLab" 3 ;;
esac
command -v "$cli" >/dev/null 2>&1 || { echo "login=install $cli, then run: $cli auth login --hostname $host"; die "$cli is not installed" 2; }
if ! "$cli" auth status --hostname "$host" >/dev/null 2>&1; then
	echo "login=$cli auth login --hostname $host"
	die "$cli is not logged in to $host" 2
fi

remote="" seen=""
for r in $(git remote); do
	k=$(key_of_remote "$r")
	seen="$seen $r=${k:-?}"
	if [ "$k" = "$host/$repo" ]; then remote=$r; break; fi
done
[ -n "$remote" ] || die "no remote of this clone points at $host/$repo (remotes:$seen)" 3

folder="$root/$host/$repo/$number"
mkdir -p "$folder" || die "cannot create $folder"

# ---------- lock ----------

step=brief
[ -n "$area" ] && step=deeper
new_run
lock_take "$folder" "$step" "$unlock" brief || lock_conflict "$folder" "$kind $number"
locked=1

# ---------- cleanup pass ----------

this_keys=$(for r in $(git remote); do key_of_remote "$r"; done | sort -u)
open_numbers() { # open_numbers <platform> <host> <repo>: open PR/MR numbers, or fail
	local p=$1 h=$2 r=$3 f
	f="$tmpd/open-$(printf '%s' "$p-$h-$r" | tr -c 'A-Za-z0-9.-' _)"
	[ -f "$f.fail" ] && return 1
	if [ ! -f "$f.list" ]; then
		case "$p" in
		github) gh pr list -R "$h/$r" --state open --json number --limit 1000 >"$f.json" 2>/dev/null ;;
		gitlab) glab api --hostname "$h" --method GET --paginate "projects/$(enc "$r")/merge_requests?state=opened&per_page=100&view=simple" >"$f.json" 2>/dev/null ;;
		*) false ;;
		esac && ts open-numbers "$p" "$f.json" >"$f.list" 2>/dev/null || { touch "$f.fail"; return 1; }
	fi
	cat "$f.list"
}

mr_closed() { # mr_closed <mr.env>
	local c_platform="" c_host="" c_repo="" c_number="" list
	read_kv "$1" c_ || return 1
	# A partial write must not identify this folder as some other MR.
	[ "$1" = "$root/$c_host/$c_repo/$c_number/mr.env" ] || return 1
	printf '%s\n' "$this_keys" | grep -qxF "$c_host/$c_repo" || return 1
	list=$(open_numbers "$c_platform" "$c_host" "$c_repo") || return 1
	! printf '%s\n' "$list" | grep -qxF -- "$c_number"
}

remove_mr_folder() { # remove_mr_folder <folder>
	local g=$1 wc="" d
	if [ -e "$g/worktree" ]; then
		wc=$(git -C "$g/worktree" rev-parse --path-format=absolute --git-common-dir 2>/dev/null)
		rm -rf "$g/worktree"
		[ -n "$wc" ] && git --git-dir="$wc" worktree prune 2>/dev/null
	fi
	rm -rf "$g"
	d=$(dirname "$g")
	while [ "$d" != "$root" ] && rmdir "$d" 2>/dev/null; do d=$(dirname "$d"); done
}

removed=""
while IFS= read -r envf; do
	g=$(dirname "$envf")
	[ "$g" != "$folder" ] || continue
	stamp="$g/last-used"
	[ -e "$stamp" ] || stamp=$envf
	[ -n "$(find "$stamp" -mmin "+$idle_minutes" 2>/dev/null)" ] || mr_closed "$envf" || continue
	# Cleanup lasts only as long as this script. Recover its locks if interrupted.
	PR_BRIEF_OWNER_PID=$$ lock_take "$g" cleanup 0 cleanup || continue
	remove_mr_folder "$g"
	removed="$removed ${g#"$root"/}"
done < <(find "$root" \( -name worktree -o -name runs -o -name 'stage-*' -o -name inputs \) -prune -o -type f -name mr.env -print 2>/dev/null)

# ---------- read the PR/MR ----------

in="$folder/inputs"
rm -rf "$in" "$folder"/stage-*
mkdir -p "$in/lanes" || die "cannot create $in/lanes"
printf 'platform=%s\nhost=%s\nrepo=%s\nnumber=%s\nkind=%s\nclone=%s\n' \
	"$platform" "$host" "$repo" "$number" "$kind" "$common" >"$folder/mr.env"
touch "$folder/last-used"

fetch_mr_json() {
	case "$platform" in
	github)
		gh pr view "$number" -R "$host/$repo" \
			--json number,state,isDraft,headRefOid,baseRefOid,baseRefName,headRefName,url,title,body,author,isCrossRepository,closingIssuesReferences,labels,commits \
			>"$in/mr.json" 2>"$tmpd/mr.err"
		;;
	gitlab)
		glab api --hostname "$host" --method GET "projects/$(enc "$repo")/merge_requests/$number" >"$in/mr.json" 2>"$tmpd/mr.err"
		;;
	esac || die "can't read $kind $number of $host/$repo: $(head -c 300 "$tmpd/mr.err")" 3
	ts fields "$platform" "$in/mr.json" >"$tmpd/fields.env" || die "unexpected $kind JSON from $cli"
	read_kv "$tmpd/fields.env" m_
}
fetch_mr_json

case "$platform" in
github) ref="refs/pull/$number/head" ;;
gitlab) ref="refs/merge-requests/$number/head" ;;
esac
# A private ref, not FETCH_HEAD, which any other fetch in this clone rewrites.
tmpref="refs/pr-brief/fetch-$$"
git_ro fetch --no-tags --quiet "$remote" "+$ref:$tmpref" 2>"$tmpd/fetch.err" ||
	die "can't fetch $ref from $remote: $(head -c 300 "$tmpd/fetch.err")"
head_sha=$(git rev-parse --verify --quiet "$tmpref^{commit}")
git update-ref -d "$tmpref" 2>/dev/null
[ -n "$head_sha" ] || die "the fetch returned no commit"
if [ "$head_sha" != "${m_head_sha:-}" ]; then
	# The author pushed between the two reads. Read again, then trust the fetch.
	fetch_mr_json
fi
target_branch=${m_target_branch:-}
[ -n "$target_branch" ] || die "the $kind has no target branch"
git_ro fetch --no-tags --quiet "$remote" "+refs/heads/$target_branch:refs/remotes/$remote/$target_branch" 2>"$tmpd/fetch.err" ||
	die "can't fetch $target_branch from $remote: $(head -c 300 "$tmpd/fetch.err")"
target_ref="$remote/$target_branch"
target_sha=$(git rev-parse "refs/remotes/$target_ref")

base_sha=${m_base_sha:-}
if [ -z "$base_sha" ] || ! git cat-file -e "$base_sha^{commit}" 2>/dev/null; then
	# GitHub diffs against the merge base with its baseRefOid, which stays at
	# the pre-merge tip once a PR is merged. GitLab's base can predate a fetch.
	from="refs/remotes/$target_ref"
	if [ -n "${m_base_ref_sha:-}" ] && git cat-file -e "$m_base_ref_sha^{commit}" 2>/dev/null; then
		from=$m_base_ref_sha
	fi
	base_sha=$(git merge-base "$from" "$head_sha") || die "no merge base between $target_ref and the head"
fi

# ---------- which run ----------

previous=""
saved_head="" saved_base=""
if [ -f "$folder/current/state.json" ]; then
	previous="$folder/current"
	saved_head=$(ts get "$previous/state.json" head_sha)
	saved_base=$(ts get "$previous/state.json" base_sha)
fi

mode=full delta_from="" force_push="" commits_since=""
if [ -n "$area" ]; then
	[ -n "$previous" ] || die "there is no saved brief of $kind $number to go deeper on; run a brief first" 5
	[ "$saved_head" = "$head_sha" ] ||
		die "the head moved since the saved brief (${saved_head:0:8} -> ${head_sha:0:8}); run a brief first" 5
	mode=deeper
elif [ -n "$previous" ] && [ $fresh = 0 ] && [ "$saved_head" = "$head_sha" ] && [ "$saved_base" = "$base_sha" ]; then
	mode=reuse
elif [ -n "$previous" ] && [ -n "$saved_head" ] && [ "$saved_head" != "$head_sha" ]; then
	delta_from=$saved_head
	if git merge-base --is-ancestor "$saved_head" "$head_sha" 2>/dev/null; then
		force_push=no
		commits_since=$(git rev-list --count "$saved_head..$head_sha")
	elif git cat-file -e "$saved_head^{commit}" 2>/dev/null; then
		force_push=yes
		git range-diff --no-color "$saved_base..$saved_head" "$base_sha..$head_sha" >"$in/range-diff.txt" 2>/dev/null ||
			rm -f "$in/range-diff.txt"
	else
		force_push=yes
	fi
fi

# ---------- worktree ----------

wt="$folder/worktree"
wt_ok=0
if [ -e "$wt/.git" ]; then
	wc=$(git -C "$wt" rev-parse --path-format=absolute --git-common-dir 2>/dev/null) &&
		[ "$(real "$wc")" = "$common" ] &&
		git_ro -C "$wt" checkout --quiet --detach --force "$head_sha" 2>/dev/null &&
		git -C "$wt" clean -fdq 2>/dev/null &&
		wt_ok=1
fi
if [ $wt_ok = 0 ]; then
	if [ -e "$wt" ]; then
		wc=$(git -C "$wt" rev-parse --path-format=absolute --git-common-dir 2>/dev/null)
		rm -rf "$wt"
		[ -n "$wc" ] && git --git-dir="$wc" worktree prune 2>/dev/null
	fi
	git worktree prune 2>/dev/null
	git_ro worktree add --quiet --detach "$wt" "$head_sha" 2>"$tmpd/wt.err" ||
		die "can't create the worktree: $(head -c 300 "$tmpd/wt.err")"
fi

# ---------- inputs ----------

git diff --no-ext-diff --no-textconv -M "$base_sha" "$head_sha" >"$in/diff.patch" || die "git diff failed"
git diff --no-ext-diff --numstat -z -M "$base_sha" "$head_sha" >"$in/numstat.z" || die "git diff --numstat failed"
git log --no-color --format='%H%x09%an%x09%s' "$base_sha..$head_sha" >"$in/commits.tsv" || die "git log failed"

threads="" open_threads="" threads_truncated=""
case "$platform" in
github)
	# GraphQL needs POST, but this is a query: it reads and changes nothing.
	q='query($owner: String!, $name: String!, $number: Int!) { repository(owner: $owner, name: $name) { pullRequest(number: $number) { reviewThreads(first: 100) { pageInfo { hasNextPage } nodes { id isResolved path line comments(first: 30) { pageInfo { hasNextPage } nodes { author { login } body url } } } } comments(first: 100) { pageInfo { hasNextPage } nodes { id author { login } body url } } reviews(first: 50) { pageInfo { hasNextPage } nodes { id author { login } body url } } } } }'
	gh api graphql --hostname "$host" -f query="$q" -f owner="${repo%%/*}" -f name="${repo#*/}" -F number="$number" \
		>"$in/discussions.raw.json" 2>/dev/null
	;;
gitlab)
	glab api --hostname "$host" --method GET --paginate "projects/$(enc "$repo")/merge_requests/$number/discussions?per_page=100" \
		>"$in/discussions.raw.json" 2>/dev/null &&
		{ glab api --hostname "$host" --method GET "projects/$(enc "$repo")/merge_requests/$number/closes_issues" \
			>"$in/issues.json" 2>/dev/null || rm -f "$in/issues.json"; }
	;;
esac
fetched_ok=$?
if [ $fetched_ok = 0 ] &&
	ts threads "$platform" "$in/discussions.raw.json" "${m_web_url:-}" "$in/threads.json" >"$tmpd/threads.env" 2>/dev/null; then
	read_kv "$tmpd/threads.env" t_
	threads=${t_threads:-0} open_threads=${t_open_threads:-0} threads_truncated=${t_threads_truncated:-no}
else
	echo '[]' >"$in/threads.json"
	threads=unavailable open_threads=unavailable threads_truncated=no
fi

stage="$folder/stage-$$-$(date +%s)"
mkdir -p "$stage" || die "cannot create $stage"

{
	printf 'mode=%s\nfolder=%s\nworktree=%s\ninputs=%s\nstage=%s\nprevious=%s\n' \
		"$mode" "$folder" "$wt" "$in" "$stage" "$previous"
	printf 'platform=%s\nhost=%s\nrepo=%s\nnumber=%s\nkind=%s\nremote=%s\n' \
		"$platform" "$host" "$repo" "$number" "$kind" "$remote"
	printf 'web_url=%s\ntitle=%s\nstate=%s\ndraft=%s\n' \
		"${m_web_url:-}" "${m_title:-}" "${m_state:-}" "${m_draft:-}"
	printf 'head_sha=%s\nbase_sha=%s\ntarget_branch=%s\ntarget_ref=%s\ntarget_sha=%s\n' \
		"$head_sha" "$base_sha" "$target_branch" "$target_ref" "$target_sha"
	printf 'delta_from=%s\nforce_push=%s\ncommits_since=%s\n' "$delta_from" "$force_push" "$commits_since"
	printf 'threads=%s\nopen_threads=%s\nthreads_truncated=%s\nremoved=%s\n' \
		"$threads" "$open_threads" "$threads_truncated" "${removed# }"
	[ -n "$area" ] && printf 'area=%s\n' "$area"
} >"$in/meta.env"
printf 'run_id=%s\n' "$run_id"
cat "$in/meta.env"
ok=1
