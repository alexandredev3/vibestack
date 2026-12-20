#!/usr/bin/env bash
# Take, check, or release the lock on one MR folder. A brief, "go deeper" and
# follow-ups (blast-radius, teach) each hold it while they run, so a cleanup
# or a second session can't change the folder under them.
# With no stable process ID or a hidden owner, locks expire after 7 idle days.
#
# Usage: lock.sh [--run ID] <command> <mr-folder> [options]
#   --run ID                         put this first for status, step and release
#                                    using the run_id from prepare.sh or take
#   status <folder>                  print lock=free|mine|held, and the owner when held
#   take <folder> [--step NAME] [--unlock]
#                                    take the lock; --unlock takes it from a live
#                                    owner too, so ask the user first.
#                                    Prints run_id= for step, status and release.
#   step <folder> NAME               record what the owner is doing now
#   release <folder>                 drop the lock if this session holds it
#
# Exit codes: 0 done; 1 bad input or a failed command; 4 lock unavailable
# or lost. A failed step prints lock=free if the lock is missing or expired.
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

show_status() {
	local state
	state=$(lock_state "$f")
	echo "lock=$state"
	if [ "$state" = held ]; then echo "owner=$(lock_describe "$(lock_record "$f")")"; fi
	exit "${1:-0}"
}

case "$cmd" in
status)
	end_args "$@"
	show_status
	;;
take)
	[ -z "$run_id" ] || die "take starts a new run and does not accept --run"
	step=follow-up unlock=""
	while [ $# -gt 0 ]; do
		case "$1" in
		--step) step=${2:?--step needs a value}; shift 2 ;;
		--unlock) unlock=1; shift ;;
		*) die "unknown option: $1" ;;
		esac
	done
	[ -d "$f" ] || die "no such MR folder: $f"
	new_run
	lock_take "$f" "$step" ${unlock:+--unlock} || exit_with_lock_conflict "$f"
	echo "lock=mine"
	printf 'run_id=%s\n' "$run_id"
	;;
step)
	case "${1:-}" in "" | -*) die "step needs a name (put --run ID first, see -h)" ;; esac
	step=$1
	shift
	end_args "$@"
	lock_set_step "$f" "$step" || show_status "$?"
	echo "lock=mine"
	;;
release)
	end_args "$@"
	lock_release "$f" || show_status "$?"
	echo "lock=free"
	;;
*) die "unknown command: $cmd (see -h)" ;;
esac
