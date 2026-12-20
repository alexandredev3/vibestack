# Shared helpers for prepare.sh, lock.sh and save.sh. Source it after setting
# `here` to the scripts directory; never run it.
#
# The lock symlink records one run ID across all the run's shell calls.
# A known long-lived process lets us recover automatically after a crash.
# A shell PID can't tell us whether the agent is still working.

: "${here:?set here before sourcing lib.sh}"

die() { echo "error: $1" >&2; exit "${2:-1}"; }
ts() { "$here/node-ts" "$here/platform.ts" "$@"; }
lower() { printf '%s' "$1" | tr '[:upper:]' '[:lower:]'; }
now_utc() { date -u +%Y-%m-%dT%H:%M:%SZ; }

owner_pid() {
	if [ -n "${PR_BRIEF_OWNER_PID:-}" ]; then echo "$PR_BRIEF_OWNER_PID"; return; fi
	if [ -n "${CLAUDE_PID:-}" ]; then echo "$CLAUDE_PID"; return; fi
	local p=$$ comm
	while [ -n "$p" ] && [ "$p" -gt 1 ] 2>/dev/null; do
		comm=$(ps -o comm= -p "$p" 2>/dev/null) || break
		case "${comm##*/}" in claude | claude.exe) echo "$p"; return ;; esac
		p=$(ps -o ppid= -p "$p" 2>/dev/null | tr -d ' ')
	done
}

proc_start() { ps -o lstart= -p "$1" 2>/dev/null | tr -s ' ' '_' | sed 's/^_//; s/_$//'; }

run_id=""
new_run() {
	run_id=$(ts run-id) || die "can't allocate a run ID"
	[ -n "$run_id" ] || die "missing run ID"
}

use_run() {
	run_id=${1:-}
	[ -n "$run_id" ] || die "--run needs a run ID"
}

owner_record() {
	local pid=$1 start=""
	[ -z "$pid" ] || start=$(proc_start "$pid")
	printf 'pid=%s;start=%s;since=%s;session=%s;run=%s;step=%s' \
		"$pid" "$start" "$(now_utc)" "${CLAUDE_CODE_SESSION_ID:-}" "$run_id" "$2"
}

# lock_field <record> <key>
lock_field() { printf '%s' "$1" | tr ';' '\n' | sed -n "s/^$2=//p" | head -1; }

lock_record() { readlink "$1/lock" 2>/dev/null; }

owner_alive() {
	local pid start current
	pid=$(lock_field "$1" pid)
	# Without a stable PID only release, save or an explicit takeover can end the run.
	if [ -z "$pid" ]; then [ -n "$(lock_field "$1" run)" ]; return; fi
	start=$(lock_field "$1" start)
	kill -0 "$pid" 2>/dev/null || return 1
	[ -n "$start" ] || return 0
	current=$(proc_start "$pid")
	# A host without process metadata cannot establish PID reuse.
	[ -z "$current" ] || [ "$current" = "$start" ]
}

same_process() {
	local pid
	pid=$(lock_field "$1" pid)
	[ -n "$pid" ] && [ "$pid" = "$(owner_pid)" ] &&
		[ "$(lock_field "$1" session)" = "${CLAUDE_CODE_SESSION_ID:-}" ] && owner_alive "$1"
}

owns_lock() {
	if [ -n "$run_id" ]; then [ "$(lock_field "$1" run)" = "$run_id" ]
	else same_process "$1"
	fi
}

# lock_state <folder>: prints free, mine, or held
lock_state() {
	local rec
	rec=$(lock_record "$1") || { echo free; return; }
	if owns_lock "$rec"; then echo mine
	elif owner_alive "$rec"; then echo held
	else echo free
	fi
}

# lock_describe <record>: one line for the stop message
lock_describe() {
	local since pid
	pid=$(lock_field "$1" pid)
	since=$(lock_field "$1" since)
	printf '%ssince %s, last step: %s' "${pid:+pid $pid, }" "${since:-unknown}" "$(lock_field "$1" step)"
}

# lock_take <folder> <step> [force]: 0 taken, 4 held by another run.
# force=1 is --unlock: it takes the lock from a live owner too.
lock_take() {
	local f=$1 step=$2 force=${3:-0} me rec moved tries=0
	me=$(owner_pid)
	mkdir -p "$f" || return 1
	while [ $tries -lt 5 ]; do
		tries=$((tries + 1))
		ln -s "$(owner_record "$me" "$step")" "$f/lock" 2>/dev/null && return 0
		rec=$(lock_record "$f") || continue
		# Claude can restart a stopped brief in the same session. Cleanup
		# must skip even that session's locks.
		if [ "$force" = 1 ] || ! owner_alive "$rec" || { [ "$step" != cleanup ] && same_process "$rec"; }; then
			# Another taker can replace the stale lock between our read and our
			# move. If the record we moved isn't the one we judged, put it back.
			if mv "$f/lock" "$f/lock.stale.$$" 2>/dev/null; then
				moved=$(readlink "$f/lock.stale.$$" 2>/dev/null)
				if [ "$moved" != "$rec" ]; then
					ln -s "$moved" "$f/lock" 2>/dev/null
				fi
				rm -f "$f/lock.stale.$$"
			fi
			continue
		fi
		return 4
	done
	return 4
}

# lock_set_step <folder> <step>: owner only, keeps the since time.
lock_set_step() {
	local f=$1 rec tmp
	rec=$(lock_record "$f") || return 4
	owns_lock "$rec" || return 4
	tmp="$f/lock.new.$$"
	ln -s "${rec%%;step=*};step=$2" "$tmp" &&
		mv -f "$tmp" "$f/lock"
}

# lock_release <folder>: 0 released or already free, 4 held by someone else.
lock_release() {
	case $(lock_state "$1") in
	mine) rm -f "$1/lock" ;;
	held) return 4 ;;
	esac
	return 0
}
