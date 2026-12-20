#!/usr/bin/env bash
# Take, check, or release the lock on one MR folder. A brief, "go deeper" and
# follow-ups (blast-radius, teach) each hold it while they run, so a cleanup
# or a second session can't change the folder under them.
# Without a stable process ID, a lock expires 7 days after take or the last step.
#
# Usage: lock.sh [--run ID] <command> <mr-folder> [options]
#   --run ID                         use the run_id from prepare.sh or take
#   status <folder>                  print lock=free|mine|held, and the owner when held
#   take <folder> [--step NAME] [--unlock]
#                                    take the lock; --unlock takes it from a live
#                                    owner too, so ask the user first.
#                                    Prints run_id= for step, status and release.
#   step <folder> NAME               record what the owner is doing now
#   release <folder>                 drop the lock if this session holds it
#
# Exit codes: 0 done; 1 bad input; 4 another live session holds the lock
# (its owner is printed as owner=...).
set -u

case "${1:-}" in
-h | --help | "") sed -n '2,/^set -u/p' "$0" | sed '$d; s/^# \{0,1\}//'; exit 0 ;;
esac

here=$(cd "$(dirname "$0")" && pwd)
. "$here/lib.sh"

if [ "$1" = --run ]; then use_run "${2:-}"; shift 2; fi
cmd=${1:-}
f=${2:-}
[ -n "$f" ] || die "missing mr-folder (see -h)"
shift 2

held() {
	echo "lock=held"
	echo "owner=$(lock_describe "$(lock_record "$f")")"
	exit 4
}

case "$cmd" in
status)
	state=$(lock_state "$f")
	echo "lock=$state"
	[ "$state" = held ] && echo "owner=$(lock_describe "$(lock_record "$f")")"
	exit 0
	;;
take)
	step=follow-up force=0
	while [ $# -gt 0 ]; do
		case "$1" in
		--step) step=${2:?--step needs a value}; shift 2 ;;
		--unlock) force=1; shift ;;
		*) die "unknown option: $1" ;;
		esac
	done
	[ -d "$f" ] || die "no such MR folder: $f"
	new_run
	lock_take "$f" "$step" "$force" || held
	echo "lock=mine"
	printf 'run_id=%s\n' "$run_id"
	;;
step)
	[ $# -ge 1 ] || die "step needs a name"
	lock_set_step "$f" "$1" || held
	echo "lock=mine"
	;;
release)
	lock_release "$f" || held
	echo "lock=free"
	;;
*) die "unknown command: $cmd (see -h)" ;;
esac
