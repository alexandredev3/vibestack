#!/usr/bin/env bash
# Swap a staged brief into an MR folder in one step. The stage must hold
# report.md, chat.md, report.html and state.json. It moves to runs/<id>, and
# the `current` symlink is replaced by one rename, so current/ always shows a
# whole brief, old or new, even if the run is killed halfway.
#
# Usage: save.sh [--run ID] <mr-folder> <stage-dir> [--keep-lock]
#   --run ID     use the run_id from prepare.sh
#   --keep-lock  keep holding the lock after the swap (default: release it)
#
# Prints current=, report_md=, report_html= and chat= paths.
#
# Exit codes: 0 saved; 1 bad input or an incomplete stage (nothing changed);
# 4 this session doesn't hold the lock, for example after another session
# took it with --unlock (nothing changed).
set -u

case "${1:-}" in
-h | --help | "") sed -n '2,/^set -u/p' "$0" | sed '$d; s/^# \{0,1\}//'; exit 0 ;;
esac

here=$(cd "$(dirname "$0")" && pwd)
. "$here/lib.sh"

if [ "${1:-}" = --run ]; then use_run "${2:-}"; shift 2; fi
f=${1:-}
stage=${2:-}
keep=0
[ -n "$f" ] || die "missing mr-folder (see -h)"
[ -n "$stage" ] || die "missing stage-dir (see -h)"
shift 2
if [ "${1:-}" = --keep-lock ]; then keep=1; shift; fi
end_args "$@"
[ -d "$f" ] || die "no such MR folder: $f"
[ -d "$stage" ] || die "no such stage: $stage"
f=$(cd "$f" && pwd -P)
stage=$(cd "$stage" && pwd -P)
case "$stage" in "$f"/*) ;; *) die "the stage must be inside the MR folder, so the swap is one rename" ;; esac

for name in report.md chat.md report.html state.json; do
	[ -s "$stage/$name" ] || die "the stage has no $name; nothing was saved"
done
if ! lock_set_step "$f" saving; then
	echo "error: this session doesn't hold the lock on $f; nothing was saved" >&2
	exit 4
fi

id="$(date -u +%Y%m%dT%H%M%SZ)-$$"
mkdir -p "$f/runs" || die "cannot create $f/runs"
mv "$stage" "$f/runs/$id" || die "cannot move the stage into runs/"
ln -s "runs/$id" "$f/current.new.$$" || die "cannot create the new current link"
if ! ts rename "$f/current.new.$$" "$f/current"; then
	rm -f "$f/current.new.$$"
	die "the swap failed; current/ still shows the previous brief"
fi

for old in "$f"/runs/* "$f"/stage-*; do
	[ -e "$old" ] || continue
	[ "$old" = "$f/runs/$id" ] && continue
	rm -rf "$old"
done
touch "$f/last-used"
[ $keep = 1 ] || lock_release "$f"

printf 'current=%s\nreport_md=%s\nreport_html=%s\nchat=%s\n' \
	"$f/current" "$f/current/report.md" "$f/current/report.html" "$f/current/chat.md"
