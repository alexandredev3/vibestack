# Shared helpers for prepare.sh, lock.sh and save.sh. Source it after setting
# `here` to the scripts directory; never run it.
#
# The lock is a symlink named `lock` in the MR folder. Its target is the
# owner record, `pid=..;start=..;since=..;step=..;session=..`, so creating it
# is atomic and reading it is one readlink. The owner is the Claude process
# (CLAUDE_PID in the Bash tool, else the nearest `claude` ancestor, else the
# parent shell). A lock whose process ended, or whose PID now belongs to a
# process with another start time, counts as free.

: "${here:?set here before sourcing lib.sh}"

die() { echo "error: $1" >&2; exit "${2:-1}"; }
ts() { "$here/node-ts" "$here/platform.ts" "$@"; }
lower() { printf '%s' "$1" | tr '[:upper:]' '[:lower:]'; }
now_utc() { date -u +%Y-%m-%dT%H:%M:%SZ; }

owner_pid() {
	if [ -n "${PR_TRIAGE_OWNER_PID:-}" ]; then echo "$PR_TRIAGE_OWNER_PID"; return; fi
	if [ -n "${CLAUDE_PID:-}" ]; then echo "$CLAUDE_PID"; return; fi
	local p=$$ comm
	while [ -n "$p" ] && [ "$p" -gt 1 ] 2>/dev/null; do
		comm=$(ps -o comm= -p "$p" 2>/dev/null) || break
		case "${comm##*/}" in claude | claude.exe) echo "$p"; return ;; esac
		p=$(ps -o ppid= -p "$p" 2>/dev/null | tr -d ' ')
	done
	echo "$PPID"
}

proc_start() { ps -o lstart= -p "$1" 2>/dev/null | tr -s ' ' '_' | sed 's/^_//; s/_$//'; }

# owner_record <pid> <step> [since]
owner_record() {
	printf 'pid=%s;start=%s;since=%s;step=%s;session=%s' \
		"$1" "$(proc_start "$1")" "${3:-$(now_utc)}" "$2" "${CLAUDE_CODE_SESSION_ID:-}"
}

# lock_field <record> <key>
lock_field() { printf '%s' "$1" | tr ';' '\n' | sed -n "s/^$2=//p" | head -1; }

lock_record() { readlink "$1/lock" 2>/dev/null; }

owner_alive() {
	local pid start
	pid=$(lock_field "$1" pid)
	start=$(lock_field "$1" start)
	[ -n "$pid" ] && kill -0 "$pid" 2>/dev/null || return 1
	[ -z "$start" ] || [ "$(proc_start "$pid")" = "$start" ]
}

# lock_state <folder>: prints free, mine, or held
lock_state() {
	local rec
	rec=$(lock_record "$1") || { echo free; return; }
	if [ "$(lock_field "$rec" pid)" = "$(owner_pid)" ]; then echo mine
	elif owner_alive "$rec"; then echo held
	else echo free
	fi
}

# lock_describe <record>: one line for the stop message
lock_describe() {
	local since
	since=$(lock_field "$1" since)
	printf 'pid %s, since %s, last step: %s' "$(lock_field "$1" pid)" "${since:-unknown}" "$(lock_field "$1" step)"
}

# lock_take <folder> <step> [force]: 0 taken, 4 held by another live process.
# force=1 is --unlock: it takes the lock from a live owner too.
lock_take() {
	local f=$1 step=$2 force=${3:-0} me rec moved tries=0
	me=$(owner_pid)
	mkdir -p "$f" || return 1
	while [ $tries -lt 5 ]; do
		tries=$((tries + 1))
		ln -s "$(owner_record "$me" "$step")" "$f/lock" 2>/dev/null && return 0
		rec=$(lock_record "$f") || continue
		if [ "$(lock_field "$rec" pid)" = "$me" ]; then
			lock_set_step "$f" "$step"
			return 0
		fi
		if [ "$force" = 1 ] || ! owner_alive "$rec"; then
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
	[ "$(lock_field "$rec" pid)" = "$(owner_pid)" ] || return 4
	tmp="$f/lock.new.$$"
	ln -s "$(owner_record "$(owner_pid)" "$2" "$(lock_field "$rec" since)")" "$tmp" &&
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
