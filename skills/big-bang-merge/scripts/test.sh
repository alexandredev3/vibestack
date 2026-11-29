#!/usr/bin/env bash
# Fixture tests for detect-platform.sh, naming-samples.sh, and open-stack.sh.
# Builds throwaway repos, local bare remotes, and fake gh/glab CLIs under a
# temp dir. Touches no network, no real remote, and no global git config.
#
# Usage: test.sh
set -u

case "${1:-}" in
-h|--help) sed -n '2,/^set -u/p' "$0" | sed '$d; s/^# \{0,1\}//'; exit 0 ;;
esac

here=$(cd "$(dirname "$0")" && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
export PATH="$tmp/bin:$PATH"
export FAKE_LOGIN=ana-lima

pass=0 fail=0
ok() { pass=$((pass + 1)); }
bad() { fail=$((fail + 1)); echo "FAIL: $*"; }
has_line() { printf '%s\n' "$1" | grep -qxF -- "$2"; }
expect_line() { if has_line "$2" "$3"; then ok; else bad "$1: missing line '$3'"; fi; }
expect_no_line() { if has_line "$2" "$3"; then bad "$1: unexpected line '$3'"; else ok; fi; }
expect_in() { if printf '%s' "$2" | grep -qF -- "$3"; then ok; else bad "$1: missing '$3'"; fi; }
expect_not_in() { if printf '%s' "$2" | grep -qF -- "$3"; then bad "$1: unexpected '$3'"; else ok; fi; }
expect_eq() { if [ "$2" = "$3" ]; then ok; else bad "$1: got '$2', want '$3'"; fi; }

mkdir -p "$tmp/bin"

# Shared by both fakes: log the call, then answer from files in $FAKE_DIR.
cat >"$tmp/bin/fake-common" <<'EOF'
dir=${FAKE_DIR:?}
{ printf '%s' "$tool"; printf ' %s' "$@"; printf '\n'; } >>"$dir/calls.log"
val() { local want=$1; shift; while [ $# -gt 0 ]; do [ "$1" = "$want" ] && { echo "$2"; return; }; shift; done; }
authed() { [ "${FAKE_AUTH:-no}" = yes ]; }
next_num() { local n; n=$(( $(cat "$dir/counter" 2>/dev/null || echo 100) + 1 )); echo $n >"$dir/counter"; echo $n; }
EOF

cat >"$tmp/bin/gh" <<'EOF'
#!/usr/bin/env bash
tool=gh
. "$(dirname "$0")/fake-common"
case "$1 ${2:-}" in
"auth status") authed ;;
"api user") authed || exit 1; echo "$FAKE_LOGIN" ;;
"pr list")
	head=$(val --head "$@")
	if [ -n "$head" ]; then cat "$dir/existing-$head" 2>/dev/null; exit 0; fi
	case " $* " in
	*" --author "*) cat "$dir/user-mrs" 2>/dev/null ;;
	*) cat "$dir/project-mrs" 2>/dev/null ;;
	esac
	;;
"pr create")
	n=$(next_num); cp "$(val --body-file "$@")" "$dir/body-$n"
	echo "https://github.com/acme/app/pull/$n"
	;;
"pr edit") cp "$(val --body-file "$@")" "$dir/edit-$3" ;;
*) echo "fake gh: unhandled: $*" >&2; exit 9 ;;
esac
EOF

cat >"$tmp/bin/glab" <<'EOF'
#!/usr/bin/env bash
tool=glab
. "$(dirname "$0")/fake-common"
case "$1 ${2:-}" in
"auth status") authed ;;
"api user") authed || exit 1; printf '{\n  "id": 7,\n  "username": "%s"\n}\n' "$FAKE_LOGIN" ;;
"mr list")
	src=$(val --source-branch "$@")
	if [ -n "$src" ]; then cat "$dir/existing-$src" 2>/dev/null; exit 0; fi
	case " $* " in
	*" --author "*) cat "$dir/user-mrs" 2>/dev/null ;;
	*) cat "$dir/project-mrs" 2>/dev/null ;;
	esac
	;;
"mr create")
	n=$(next_num); cp "$(val --description-file "$@")" "$dir/body-$n"
	src=$(val --source-branch "$@")
	printf 'Creating merge request for %s into %s in team/app\n\n!%s %s (%s)\n https://gitlab.acme.io/team/app/-/merge_requests/%s\n' \
		"$src" "$(val --target-branch "$@")" "$n" "$(val --title "$@")" "$src" "$n"
	;;
"mr update") cp "$(val --description-file "$@")" "$dir/edit-$3" ;;
*) echo "fake glab: unhandled: $*" >&2; exit 9 ;;
esac
EOF
chmod +x "$tmp/bin/gh" "$tmp/bin/glab"

# fresh_fake <name>: a new empty state dir for the fakes.
fresh_fake() { export FAKE_DIR="$tmp/fake-$1"; mkdir -p "$FAKE_DIR"; : >"$FAKE_DIR/calls.log"; }

# make_repo <dir> <origin-url>: repo on main with one commit by the user.
make_repo() {
	git init -q -b main "$1"
	git -C "$1" config user.email ana@acme.io
	git -C "$1" config user.name Ana
	git -C "$1" commit -q --allow-empty -m "initial"
	git -C "$1" remote add origin "$2"
}

# branch_as <repo> <branch> <email> <subject>: a branch off main whose tip
# commit is authored by <email>.
branch_as() {
	git -C "$1" switch -q -c "$2" main
	git -C "$1" -c user.email="$3" commit -q --allow-empty -m "$4"
	git -C "$1" switch -q main
}

# with_bare_push <repo>: pushes from <repo> go to a local bare repo, while
# origin's fetch URL keeps the hosted URL that detect-platform.sh reads.
with_bare_push() {
	git init -q --bare "$1.origin.git"
	git -C "$1" config remote.origin.pushurl "$1.origin.git"
	git -C "$1" push -q origin main 2>/dev/null
}

## detect-platform.sh

fresh_fake detect
export FAKE_AUTH=yes

r="$tmp/gh-ssh"
make_repo "$r" git@github.com:acme/app.git
git -C "$r" update-ref refs/remotes/origin/main HEAD
out=$("$here/detect-platform.sh" "$r")
expect_line "github ssh" "$out" "host=github.com"
expect_line "github ssh" "$out" "platform=github"
expect_line "github ssh" "$out" "cli=gh"
expect_line "github ssh" "$out" "authed=yes"
expect_line "github ssh" "$out" "platform_user=ana-lima"
expect_line "github ssh" "$out" "trunk=main"

r="$tmp/gl-https"
make_repo "$r" https://ana:tok3n@gitlab.acme.io/team/app.git
git -C "$r" update-ref refs/remotes/origin/master HEAD
out=$("$here/detect-platform.sh" "$r")
expect_line "self-hosted gitlab" "$out" "host=gitlab.acme.io"
expect_line "self-hosted gitlab" "$out" "platform=gitlab"
expect_line "self-hosted gitlab" "$out" "cli=glab"
expect_line "self-hosted gitlab" "$out" "platform_user=ana-lima"
expect_line "self-hosted gitlab" "$out" "trunk=master"
expect_not_in "self-hosted gitlab hides the token" "$out" "tok3n"

export FAKE_AUTH=no
out=$("$here/detect-platform.sh" "$r")
expect_line "gitlab by host name when not logged in" "$out" "platform=gitlab"
expect_line "gitlab by host name when not logged in" "$out" "authed=no"
expect_line "gitlab by host name when not logged in" "$out" "platform_user="

r="$tmp/other"
make_repo "$r" ssh://git@code.example.org:2222/team/app.git
git -C "$r" update-ref refs/remotes/origin/develop HEAD
git -C "$r" symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/develop
out=$("$here/detect-platform.sh" "$r")
expect_line "unknown host" "$out" "host=code.example.org"
expect_line "unknown host" "$out" "platform=unknown"
expect_line "unknown host" "$out" "cli=none"
expect_line "trunk from origin/HEAD" "$out" "trunk=develop"

mkdir "$tmp/not-a-repo"
"$here/detect-platform.sh" "$tmp/not-a-repo" >/dev/null 2>&1
expect_eq "not a git repo exits 1" "$?" "1"

## naming-samples.sh

fresh_fake samples
export FAKE_AUTH=no

r="$tmp/samples-user"
make_repo "$r" git@github.com:acme/app.git
branch_as "$r" ABC-1-fix-login ana@acme.io "ABC-1 Fix login redirect"
branch_as "$r" ABC-2-add-export ana@acme.io "ABC-2 Add CSV export"
branch_as "$r" ABC-3-drop-legacy ana@acme.io "ABC-3 Drop legacy flag"
branch_as "$r" feat/bob-thing bob@acme.io "feat: bob's thing"
out=$("$here/naming-samples.sh" "$r")
expect_line "user source" "$out" "source=user"
expect_line "user source" "$out" "user_email=ana@acme.io"
expect_line "user source" "$out" "branch=ABC-2-add-export"
expect_line "user source" "$out" "commit=ABC-3 Drop legacy flag"
expect_no_line "user source skips other authors" "$out" "branch=feat/bob-thing"
expect_no_line "user source skips other authors" "$out" "commit=feat: bob's thing"
expect_no_line "user source skips trunk" "$out" "branch=main"

r="$tmp/samples-project"
make_repo "$r" git@github.com:acme/app.git
branch_as "$r" ABC-9-mine ana@acme.io "ABC-9 Mine"
branch_as "$r" feat/a bob@acme.io "feat: a"
branch_as "$r" feat/b bob@acme.io "feat: b"
branch_as "$r" fix/c cy@acme.io "fix: c"
out=$("$here/naming-samples.sh" "$r")
expect_line "project source" "$out" "source=project"
expect_line "project source" "$out" "branch=feat/a"
expect_line "project source" "$out" "commit=fix: c"
expect_no_line "project source skips the user" "$out" "branch=ABC-9-mine"

r="$tmp/samples-none"
make_repo "$r" git@github.com:acme/app.git
out=$("$here/naming-samples.sh" "$r")
expect_line "no samples" "$out" "source=none"
expect_not_in "no samples prints no branch lines" "$out" "branch="

export FAKE_AUTH=yes
printf '%s\n' "branch=ana/merged-one" "mr_title=Merged one" "branch=ana/merged-two" "mr_title=Merged two" \
	"branch=ana/merged-three" "mr_title=Merged three" >"$FAKE_DIR/user-mrs"
out=$("$here/naming-samples.sh" "$r")
expect_line "user source from the CLI" "$out" "source=user"
expect_line "user source from the CLI" "$out" "platform_user=ana-lima"
expect_line "user source from the CLI" "$out" "branch=ana/merged-two"
expect_line "user source from the CLI" "$out" "mr_title=Merged three"

out=$("$here/naming-samples.sh" -n 2 "$r")
expect_no_line "-n caps the samples" "$out" "branch=ana/merged-three"

## open-stack.sh

# stack_repo <dir> <origin-url>: three stacked branches s-1 <- s-2 <- s-3,
# body files, and a stack file at <dir>.stack.
stack_repo() {
	make_repo "$1" "$2"
	with_bare_push "$1"
	git -C "$1" switch -q -c s-1 main && git -C "$1" commit -q --allow-empty -m one
	git -C "$1" switch -q -c s-2 && git -C "$1" commit -q --allow-empty -m two
	git -C "$1" switch -q -c s-3 && git -C "$1" commit -q --allow-empty -m three
	git -C "$1" switch -q main
	printf 'Body one.\n' >"$1.b1"
	printf 'Body two.\n' >"$1.b2"
	printf 'Body three.\n' >"$1.b3"
	printf '%s\t%s\t%s\t%s\n' \
		s-1 main "feat(db): add invites table" "$1.b1" \
		s-2 s-1 "feat(api): add POST /invites" "$1.b2" \
		s-3 s-2 "feat(web): invite modal" "$1.b3" >"$1.stack"
}

fresh_fake gh-stack
export FAKE_AUTH=yes
r="$tmp/stack-gh"
stack_repo "$r" https://github.com/acme/app.git
out=$("$here/open-stack.sh" "$r.stack" "$r" 2>&1)
expect_eq "github stack exits 0" "$?" "0"
expect_line "github stack" "$out" "mr=https://github.com/acme/app/pull/101"
expect_line "github stack" "$out" "mr=https://github.com/acme/app/pull/103"
calls=$(cat "$FAKE_DIR/calls.log")
expect_in "github stack drafts" "$calls" "gh pr create --draft --base main --head s-1"
expect_in "github stack targets the branch below" "$calls" "gh pr create --draft --base s-1 --head s-2"
expect_in "github stack targets the branch below" "$calls" "gh pr create --draft --base s-2 --head s-3"
for b in s-1 s-2 s-3; do
	if git --git-dir="$r.origin.git" show-ref --verify --quiet "refs/heads/$b"; then ok; else bad "github stack: $b not pushed"; fi
done
e1=$(cat "$FAKE_DIR/edit-101") e2=$(cat "$FAKE_DIR/edit-102") e3=$(cat "$FAKE_DIR/edit-103")
expect_line "github links, part 1" "$e1" "Part 1 of 3."
expect_line "github links, part 1" "$e1" "Next: #102 (feat(api): add POST /invites)."
expect_line "github links, part 2" "$e2" "Part 2 of 3. Merge after #101 (feat(db): add invites table)."
expect_line "github links, part 2" "$e2" "Next: #103 (feat(web): invite modal)."
expect_line "github links keep the body" "$e2" "Body two."
expect_line "github links, part 3" "$e3" "Part 3 of 3. Merge after #102 (feat(api): add POST /invites)."
expect_not_in "github links, part 3 has no next" "$e3" "Next:"

fresh_fake gl-stack
r="$tmp/stack-gl"
stack_repo "$r" git@gitlab.acme.io:team/app.git
out=$("$here/open-stack.sh" "$r.stack" "$r" 2>&1)
expect_eq "gitlab stack exits 0" "$?" "0"
expect_line "gitlab stack" "$out" "mr=https://gitlab.acme.io/team/app/-/merge_requests/102"
calls=$(cat "$FAKE_DIR/calls.log")
expect_in "gitlab stack drafts" "$calls" "glab mr create --draft --source-branch s-2 --target-branch s-1"
expect_in "gitlab stack updates descriptions" "$calls" "glab mr update 102 --description-file"
expect_line "gitlab links use !" "$(cat "$FAKE_DIR/edit-102")" "Part 2 of 3. Merge after !101 (feat(db): add invites table)."

fresh_fake reuse
r="$tmp/stack-reuse"
stack_repo "$r" https://github.com/acme/app.git
echo "https://github.com/acme/app/pull/77" >"$FAKE_DIR/existing-s-1"
out=$("$here/open-stack.sh" "$r.stack" "$r" 2>&1)
expect_eq "rerun exits 0" "$?" "0"
expect_line "rerun reuses the open PR" "$out" "mr=https://github.com/acme/app/pull/77"
expect_not_in "rerun doesn't recreate it" "$(cat "$FAKE_DIR/calls.log")" "--head s-1 --title"
expect_line "rerun links to the reused PR" "$(cat "$FAKE_DIR/edit-101")" "Part 2 of 3. Merge after #77 (feat(db): add invites table)."

fresh_fake single
r="$tmp/stack-one"
stack_repo "$r" https://github.com/acme/app.git
head -1 "$r.stack" >"$r.one"
out=$("$here/open-stack.sh" "$r.one" "$r" 2>&1)
expect_eq "stack of one exits 0" "$?" "0"
expect_eq "stack of one keeps the body as is" "$(cat "$FAKE_DIR/body-101")" "Body one."
expect_not_in "stack of one makes no edits" "$(cat "$FAKE_DIR/calls.log")" "pr edit"

fresh_fake dry
r="$tmp/stack-dry"
stack_repo "$r" https://github.com/acme/app.git
out=$("$here/open-stack.sh" --dry-run "$r.stack" "$r" 2>&1)
expect_eq "dry run exits 0" "$?" "0"
expect_line "dry run prints the push" "$out" "+ git push -u origin s-2"
expect_in "dry run prints the create" "$out" "+ gh pr create --draft --base s-1 --head s-2"
expect_in "dry run prints the edit" "$out" "+ gh pr edit"
expect_not_in "dry run opens nothing" "$(cat "$FAKE_DIR/calls.log")" "pr create"
if git --git-dir="$r.origin.git" show-ref --verify --quiet refs/heads/s-1; then bad "dry run pushed s-1"; else ok; fi

fresh_fake noauth
export FAKE_AUTH=no
r="$tmp/stack-noauth"
stack_repo "$r" https://github.com/acme/app.git
"$here/open-stack.sh" "$r.stack" "$r" >/dev/null 2>&1
expect_eq "not logged in exits 3" "$?" "3"
if git --git-dir="$r.origin.git" show-ref --verify --quiet refs/heads/s-3; then ok; else bad "not logged in: s-3 not pushed"; fi
expect_not_in "not logged in opens nothing" "$(cat "$FAKE_DIR/calls.log")" "pr create"

export FAKE_AUTH=yes
printf '%s\t%s\t%s\t%s\n' s-2 nowhere "feat: x" "$r.b2" >"$r.badbase"
"$here/open-stack.sh" "$r.badbase" "$r" >/dev/null 2>&1
expect_eq "unknown base exits 1" "$?" "1"
printf '%s\t%s\t%s\n' s-1 main "feat: x" >"$r.short"
"$here/open-stack.sh" "$r.short" "$r" >/dev/null 2>&1
expect_eq "three fields exits 1" "$?" "1"

echo "$pass passed, $fail failed"
[ $fail -eq 0 ]
