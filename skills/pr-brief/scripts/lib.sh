# Shared helpers for prepare.sh, lock.sh and save.sh. Source it after setting
# `here` to the scripts directory; never run it.
#
# The lock symlink records one run ID across all the run's shell calls.
# A known long-lived process lets us recover automatically after a crash.
# A shell PID can't tell us whether the agent is still working.

: "${here:?set here before sourcing lib.sh}"

idle_minutes=$((7 * 24 * 60))

die() { echo "error: $1" >&2; exit "${2:-1}"; }
ts() { "$here/node-ts" "$here/platform.ts" "$@"; }
lower() { printf '%s' "$1" | tr '[:upper:]' '[:lower:]'; }
now_utc() { date -u +%Y-%m-%dT%H:%M:%SZ; }

owner_pid() {
	if [ -n "${PR_BRIEF_OWNER_PID:-}" ]; then echo "$PR_BRIEF_OWNER_PID"; return; fi
	if [ -n "${CLAUDE_PID:-}" ]; then
		# A sandbox may inherit the host PID but hide the process. Use the
		# portable lock so another run cannot mistake it for a dead owner.
		if kill -0 "$CLAUDE_PID" 2>/dev/null; then echo "$CLAUDE_PID"; fi
		return
	fi
	local p=$$ comm
	while [ -n "$p" ] && [ "$p" -gt 1 ] 2>/dev/null; do
		comm=$(ps -o comm= -p "$p" 2>/dev/null) || break
		case "${comm##*/}" in claude | claude.exe) echo "$p"; return ;; esac
		p=$(ps -o ppid= -p "$p" 2>/dev/null | tr -d ' ')
	done
}

proc_start() { LC_ALL=C TZ=UTC ps -o lstart= -p "$1" 2>/dev/null | tr -s ' ' '_' | sed 's/^_//; s/_$//'; }

run_id=""
new_run() {
	run_id=$(ts run-id) || die "can't allocate a run ID"
	[ -n "$run_id" ] || die "missing run ID"
}

use_run() {
	run_id=${1:-}
	[ -n "$run_id" ] || die "--run needs a run ID"
}

end_args() {
	[ $# -eq 0 ] || die "unexpected argument: $1 (put --run ID first, see -h)"
}

owner_record() {
	local pid=$1 start=""
	[ -z "$pid" ] || start=$(proc_start "$pid")
	printf 'pid=%s;start_utc=%s;since=%s;session=%s;run=%s;kind=%s;step=%s' \
		"$pid" "$start" "$(now_utc)" "${CLAUDE_CODE_SESSION_ID:-}" "$run_id" "$3" "$2"
}

# lock_field <record> <key>
lock_field() { printf '%s' "$1" | tr ';' '\n' | sed -n "s/^$2=//p" | head -1; }

lock_record() { readlink "$1/lock" 2>/dev/null; }

lock_recent() {
	local updated
	# A step renews the lock without losing the start time in the owner message.
	updated=$(lock_field "$1" updated)
	[ -n "$updated" ] || updated=$(lock_field "$1" since)
	[ "$(ts older-than "$updated" "$idle_minutes")" != yes ]
}

owner_alive() {
	local pid start current
	pid=$(lock_field "$1" pid)
	if [ -z "$pid" ]; then
		[ -n "$(lock_field "$1" run)" ] && lock_recent "$1"
		return
	fi
	if ! kill -0 "$pid" 2>/dev/null; then
		# A later shell may see fewer processes than the one that took the lock.
		if [ -n "${CLAUDE_PID:-}" ] && ! kill -0 "$CLAUDE_PID" 2>/dev/null; then
			lock_recent "$1"
		else
			[ "$(ts process-ended "$pid")" != yes ]
		fi
		return
	fi
	# A clock change can shift the start time ps reports. A matching run ID
	# already proves the PID wasn't reused.
	if [ -n "$run_id" ] && [ "$(lock_field "$1" run)" = "$run_id" ]; then return 0; fi
	# Older records used local time and locale, so a mismatch can't prove PID reuse.
	start=$(lock_field "$1" start_utc)
	[ -n "$start" ] || return 0
	current=$(proc_start "$pid")
	# A host without process metadata cannot establish PID reuse.
	[ -z "$current" ] || [ "$current" = "$start" ]
}

same_process() {
	local pid
	pid=$(lock_field "$1" pid)
	[ -n "$pid" ] && [ "$pid" = "$(owner_pid)" ] &&
		[ "$(lock_field "$1" session)" = "${CLAUDE_CODE_SESSION_ID:-}" ]
}

owns_lock() { # <folder> <record>
	if [ -n "$run_id" ]; then
		[ "$(lock_field "$2" run)" = "$run_id" ] || return 1
	else
		same_process "$2" || return 1
	fi
	# The age or process check can overlap a takeover.
	[ "$(lock_record "$1")" = "$2" ]
}

# lock_state <folder>: prints free, mine, or held
lock_state() {
	local rec
	rec=$(lock_record "$1") || { echo free; return; }
	if ! owner_alive "$rec"; then echo free
	elif owns_lock "$1" "$rec"; then echo mine
	else echo held
	fi
}

# lock_describe <record>: one line for the stop message
lock_describe() {
	local since pid
	pid=$(lock_field "$1" pid)
	since=$(lock_field "$1" since)
	printf '%ssince %s, last step: %s' "${pid:+pid $pid, }" "${since:-unknown}" "$(lock_field "$1" step)"
}

# A blocked take can be an active follow-up, even within this session.
lock_conflict() {
	local f=$1 rec
	rec=$(lock_record "$f") && owner_alive "$rec" || die "could not take the lock on $f"
	echo "lock=held"
	echo "owner=$(lock_describe "$rec")"
	if same_process "$rec"; then
		printf 'hint=Only after confirming the run in this session has stopped, run %q release %q\n' "$here/lock.sh" "$f"
	elif [ -n "${2:-}" ]; then
		die "$2 is locked by another run" 4
	fi
	exit 4
}

# lock_take <folder> <step> [force] [kind]: 0 taken, 4 held by another run.
# force=1 is --unlock: it takes the lock from a live owner too.
lock_take() {
	local f=$1 step=$2 force=${3:-0} kind=${4:-follow-up} me rec moved tries=0
	me=$(owner_pid)
	mkdir -p "$f" || return 1
	while [ $tries -lt 5 ]; do
		tries=$((tries + 1))
		ln -s "$(owner_record "$me" "$step" "$kind")" "$f/lock" 2>/dev/null && return 0
		rec=$(lock_record "$f") || continue
		if [ "$force" != 1 ] && owner_alive "$rec"; then
			# Only prepare can restart a brief. A follow-up may still be using the worktree.
			[ "$kind" = brief ] && [ "$(lock_field "$rec" kind)" = brief ] && same_process "$rec" || return 4
		fi
		[ "$(lock_record "$f")" = "$rec" ] || continue
		# Another taker can replace the stale lock between our read and our
		# move. If the record we moved isn't the one we judged, put it back.
		if mv "$f/lock" "$f/lock.stale.$$" 2>/dev/null; then
			moved=$(readlink "$f/lock.stale.$$" 2>/dev/null)
			if [ "$moved" != "$rec" ]; then
				ln -s "$moved" "$f/lock" 2>/dev/null
			fi
			rm -f "$f/lock.stale.$$"
		fi
	done
	return 4
}

# lock_set_step <folder> <step>: owner only, keeps the since time.
lock_set_step() {
	local f=$1 rec tmp kept
	rec=$(lock_record "$f") || return 4
	owner_alive "$rec" && owns_lock "$f" "$rec" || return 4
	# Older records put the session after the step, so keep every other field.
	kept=$(printf '%s' "$rec" | tr ';' '\n' | grep -Ev '^(step|updated)=' | paste -sd ';' -)
	tmp="$f/lock.new.$$"
	ln -s "$kept;step=$2;updated=$(now_utc)" "$tmp" &&
		mv -f "$tmp" "$f/lock"
}

# lock_release <folder>: 0 released or already free, 4 held by someone else.
lock_release() {
	case $(lock_state "$1") in
	mine) rm -f "$1/lock" || return 1 ;;
	held) return 4 ;;
	esac
	return 0
}
