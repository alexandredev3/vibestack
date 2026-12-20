#!/usr/bin/env bash
# Fixture tests for prepare.sh, lock.sh and save.sh, plus one end-to-end run
# through render.ts. Builds throwaway repos, local bare remotes reached through
# a fake ssh, and fake gh/glab CLIs under a temp dir. Touches no network, no
# real remote, and no global git config.
#
# Covers the edge cases agreed for pr-brief (wrong repo, not logged in,
# merged, draft, fork, the platform's base, no PR/MR for the branch) and the
# statechart bug paths: A cleanup under a running brief, B an interrupted
# save, C a state.json without its report, D going deeper during another
# run, E two full runs at once.
#
# Usage: test.sh   (the TypeScript tests run with `npm test` in this folder)
set -u

case "${1:-}" in
-h | --help) sed -n '2,/^set -u/p' "$0" | sed '$d; s/^# \{0,1\}//'; exit 0 ;;
esac

here=$(cd "$(dirname "$0")" && pwd)
tmp=$(mktemp -d)
tmp=$(cd "$tmp" && pwd -P)
other_pids=""
cleanup() {
	for p in $other_pids; do kill "$p" 2>/dev/null; done
	rm -rf "$tmp"
}
trap cleanup EXIT

export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
export PATH="$tmp/bin:$PATH"
export GIT_SSH_COMMAND="$tmp/bin/fake-ssh"
export FAKE_REMOTES="$tmp/remotes"
export FAKE_AUTH=yes
export PR_BRIEF_OWNER_PID=$$
unset CLAUDECODE CLAUDE_PID CLAUDE_CODE_SESSION_ID CLAUDE_PLUGIN_ROOT
data="$tmp/data"

pass=0 fail=0
ok() { pass=$((pass + 1)); }
bad() { fail=$((fail + 1)); echo "FAIL: $*"; }
has_line() { printf '%s\n' "$1" | grep -qxF -- "$2"; }
expect_line() { if has_line "$2" "$3"; then ok; else bad "$1: missing line '$3'"; printf '%s\n' "$2" | sed 's/^/    | /'; fi; }
expect_in() { if printf '%s' "$2" | grep -qF -- "$3"; then ok; else bad "$1: missing '$3'"; printf '%s\n' "$2" | sed 's/^/    | /' | head -20; fi; }
expect_eq() { if [ "$2" = "$3" ]; then ok; else bad "$1: got '$2', want '$3'"; fi; }
expect_rc() { if [ "$2" = "$3" ]; then ok; else bad "$1: exit $2, want $3"; printf '%s\n' "$4" | sed 's/^/    | /' | head -20; fi; }
expect_file() { if [ -e "$2" ]; then ok; else bad "$1: missing $2"; fi; }
expect_no_file() { if [ -e "$2" ]; then bad "$1: $2 should not exist"; else ok; fi; }
val() { printf '%s\n' "$1" | sed -n "s/^$2=//p" | head -1; }

mkdir -p "$tmp/bin" "$FAKE_REMOTES"

cat >"$tmp/bin/fake-ssh" <<'EOF'
#!/usr/bin/env bash
# git runs: fake-ssh [options] git@host "git-upload-pack 'path.git'"
cmd=${!#}
path=$(printf '%s' "$cmd" | sed -E "s/^git-upload-pack '\/?(.*)'$/\1/")
exec git upload-pack "$FAKE_REMOTES/$path"
EOF

cat >"$tmp/bin/fake-common" <<'EOF'
dir=${FAKE_DIR:?}
{ printf '%s' "$tool"; printf ' %s' "$@"; printf '\n'; } >>"$dir/calls.log"
EOF

cat >"$tmp/bin/glab" <<'EOF'
#!/usr/bin/env bash
tool=glab
. "$(dirname "$0")/fake-common"
case "$1" in
auth) [ "$FAKE_AUTH" = yes ] ;;
api)
	shift
	method="" path="" fields=0
	while [ $# -gt 0 ]; do
		case "$1" in
		--hostname) shift 2 ;;
		--method | -X) method=$2; shift 2 ;;
		--paginate) shift ;;
		-f | -F | --field | --raw-field | --input) fields=1; shift 2 ;;
		*) path=$1; shift ;;
		esac
	done
	if [ -z "$method" ]; then [ $fields = 1 ] && method=POST || method=GET; fi
	[ "$method" = GET ] || { echo "fake glab: write call $method $path" >&2; exit 9; }
	case "$path" in
	user) echo '{"username":"ana"}' ;;
	*"/merge_requests?"*) cat "$dir/open-mrs.json" 2>/dev/null || echo '[]' ;;
	*/discussions*)
		[ "${FAKE_THREADS_FAIL:-no}" = yes ] && { echo '{"message":"401 Unauthorized"}'; exit 0; }
		# A --paginate run that dies after a valid first page.
		[ "${FAKE_THREADS_FAIL:-no}" = partial ] && { echo '[]'; exit 1; }
		n=$(printf '%s' "$path" | sed -E 's#.*/merge_requests/([0-9]+)/.*#\1#')
		cat "$dir/discussions-$n.json" 2>/dev/null || echo '[]'
		;;
	*/closes_issues) echo '[]' ;;
	*/merge_requests/*)
		cat "$dir/mr-${path##*/}.json" 2>/dev/null || { echo '{"message":"404 Not found"}' >&2; exit 1; }
		;;
	*) echo "fake glab: unhandled api $path" >&2; exit 9 ;;
	esac
	;;
mr) [ "$2" = view ] && { cat "$dir/current-mr.json" 2>/dev/null || exit 1; } ;;
*) echo "fake glab: unhandled $*" >&2; exit 9 ;;
esac
EOF

cat >"$tmp/bin/gh" <<'EOF'
#!/usr/bin/env bash
tool=gh
. "$(dirname "$0")/fake-common"
case "$1 ${2:-}" in
"auth status") [ "$FAKE_AUTH" = yes ] ;;
"api user") [ "$FAKE_AUTH" = yes ] && echo ana ;;
"api graphql")
	n="" q=""
	while [ $# -gt 0 ]; do
		case "$1" in
		-F) case "$2" in number=*) n=${2#number=} ;; esac; shift 2 ;;
		-f) case "$2" in query=*) q=${2#query=} ;; esac; shift 2 ;;
		*) shift ;;
		esac
	done
	case "$q" in *mutation*) echo "fake gh: mutation" >&2; exit 9 ;; esac
	if [ "${FAKE_THREADS_FAIL:-no}" = yes ]; then
		echo '{"data":{"repository":null},"errors":[{"message":"rate limited"}]}'
		exit 1
	fi
	cat "$dir/threads-$n.json" 2>/dev/null ||
		echo '{"data":{"repository":{"pullRequest":{"reviewThreads":{"nodes":[]},"comments":{"nodes":[]},"reviews":{"nodes":[]}}}}}'
	;;
"pr view")
	case "${3:-}" in
	"" | -*) cat "$dir/current-pr.json" 2>/dev/null || exit 1 ;;
	*) cat "$dir/pr-$3.json" 2>/dev/null || { echo "no pull requests found" >&2; exit 1; } ;;
	esac
	;;
"pr list") cat "$dir/open-prs.json" 2>/dev/null || echo '[]' ;;
*) echo "fake gh: unhandled $*" >&2; exit 9 ;;
esac
EOF
chmod +x "$tmp/bin/"*

fresh_fake() { export FAKE_DIR="$tmp/fake-$1"; mkdir -p "$FAKE_DIR"; : >"$FAKE_DIR/calls.log"; }

# make_remote <path>: bare repo $FAKE_REMOTES/<path>.git with main, and a work
# clone at $tmp/work/<path> to build commits in.
make_remote() {
	local bare="$FAKE_REMOTES/$1.git" work="$tmp/work/$1"
	git init -q --bare -b main "$bare"
	git init -q -b main "$work"
	git -C "$work" config user.email ana@acme.io
	git -C "$work" config user.name Ana
	mkdir -p "$work/src/webhooks" "$work/src/billing" "$work/src/shipping"
	printf 'export const verify = () => true\n' >"$work/src/webhooks/verify.ts"
	printf 'export const charge = () => 1\n' >"$work/src/billing/charge.ts"
	printf 'export const label = () => 2\n' >"$work/src/shipping/label.ts"
	git -C "$work" add -A
	git -C "$work" commit -q -m initial
	git -C "$work" push -q "$bare" main
}

# make_change <path> <ref> <file> <text>: commit on top of main and push it to
# <ref> in the bare remote. Prints the new head sha.
make_change() {
	local work="$tmp/work/$1"
	git -C "$work" switch -q --detach main
	printf '%s\n' "$4" >>"$work/$3"
	git -C "$work" add -A
	git -C "$work" commit -q -m "change $3"
	git -C "$work" push -q -f "$FAKE_REMOTES/$1.git" "HEAD:$2"
	git -C "$work" rev-parse HEAD
}

# add_commit <path> <ref> <text>: one more commit on top of <ref>.
add_commit() {
	local work="$tmp/work/$1"
	git -C "$work" fetch -q "$FAKE_REMOTES/$1.git" "$2"
	git -C "$work" switch -q --detach FETCH_HEAD
	printf '%s\n' "$3" >>"$work/src/webhooks/verify.ts"
	git -C "$work" commit -q -am "more"
	git -C "$work" push -q -f "$FAKE_REMOTES/$1.git" "HEAD:$2"
	git -C "$work" rev-parse HEAD
}

# make_clone <dir> <ssh-url> [remote-name]: a user's clone with a dirty file.
make_clone() {
	local name=${3:-origin}
	git init -q -b main "$1"
	git -C "$1" config user.email ana@acme.io
	git -C "$1" config user.name Ana
	git -C "$1" remote add "$name" "$2"
	git -C "$1" fetch -q "$name"
	git -C "$1" switch -q -c main --track "$name/main" 2>/dev/null || git -C "$1" reset -q --hard "$name/main"
	git -C "$1" switch -q -c my-work
	printf 'wip\n' >>"$1/src/billing/charge.ts"
	printf 'untracked\n' >"$1/notes.txt"
	mkdir -p "$1/.git/hooks"
	printf '#!/bin/sh\ntouch "%s/hook-ran"\n' "$tmp" >"$1/.git/hooks/post-checkout"
	chmod +x "$1/.git/hooks/post-checkout"
}

# gitlab_mr <iid> <head> <base> [state] [draft]
gitlab_mr() {
	cat >"$FAKE_DIR/mr-$1.json" <<JSON
{"iid": $1, "state": "${4:-opened}", "draft": ${5:-false}, "sha": "$2",
 "diff_refs": {"base_sha": "$3", "head_sha": "$2", "start_sha": "$3"},
 "target_branch": "main", "source_branch": "feat-$1",
 "web_url": "https://gitlab.com/team/app/-/merge_requests/$1",
 "title": "Add retries to webhooks", "description": "Fixes #482",
 "source_project_id": 1, "target_project_id": 1}
JSON
}

run_prepare() { (cd "$1" && shift && "$here/prepare.sh" --data "$data" "$@" 2>&1); }

# ---------------------------------------------------------------- GitLab

fresh_fake gitlab
make_remote team/app
base=$(git -C "$tmp/work/team/app" rev-parse main)
head7=$(make_change team/app refs/merge-requests/7/head src/webhooks/verify.ts 'export const retry = 1')
gitlab_mr 7 "$head7" "$base"
cat >"$FAKE_DIR/discussions-7.json" <<'JSON'
[{"id":"d1","notes":[{"id":11,"system":false,"resolvable":true,"resolved":false,"author":{"username":"review-bot"},"body":"Missing index","position":{"new_path":"src/webhooks/verify.ts","new_line":2}}]},
 {"id":"d2","notes":[{"id":12,"system":true,"body":"added 1 commit"}]},
 {"id":"d3","notes":[{"id":13,"resolvable":true,"resolved":true,"author":{"username":"ana"},"body":"ok"}]}]
JSON
echo '[{"iid": 7}]' >"$FAKE_DIR/open-mrs.json"
clone="$tmp/clone-gl"
make_clone "$clone" git@gitlab.com:team/app.git
before_status=$(git -C "$clone" status --porcelain)
before_head=$(git -C "$clone" rev-parse HEAD)

out=$(run_prepare "$clone" 7)
rc=$?
expect_rc "gitlab first run" "$rc" 0 "$out"
expect_line "gitlab first run" "$out" "mode=full"
expect_line "gitlab first run" "$out" "kind=mr"
expect_line "gitlab first run" "$out" "remote=origin"
expect_line "gitlab first run" "$out" "head_sha=$head7"
expect_line "gitlab first run" "$out" "base_sha=$base"
expect_line "gitlab first run" "$out" "threads=2"
expect_line "gitlab first run" "$out" "open_threads=1"
folder=$(val "$out" folder)
expect_eq "gitlab folder layout" "$folder" "$(cd "$data" && pwd -P)/pr-brief/gitlab.com/team/app/7"
expect_eq "worktree at the head" "$(git -C "$folder/worktree" rev-parse HEAD)" "$head7"
for f in diff.patch numstat.z commits.tsv threads.json meta.env mr.json; do expect_file "inputs" "$folder/inputs/$f"; done
expect_in "lock held after prepare" "$("$here/lock.sh" status "$folder")" "lock=mine"
expect_eq "checkout untouched: status" "$(git -C "$clone" status --porcelain)" "$before_status"
expect_eq "checkout untouched: head" "$(git -C "$clone" rev-parse HEAD)" "$before_head"
expect_eq "checkout untouched: branch" "$(git -C "$clone" branch --show-current)" "my-work"
expect_no_file "hooks stay off" "$tmp/hook-ran"

# A second session can't start while this one holds the lock (bug paths D, E).
sleep 600 &
other=$!
disown "$other"
other_pids="$other_pids $other"
out=$(PR_BRIEF_OWNER_PID=$other run_prepare "$clone" 7)
expect_rc "second session, same MR" $? 4 "$out"
expect_in "second session, same MR" "$out" "owner=pid $$"
out=$(PR_BRIEF_OWNER_PID=$other run_prepare "$clone" 7 --area webhooks)
expect_rc "go deeper from another session" $? 4 "$out"

# End to end: render the fixture lanes and save them.
stage=$(val "$(cat "$folder/inputs/meta.env")" stage)
out=$("$here/node-ts" "$here/render.ts" report --inputs "$folder/inputs" --lanes "$here/test/fixtures/lanes" \
	--stage "$stage" --folder "$folder" 2>&1)
expect_rc "render" $? 0 "$out"
for f in report.md chat.md report.html state.json intent.json impact.json parent.json threads.json meta.env; do
	expect_file "render output" "$stage/$f"
done
expect_in "report lists the open thread" "$(cat "$stage/report.md")" "review-bot: Missing index"

# Bug path C: a stage without its report is refused and changes nothing.
mkdir -p "$folder/stage-broken"
cp "$stage/state.json" "$folder/stage-broken/"
out=$("$here/save.sh" "$folder" "$folder/stage-broken" 2>&1)
expect_rc "save refuses a stage without report.md" $? 1 "$out"
expect_no_file "nothing saved" "$folder/current"

out=$("$here/save.sh" "$folder" "$stage" 2>&1)
expect_rc "save" $? 0 "$out"
expect_file "current report" "$folder/current/report.html"
expect_eq "save releases the lock" "$("$here/lock.sh" status "$folder" | head -1)" "lock=free"
expect_no_file "leftover stages removed" "$folder/stage-broken"
first_run=$(readlink "$folder/current")

# A host with no identifiable long-lived process starts a new shell for
# every call. Keep HOME and XDG_DATA_HOME inside the fixture.
mkdir -p "$tmp/portable-bin" "$tmp/home"
# Resolve version-manager shims before switching HOME.
if node_path=$(node -p 'process.execPath' 2>/dev/null); then ln -s "$node_path" "$tmp/portable-bin/node"; fi
if bun_path=$(bun -e 'console.log(process.execPath)' 2>/dev/null); then ln -s "$bun_path" "$tmp/portable-bin/bun"; fi
if deno_path=$(deno eval 'console.log(Deno.execPath())' 2>/dev/null); then ln -s "$deno_path" "$tmp/portable-bin/deno"; fi
printf '#!/bin/sh\nexit 1\n' >"$tmp/portable-bin/ps"
chmod +x "$tmp/portable-bin/ps"
portable() {
	(cd "$clone" && unset PR_BRIEF_OWNER_PID CLAUDE_PLUGIN_DATA XDG_DATA_HOME &&
		export PATH="$tmp/portable-bin:$PATH" HOME="$tmp/home" &&
		bash -c '"$@"; exit $?' sh "$@" 2>&1)
}
out=$(portable "$here/prepare.sh" 7)
expect_rc "portable first run" $? 0 "$out"
pf=$(val "$out" folder)
prun=$(val "$out" run_id)
pstage=$(val "$out" stage)
expect_eq "portable default folder" "$pf" "$tmp/home/.local/share/vibestack/pr-brief/gitlab.com/team/app/7"
expect_file "portable lane output folder" "$pf/inputs/lanes"
[ -n "$prun" ] && ok || bad "missing portable run ID"
out=$(portable "$here/lock.sh" --run "$prun" step "$pf" lanes)
expect_rc "step in a different shell" $? 0 "$out"
# Simulate a long run that has just reported progress.
renewed=$(readlink "$pf/lock" | sed 's/since=[^;]*/since=2020-01-01T00:00:00Z/')
rm "$pf/lock"
ln -s "$renewed" "$pf/lock"
out=$(portable "$here/prepare.sh" 7)
expect_rc "a recent step protects a long-running portable brief" $? 4 "$out"
expect_in "step keeps the original start time" "$out" "since 2020-01-01T00:00:00Z"
expect_in "portable lock description" "$out" "last step: lanes"
case "$out" in *"$prun"*) bad "contender received the run ID" ;; *) ok ;; esac
out=$(portable "$here/lock.sh" release "$pf")
expect_rc "portable release without run ID" $? 4 "$out"
out=$(portable "$here/lock.sh" --run other step "$pf" saving)
expect_rc "portable step by another run" $? 4 "$out"
out=$(portable "$here/lock.sh" step "$pf" saving --run "$prun")
expect_rc "step rejects trailing --run" $? 1 "$out"
expect_in "step explains where --run belongs" "$out" "--run ID first"
out=$(portable "$here/lock.sh" status "$pf" --run "$prun")
expect_rc "status rejects trailing --run" $? 1 "$out"
out=$(portable "$here/lock.sh" release "$pf" --run "$prun")
expect_rc "release rejects trailing --run" $? 1 "$out"
expect_file "portable stage" "$pstage"
if [ -d "$pstage" ]; then
	out=$(portable "$here/node-ts" "$here/render.ts" report --inputs "$pf/inputs" --lanes "$here/test/fixtures/lanes" \
		--stage "$pstage" --folder "$pf")
	expect_rc "portable render" $? 0 "$out"
	out=$(portable "$here/save.sh" --run other "$pf" "$pstage")
	expect_rc "portable save by another run" $? 4 "$out"
	out=$(portable "$here/save.sh" "$pf" "$pstage" --keep-lock --run "$prun")
	expect_rc "save rejects trailing --run" $? 1 "$out"
	out=$(portable "$here/save.sh" --run "$prun" "$pf" "$pstage")
	expect_rc "portable save across shells" $? 0 "$out"
	expect_file "portable report" "$pf/current/report.html"
	expect_eq "portable save releases lock" "$(portable "$here/lock.sh" status "$pf")" "lock=free"
fi
out=$(portable "$here/lock.sh" take "$pf" --step teach)
followup=$(val "$out" run_id)
out=$(portable "$here/prepare.sh" 7 --area shipping)
expect_rc "follow-up blocks go deeper" $? 4 "$out"
out=$(portable "$here/prepare.sh" 7 --unlock)
expect_rc "portable takeover" $? 0 "$out"
expect_line "reuses saved portable report" "$out" "mode=reuse"
replacement=$(val "$out" run_id)
out=$(portable "$here/lock.sh" --run "$followup" release "$pf")
expect_rc "superseded run cannot release new lock" $? 4 "$out"
out=$(portable "$here/lock.sh" --run "$replacement" release "$pf")
expect_rc "takeover owner releases across shells" $? 0 "$out"
out=$(portable "$here/prepare.sh" 7 --area shipping)
expect_rc "portable go deeper" $? 0 "$out"
expect_line "portable go deeper" "$out" "mode=deeper"
out=$(portable "$here/lock.sh" --run "$(val "$out" run_id)" release "$pf")
expect_rc "go deeper releases its lock" $? 0 "$out"
out=$(portable env XDG_DATA_HOME="$tmp/xdg" "$here/prepare.sh" --data "" 7 --area shipping)
expect_rc "portable no saved brief" $? 5 "$out"
xdg_folder="$tmp/xdg/vibestack/pr-brief/gitlab.com/team/app/7"
expect_file "portable XDG folder" "$xdg_folder"
expect_eq "portable failed prepare releases lock" "$(portable "$here/lock.sh" status "$xdg_folder")" "lock=free"
out=$(portable env CLAUDECODE=1 XDG_DATA_HOME="$tmp/no-fallback" "$here/prepare.sh" 7)
expect_rc "Claude needs its plugin data folder" $? 1 "$out"
expect_in "Claude missing data explains the fix" "$out" "--data"
expect_no_file "Claude never creates a second store" "$tmp/no-fallback"
out=$(portable env CLAUDE_PID="$$" CLAUDE_PLUGIN_DATA="$tmp/claude" XDG_DATA_HOME="$tmp/xdg" "$here/prepare.sh" 7 --area shipping)
expect_rc "Claude no saved brief" $? 5 "$out"
expect_file "Claude data takes precedence" "$tmp/claude/pr-brief/gitlab.com/team/app/7"

# Nothing moved: reuse.
ln -s "pid=$$;start=local;since=2020-01-01T00:00:00Z;step=brief;session=" "$folder/lock"
out=$(run_prepare "$clone" 7)
expect_rc "a legacy lock still protects its worktree" $? 4 "$out"
expect_in "prepare identifies a legacy lock in this session" "$out" "this session"
expect_in "prepare explains how to release a stopped run" "$out" "lock.sh release"
"$here/lock.sh" release "$folder" >/dev/null
out=$(run_prepare "$clone" 7)
expect_rc "reuse" $? 0 "$out"
expect_line "reuse" "$out" "mode=reuse"
expect_line "reuse" "$out" "previous=$folder/current"

# Bug path B: a save whose swap never happened leaves current/ on the old run.
mkdir -p "$folder/runs/interrupted"
expect_eq "interrupted save leaves current" "$(readlink "$folder/current")" "$first_run"
"$here/lock.sh" release "$folder" >/dev/null

# A save without the lock changes nothing (someone took it with --unlock).
cp -R "$folder/current/" "$folder/stage-nolock"
out=$("$here/save.sh" "$folder" "$folder/stage-nolock" 2>&1)
expect_rc "save without the lock" $? 4 "$out"
expect_eq "current unchanged" "$(readlink "$folder/current")" "$first_run"
rm -rf "$folder/stage-nolock"

out=$(run_prepare "$clone" 7 --fresh)
expect_line "--fresh" "$out" "mode=full"
expect_line "--fresh" "$out" "delta_from="
interrupted=$(val "$out" run_id)

out=$(run_prepare "$clone" 7 --area shipping)
expect_rc "go deeper" $? 0 "$out"
outdated=$("$here/lock.sh" --run "$interrupted" release "$folder")
expect_rc "interrupted brief cannot release its replacement" $? 4 "$outdated"
expect_line "go deeper" "$out" "mode=deeper"
expect_line "go deeper" "$out" "area=shipping"
"$here/node-ts" "$here/render.ts" merge-area --impact "$folder/current/impact.json" \
	--area "$here/test/fixtures/lanes/area.json" --out "$tmp/merged.json"
expect_in "merge-area" "$(cat "$tmp/merged.json")" '"id": "shipping:retry-cap"'
"$here/lock.sh" release "$folder" >/dev/null

# The author pushes: a full run with a delta.
head7b=$(add_commit team/app refs/merge-requests/7/head 'export const more = 2')
gitlab_mr 7 "$head7b" "$base"
out=$(run_prepare "$clone" 7 --area shipping)
expect_rc "go deeper after a push" $? 5 "$out"
out=$(run_prepare "$clone" 7)
expect_line "head moved" "$out" "mode=full"
expect_line "head moved" "$out" "delta_from=$head7"
expect_line "head moved" "$out" "force_push=no"
expect_line "head moved" "$out" "commits_since=1"
expect_eq "worktree moved" "$(git -C "$folder/worktree" rev-parse HEAD)" "$head7b"
"$here/lock.sh" release "$folder" >/dev/null

# Force-push.
head7c=$(make_change team/app refs/merge-requests/7/head src/billing/charge.ts 'rewritten')
gitlab_mr 7 "$head7c" "$base"
out=$(run_prepare "$clone" 7)
expect_line "force-push" "$out" "force_push=yes"
expect_line "force-push" "$out" "delta_from=$head7"

# --unlock takes the lock from a live session.
"$here/lock.sh" release "$folder" >/dev/null
PR_BRIEF_OWNER_PID=$other "$here/lock.sh" take "$folder" --step lanes >/dev/null
out=$(run_prepare "$clone" 7)
expect_rc "locked" $? 4 "$out"
expect_in "locked message" "$out" "last step: lanes"
out=$(run_prepare "$clone" 7 --unlock)
expect_rc "--unlock" $? 0 "$out"
"$here/lock.sh" release "$folder" >/dev/null

# A lock whose process ended counts as free.
sh -c 'exit 0' &
dead=$!
wait $dead
PR_BRIEF_OWNER_PID=$dead "$here/lock.sh" take "$folder" >/dev/null
if deno --version 2>/dev/null | grep -Eq '^deno ([2-9]|[1-9][0-9]+)\.'; then
	# Exercise the Deno launcher even if Node or Bun is installed.
	mkdir "$tmp/deno-only"
	for runtime in node bun; do
		printf '#!/bin/sh\nexit 1\n' >"$tmp/deno-only/$runtime"
		chmod +x "$tmp/deno-only/$runtime"
	done
	out=$(PATH="$tmp/deno-only:$PATH" "$here/lock.sh" status "$folder")
	expect_eq "Deno recognizes a dead owner" "$out" "lock=free"
fi
out=$(run_prepare "$clone" 7)
expect_rc "dead owner" $? 0 "$out"
"$here/lock.sh" release "$folder" >/dev/null

# The platform's base wins over the merge base.
old_base=$(git -C "$tmp/work/team/app" rev-parse main)
git -C "$tmp/work/team/app" switch -q main
printf 'x\n' >>"$tmp/work/team/app/src/shipping/label.ts"
git -C "$tmp/work/team/app" commit -q -am "main moves"
git -C "$tmp/work/team/app" push -q "$FAKE_REMOTES/team/app.git" main
head8=$(make_change team/app refs/merge-requests/8/head src/shipping/label.ts 'y')
gitlab_mr 8 "$head8" "$old_base"
echo '[{"iid": 7}, {"iid": 8}]' >"$FAKE_DIR/open-mrs.json"
out=$(run_prepare "$clone" 8)
expect_line "platform base" "$out" "base_sha=$old_base"
folder8=$(val "$out" folder)
"$here/lock.sh" release "$folder8" >/dev/null

# Merged MRs still run, with state=merged, and their own run keeps the saved
# brief, so reuse and "go deeper" still work on them.
gitlab_mr 8 "$head8" "$old_base" merged
echo '[{"iid": 7}]' >"$FAKE_DIR/open-mrs.json"
out=$(run_prepare "$clone" 8)
expect_rc "merged MR" $? 0 "$out"
expect_line "merged MR" "$out" "state=merged"
stage8=$(val "$out" stage)
"$here/node-ts" "$here/render.ts" report --inputs "$folder8/inputs" --lanes "$here/test/fixtures/lanes" \
	--stage "$stage8" --folder "$folder8" >/dev/null
"$here/save.sh" "$folder8" "$stage8" >/dev/null
out=$(run_prepare "$clone" 8)
expect_line "merged MR keeps its brief" "$out" "mode=reuse"
"$here/lock.sh" release "$folder8" >/dev/null
out=$(run_prepare "$clone" 8 --area shipping)
expect_line "go deeper on a merged MR" "$out" "mode=deeper"
"$here/lock.sh" release "$folder8" >/dev/null

# A threads read that fails is reported as unavailable, not as zero threads.
out=$(FAKE_THREADS_FAIL=yes run_prepare "$clone" 8)
expect_line "gitlab threads error" "$out" "threads=unavailable"
"$here/lock.sh" release "$folder8" >/dev/null
out=$(FAKE_THREADS_FAIL=partial run_prepare "$clone" 8)
expect_line "gitlab threads cut short" "$out" "threads=unavailable"
"$here/lock.sh" release "$folder8" >/dev/null
expect_eq "no private fetch refs left" "$(git -C "$clone" for-each-ref refs/pr-brief)" ""

# Bug path A: cleanup skips a locked folder whose MR closed, and removes an
# unlocked one. MR 7 and 8 are no longer open; MR 9 is the one we brief.
# MR 10 stands for a run of this session stopped with Ctrl-C: its lock is ours.
head10=$(make_change team/app refs/merge-requests/10/head src/billing/charge.ts 'w')
gitlab_mr 10 "$head10" "$old_base"
echo '[{"iid": 7}, {"iid": 8}, {"iid": 10}]' >"$FAKE_DIR/open-mrs.json"
folder10=$(val "$(run_prepare "$clone" 10)" folder)
echo '[{"iid": 9}]' >"$FAKE_DIR/open-mrs.json"
head9=$(make_change team/app refs/merge-requests/9/head src/billing/charge.ts 'z')
gitlab_mr 9 "$head9" "$old_base"
incomplete="$data/pr-brief/gitlab.com/team/app/11"
empty="$data/pr-brief/gitlab.com/team/app/12"
mkdir -p "$incomplete" "$empty"
printf 'platform=gitlab\nhost=gitlab.com\nrepo=team/app\n' >"$incomplete/mr.env"
: >"$empty/mr.env"
followup=$(val "$(portable "$here/lock.sh" take "$folder8" --step lanes)" run_id)
touch -t 202001010000 "$folder8/last-used"
stopped='pid=;start=;since=2020-01-01T00:00:00Z;session=;run=stopped;step=lanes'
abandoned="$data/pr-brief/gitlab.com/other/lib/2"
mkdir -p "$abandoned/worktree"
printf 'platform=gitlab\nhost=gitlab.com\nrepo=other/lib\nnumber=2\nkind=mr\n' >"$abandoned/mr.env"
touch -t 202001010000 "$abandoned/mr.env"
ln -s "$stopped" "$abandoned/lock"
mkdir -p "$data/pr-brief/gitlab.com/other/lib/3"
printf 'platform=gitlab\nhost=gitlab.com\nrepo=other/lib\nnumber=3\nkind=mr\n' >"$data/pr-brief/gitlab.com/other/lib/3/mr.env"
touch -t 202001010000 "$data/pr-brief/gitlab.com/other/lib/3/mr.env"
mkdir -p "$data/pr-brief/gitlab.com/other/lib/4"
printf 'platform=gitlab\nhost=gitlab.com\nrepo=other/lib\nnumber=4\nkind=mr\n' >"$data/pr-brief/gitlab.com/other/lib/4/mr.env"
: >"$FAKE_DIR/calls.log"
out=$(run_prepare "$clone" 9)
expect_rc "cleanup run" $? 0 "$out"
expect_file "cleanup skips the locked folder" "$folder8/worktree"
expect_file "cleanup skips this session's own stopped run" "$folder10/worktree"
expect_no_file "cleanup removes the unlocked closed MR" "$folder"
expect_file "cleanup keeps a recent folder missing its MR number" "$incomplete/mr.env"
expect_file "cleanup cannot reuse another MR's metadata" "$empty/mr.env"
expect_no_file "cleanup removes an abandoned portable brief" "$abandoned"
expect_in "removed list includes the abandoned brief" "$out" "gitlab.com/other/lib/2"
expect_no_file "cleanup removes a folder idle for 7 days" "$data/pr-brief/gitlab.com/other/lib/3"
expect_file "cleanup keeps a recent folder of another repo" "$data/pr-brief/gitlab.com/other/lib/4"
expect_in "removed list" "$out" "gitlab.com/team/app/7"
if grep -q "other%2Flib" "$FAKE_DIR/calls.log"; then bad "cleanup asked the API about another repo"; else ok; fi
"$here/lock.sh" release "$(val "$out" folder)" >/dev/null
out=$(portable "$here/lock.sh" --run "$followup" release "$folder8")
expect_rc "follow-up release after cleanup" $? 0 "$out"

# A worktree made by another clone of the same repo is recreated from this one.
clone2="$tmp/clone-gl-2"
make_clone "$clone2" git@gitlab.com:team/app.git
out=$(run_prepare "$clone2" 9)
expect_rc "second clone" $? 0 "$out"
folder9=$(val "$out" folder)
expect_eq "worktree belongs to the clone in use" \
	"$(cd "$(git -C "$folder9/worktree" rev-parse --path-format=absolute --git-common-dir)" && pwd -P)" \
	"$(cd "$clone2/.git" && pwd -P)"
"$here/lock.sh" release "$folder9" >/dev/null

# No argument: the MR of the current branch, or a clear stop.
out=$(run_prepare "$clone")
expect_rc "no MR for the branch" $? 3 "$out"
cp "$FAKE_DIR/mr-9.json" "$FAKE_DIR/current-mr.json"
out=$(run_prepare "$clone")
expect_rc "current branch MR" $? 0 "$out"
expect_line "current branch MR" "$out" "number=9"
"$here/lock.sh" release "$folder9" >/dev/null

# Not logged in.
out=$(FAKE_AUTH=no run_prepare "$clone" 9)
expect_rc "not logged in" $? 2 "$out"
expect_in "not logged in" "$out" "login=glab auth login --hostname gitlab.com"

# A URL for a repo this clone has no remote for.
out=$(run_prepare "$clone" https://gitlab.com/team/other/-/merge_requests/1)
expect_rc "wrong repo" $? 3 "$out"
expect_in "wrong repo" "$out" "gitlab.com/team/other"
expect_in "wrong repo" "$out" "origin=gitlab.com/team/app"

gl_calls=$(cat "$FAKE_DIR/calls.log")

# ---------------------------------------------------------------- GitHub fork

fresh_fake github
make_remote acme/app
base_gh=$(git -C "$tmp/work/acme/app" rev-parse main)
head56=$(make_change acme/app refs/pull/56/head src/webhooks/verify.ts 'draft change')
cat >"$FAKE_DIR/pr-56.json" <<JSON
{"number": 56, "state": "OPEN", "isDraft": true, "headRefOid": "$head56", "baseRefOid": "$base_gh",
 "baseRefName": "main", "headRefName": "feat", "url": "https://github.com/acme/app/pull/56",
 "title": "Draft change", "body": "", "isCrossRepository": true}
JSON
cat >"$FAKE_DIR/threads-56.json" <<'JSON'
{"data":{"repository":{"pullRequest":{"reviewThreads":{"nodes":[{"id":"t1","isResolved":false,"path":"src/webhooks/verify.ts","line":2,"comments":{"nodes":[{"author":{"login":"bot"},"body":"Bug here","url":"https://github.com/acme/app/pull/56#r1"}]}}]},"comments":{"nodes":[]},"reviews":{"nodes":[]}}}}}
JSON
echo '[{"number": 56}]' >"$FAKE_DIR/open-prs.json"
fork="$tmp/clone-fork"
make_remote ana/app
make_clone "$fork" git@github.com:ana/app.git
git -C "$fork" remote add upstream git@github.com:acme/app.git

out=$(run_prepare "$fork" https://github.com/acme/app/pull/56)
expect_rc "fork by URL" $? 0 "$out"
expect_line "fork by URL" "$out" "remote=upstream"
expect_line "fork by URL" "$out" "kind=pr"
expect_line "fork by URL" "$out" "draft=yes"
expect_line "fork by URL" "$out" "head_sha=$head56"
expect_line "fork by URL" "$out" "base_sha=$(git -C "$fork" merge-base upstream/main "$head56")"
expect_line "fork by URL" "$out" "open_threads=1"
fgh=$(val "$out" folder)
"$here/lock.sh" release "$fgh" >/dev/null
out=$(run_prepare "$fork" 56)
expect_rc "fork by number" $? 0 "$out"
expect_line "fork by number" "$out" "remote=upstream"
"$here/lock.sh" release "$fgh" >/dev/null

out=$(FAKE_THREADS_FAIL=yes run_prepare "$fork" 56)
expect_line "github threads error" "$out" "threads=unavailable"
"$here/lock.sh" release "$fgh" >/dev/null
cp "$FAKE_DIR/threads-56.json" "$tmp/threads-56.bak"
sed 's/"reviewThreads":{/"reviewThreads":{"pageInfo":{"hasNextPage":true},/' "$tmp/threads-56.bak" >"$FAKE_DIR/threads-56.json"
out=$(run_prepare "$fork" 56 --fresh)
expect_line "github threads past the first page" "$out" "threads_truncated=yes"
"$here/lock.sh" release "$fgh" >/dev/null
cp "$tmp/threads-56.bak" "$FAKE_DIR/threads-56.json"

# A PR merged with a merge commit still diffs against its fork point.
before_merge=$(git -C "$tmp/work/acme/app" rev-parse main)
head57=$(make_change acme/app refs/pull/57/head src/billing/charge.ts 'merged change')
git -C "$tmp/work/acme/app" switch -q main
git -C "$tmp/work/acme/app" merge -q --no-ff -m "Merge pull request #57" "$head57"
git -C "$tmp/work/acme/app" push -q "$FAKE_REMOTES/acme/app.git" main
cat >"$FAKE_DIR/pr-57.json" <<JSON
{"number": 57, "state": "MERGED", "isDraft": false, "headRefOid": "$head57", "baseRefOid": "$before_merge",
 "baseRefName": "main", "headRefName": "merged", "url": "https://github.com/acme/app/pull/57",
 "title": "Merged change", "body": "", "isCrossRepository": false}
JSON
out=$(run_prepare "$fork" 57)
expect_rc "merged github PR" $? 0 "$out"
expect_line "merged github PR" "$out" "state=merged"
expect_line "merged github PR diffs from its fork point" "$out" "base_sha=$before_merge"
f57=$(val "$out" folder)
if [ -s "$f57/inputs/numstat.z" ]; then ok; else bad "merged github PR has an empty diff"; fi
"$here/lock.sh" release "$f57" >/dev/null

gh_calls=$(cat "$FAKE_DIR/calls.log")

# ---------------------------------------------------------------- read-only

all_calls=$(printf '%s\n%s\n' "$gl_calls" "$gh_calls")
if printf '%s\n' "$all_calls" | grep -E -- ' (pr|mr) (comment|review|merge|close|edit|create|update|note|approve|reopen)( |$)|--method (POST|PUT|PATCH|DELETE)|-X (POST|PUT|PATCH|DELETE)'; then
	bad "a write call reached gh or glab"
else ok; fi
if printf '%s\n' "$all_calls" | grep '^glab api' | grep -v -- '--method GET' | grep -vE '^glab api user'; then
	bad "a glab api call without --method GET"
else ok; fi

# ---------------------------------------------------------------- arguments

"$here/prepare.sh" --data >/dev/null 2>&1 &
pid=$!
for _ in 1 2 3 4 5 6 7 8 9 10; do kill -0 "$pid" 2>/dev/null || break; sleep 0.3; done
if kill -0 "$pid" 2>/dev/null; then
	kill "$pid"
	bad "--data without a value hangs"
else
	wait "$pid"
	expect_rc "--data without a value" $? 1 ""
fi

# ---------------------------------------------------------------- lock.sh

lf="$tmp/lockcase"
mkdir -p "$lf"
expect_eq "lock free" "$("$here/lock.sh" status "$lf")" "lock=free"
out=$("$here/lock.sh" --run missing step "$lf" lanes)
expect_rc "a step needs an active lock" $? 4 "$out"
expect_eq "a missing lock has no owner" "$out" "lock=free"
out=$("$here/lock.sh" --run missing release "$lf")
expect_rc "releasing an already free lock is harmless" $? 0 "$out"
expect_eq "release reports the free lock" "$out" "lock=free"
"$here/lock.sh" take "$lf" --step follow-up >/dev/null
expect_eq "lock mine" "$("$here/lock.sh" status "$lf")" "lock=mine"
out=$("$here/lock.sh" release "$lf" --run wrong 2>&1)
expect_rc "a misplaced run ID cannot fall back to session ownership" $? 1 "$out"
out=$(portable "$here/lock.sh" take "$lf")
expect_rc "host without ps respects a live process lock" $? 4 "$out"
"$here/lock.sh" step "$lf" teach >/dev/null
expect_in "step recorded" "$(readlink "$lf/lock")" "step=teach"
out=$(PR_BRIEF_OWNER_PID=$other "$here/lock.sh" release "$lf")
expect_rc "release by another session" $? 4 "$out"
"$here/lock.sh" release "$lf" >/dev/null
expect_eq "released" "$("$here/lock.sh" status "$lf")" "lock=free"

TZ=UTC0 "$here/lock.sh" take "$lf" >/dev/null
out=$(TZ=EST5 PR_BRIEF_OWNER_PID=$other "$here/lock.sh" status "$lf")
expect_line "a different timezone cannot free a live lock" "$out" "lock=held"
"$here/lock.sh" release "$lf" >/dev/null

# A clock change can shift the start time ps reports for a live owner.
out=$("$here/lock.sh" take "$lf" --step brief)
clock_id=$(val "$out" run_id)
shifted=$(readlink "$lf/lock" | sed 's/start_utc=[^;]*/start_utc=Thu_Jan_1_00:00:00_1970/')
rm "$lf/lock"
ln -s "$shifted" "$lf/lock"
expect_eq "a shifted start time keeps the run's lock" "$("$here/lock.sh" --run "$clock_id" status "$lf")" "lock=mine"
out=$("$here/lock.sh" --run "$clock_id" step "$lf" lanes)
expect_rc "a shifted start time lets the run continue" $? 0 "$out"
out=$("$here/lock.sh" --run other step "$lf" lanes)
expect_rc "a shifted start time gives another run nothing" $? 4 "$out"
out=$("$here/lock.sh" --run "$clock_id" release "$lf")
expect_rc "a shifted start time lets the run release" $? 0 "$out"
expect_eq "the run's release removes the lock" "$(readlink "$lf/lock" 2>/dev/null)" ""
rm -f "$lf/lock"

# The previous release wrote the session after the step.
ln -s "pid=$$;start=local;since=2020-01-01T00:00:00Z;step=brief;session=one" "$lf/lock"
CLAUDE_CODE_SESSION_ID=one "$here/lock.sh" step "$lf" lanes >/dev/null
out=$(CLAUDE_CODE_SESSION_ID=one "$here/lock.sh" step "$lf" saving)
expect_rc "a legacy lock records a second step" $? 0 "$out"
expect_eq "a step replaces only the step and its time" "$(readlink "$lf/lock" | sed 's/updated=[^;]*/updated=T/g')" \
	"pid=$$;start=local;since=2020-01-01T00:00:00Z;session=one;step=saving;updated=T"
out=$(CLAUDE_CODE_SESSION_ID=one "$here/lock.sh" release "$lf")
expect_rc "a legacy lock is released after a step" $? 0 "$out"
expect_eq "the legacy release removes the lock" "$(readlink "$lf/lock" 2>/dev/null)" ""
rm -f "$lf/lock"

# A sandbox can pass through CLAUDE_PID while hiding that process from both
# ps and kill -0. Use a reaped PID to simulate an invisible host process.
sandbox_folder="$tmp/sandbox"
mkdir "$sandbox_folder"
out=$(portable env CLAUDE_PID="$dead" "$here/lock.sh" take "$sandbox_folder" --step brief)
expect_rc "sandbox takes the lock" $? 0 "$out"
sandbox_id=$(val "$out" run_id)
expect_eq "sandbox recognizes its run" "$(portable "$here/lock.sh" --run "$sandbox_id" status "$sandbox_folder")" "lock=mine"
out=$(portable "$here/lock.sh" --run "$sandbox_id" step "$sandbox_folder" lanes)
expect_rc "sandbox records progress" $? 0 "$out"
out=$(portable "$here/lock.sh" take "$sandbox_folder")
expect_rc "another run respects the sandbox lock" $? 4 "$out"
cp -R "$pf/current/" "$sandbox_folder/stage-sandbox"
out=$(portable "$here/save.sh" --run "$sandbox_id" "$sandbox_folder" "$sandbox_folder/stage-sandbox")
expect_rc "sandbox saves the brief" $? 0 "$out"
expect_file "sandbox publishes the report" "$sandbox_folder/current/report.html"
expect_eq "sandbox releases after saving" "$(portable "$here/lock.sh" status "$sandbox_folder")" "lock=free"

# A later shell can lose visibility of an owner recorded by an earlier one.
hidden="pid=$dead;start=;since=2020-01-01T00:00:00Z;session=;run=hidden;kind=brief;step=lanes"
ln -s "$hidden;updated=$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$lf/lock"
out=$(portable env CLAUDE_PID="$dead" "$here/lock.sh" take "$lf")
expect_rc "a recent step protects a hidden process" $? 4 "$out"
rm "$lf/lock"
ln -s "$hidden" "$lf/lock"
out=$(portable env CLAUDE_PID="$dead" "$here/lock.sh" take "$lf")
expect_rc "a sandbox can reclaim a lock idle for seven days" $? 0 "$out"
rm "$lf/lock"

# An unreadable timestamp isn't evidence that a run has stopped.
ln -s "$stopped;updated=1" "$lf/lock"
out=$(portable "$here/lock.sh" take "$lf")
expect_rc "ambiguous lock age blocks automatic takeover" $? 4 "$out"
rm "$lf/lock"

# An interrupted portable run must not block the next brief indefinitely.
ln -s "$stopped" "$lf/lock"
expect_eq "expired portable lock" "$(portable "$here/lock.sh" status "$lf")" "lock=free"
cp -R "$pf/current/" "$lf/stage-expired"
out=$(portable "$here/save.sh" --run stopped "$lf" "$lf/stage-expired")
expect_rc "expired run cannot save" $? 4 "$out"
expect_no_file "expired run publishes nothing" "$lf/current"
out=$(portable "$here/lock.sh" --run stopped step "$lf" saving)
expect_rc "expired run cannot resume" $? 4 "$out"
expect_eq "an expired lock has no owner" "$out" "lock=free"
out=$(portable "$here/lock.sh" take "$lf")
expect_rc "reclaim expired portable lock without --unlock" $? 0 "$out"
new_id=$(val "$out" run_id)
out=$(portable "$here/lock.sh" --run stopped release "$lf")
expect_rc "expired run cannot release replacement" $? 4 "$out"
out=$(portable "$here/lock.sh" --run "$new_id" release "$lf")
expect_rc "replacement releases its lock" $? 0 "$out"

# Two Claude sessions can share a long-lived process. Follow-ups also
# share the worktree, even when both start in the same session.
out=$(CLAUDE_CODE_SESSION_ID=one "$here/lock.sh" take "$lf" --step blast-radius)
first_id=$(val "$out" run_id)
live=$(readlink "$lf/lock" | sed 's/since=[^;]*/since=2020-01-01T00:00:00Z/')
rm "$lf/lock"
ln -s "$live" "$lf/lock"
out=$(CLAUDE_CODE_SESSION_ID=two "$here/lock.sh" take "$lf")
expect_rc "different session, same live process even after seven days" $? 4 "$out"
expect_in "new session sees the owner" "$out" "owner=pid $$"
out=$(CLAUDE_CODE_SESSION_ID=one "$here/lock.sh" take "$lf" --step teach)
expect_rc "another follow-up in the same session waits" $? 4 "$out"
expect_in "take identifies a conflict in this session" "$out" "this session"
expect_in "take explains how to release a stopped follow-up" "$out" "lock.sh release"
out=$(CLAUDE_CODE_SESSION_ID=one "$here/lock.sh" --run "$first_id" release "$lf")
expect_rc "original follow-up still owns the lock" $? 0 "$out"

# Only one of two concurrent callers can create the lock symlink.
"$here/lock.sh" take "$lf" >"$tmp/first" &
first=$!
"$here/lock.sh" take "$lf" >"$tmp/second"
second_rc=$?
wait "$first"
case "$?:$second_rc" in
0:4) winner="$tmp/first" ;;
4:0) winner="$tmp/second" ;;
*) bad "concurrent takes did not yield one owner and one refusal"; winner="$tmp/first" ;;
esac
first_id=$(val "$(cat "$winner")" run_id)
expect_eq "concurrent take winner owns the lock" "$("$here/lock.sh" --run "$first_id" status "$lf")" "lock=mine"
out=$("$here/lock.sh" take "$lf" --unlock)
expect_rc "explicit takeover succeeds" $? 0 "$out"
out=$("$here/lock.sh" --run "$first_id" step "$lf" saving)
expect_rc "old owner cannot overwrite a completed takeover" $? 4 "$out"

echo "pass=$pass fail=$fail"
[ $fail = 0 ]
