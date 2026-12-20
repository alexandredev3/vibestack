: "${here:?set here before sourcing lib.sh}"

idle_minutes=$((7 * 24 * 60))

die() { echo "error: $1" >&2; exit "${2:-1}"; }
ts() { "$here/node-ts" "$here/platform.ts" "$@"; }
lower() { printf '%s' "$1" | tr '[:upper:]' '[:lower:]'; }
now_utc() { date -u +%Y-%m-%dT%H:%M:%SZ; }

process_visible() { kill -0 "$1" 2>/dev/null; }
process_ended() { [ "$(ts process-ended "$1")" = yes ]; }
# A sandbox may inherit the host PID but hide the process.
claude_process_hidden() { [ -n "${CLAUDE_PID:-}" ] && ! process_visible "$CLAUDE_PID"; }

stable_owner_pid_if_any() {
	if [ -n "${PR_BRIEF_OWNER_PID:-}" ]; then echo "$PR_BRIEF_OWNER_PID"; return; fi
	if [ -n "${CLAUDE_PID:-}" ]; then
		claude_process_hidden || echo "$CLAUDE_PID"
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

drop_lock_fields() { printf '%s' "$1" | tr ';' '\n' | grep -Ev "^($2)=" | paste -sd ';' -; }

lock_record() { readlink "$1/lock" 2>/dev/null; }
lock_unchanged() { [ "$(lock_record "$1")" = "$2" ]; }

lock_recent() {
	local last_active
	last_active=$(lock_field "$1" updated)
	[ -n "$last_active" ] || last_active=$(lock_field "$1" since)
	[ "$(ts older-than "$last_active" "$idle_minutes")" != yes ]
}

is_this_run() { [ -n "$run_id" ] && [ "$(lock_field "$1" run)" = "$run_id" ]; }

pid_reuse_proven() {
	local recorded current
	recorded=$(lock_field "$1" start_utc)
	[ -n "$recorded" ] || return 1
	current=$(proc_start "$(lock_field "$1" pid)")
	[ -n "$current" ] && [ "$current" != "$recorded" ]
}

owner_alive() {
	local pid
	pid=$(lock_field "$1" pid)
	if [ -z "$pid" ]; then
		[ -n "$(lock_field "$1" run)" ] && lock_recent "$1"
	elif process_visible "$pid"; then
		# A clock change can shift the start time ps reports.
		is_this_run "$1" || ! pid_reuse_proven "$1"
	elif claude_process_hidden; then
		# A later shell may see fewer processes than the one that took the lock.
		lock_recent "$1"
	else
		! process_ended "$pid"
	fi
}

same_process() {
	local pid
	pid=$(lock_field "$1" pid)
	[ -n "$pid" ] && [ "$pid" = "$(stable_owner_pid_if_any)" ] &&
		[ "$(lock_field "$1" session)" = "${CLAUDE_CODE_SESSION_ID:-}" ]
}

owns_lock() {
	local f=$1 rec=$2
	if [ -n "$run_id" ]; then
		is_this_run "$rec" || return 1
	else
		same_process "$rec" || return 1
	fi
	lock_unchanged "$f" "$rec"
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

exit_with_lock_conflict() {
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

restarts_own_brief() {
	local kind=$1 rec=$2
	[ "$kind" = brief ] && [ "$(lock_field "$rec" kind)" = brief ] && same_process "$rec"
}

evict_lock() {
	local f=$1 judged=$2 aside="$1/lock.stale.$$" moved
	lock_unchanged "$f" "$judged" || return 0
	mv "$f/lock" "$aside" 2>/dev/null || return 0
	moved=$(readlink "$aside" 2>/dev/null)
	if [ "$moved" != "$judged" ]; then
		ln -s "$moved" "$f/lock" 2>/dev/null
	fi
	rm -f "$aside"
}

lock_take() {
	local f=$1 step=$2 kind=follow-up owner="" unlock="" rec tries=0
	shift 2
	while [ $# -gt 0 ]; do
		case "$1" in
		--kind) kind=$2; shift 2 ;;
		--owner) owner=$2; shift 2 ;;
		--unlock) unlock=1; shift ;;
		*) die "lock_take: unknown option: $1" ;;
		esac
	done
	[ -n "$owner" ] || owner=$(stable_owner_pid_if_any)
	mkdir -p "$f" || return 1
	while [ $tries -lt 5 ]; do
		tries=$((tries + 1))
		ln -s "$(owner_record "$owner" "$step" "$kind")" "$f/lock" 2>/dev/null && return 0
		rec=$(lock_record "$f") || continue
		if [ -z "$unlock" ] && owner_alive "$rec" && ! restarts_own_brief "$kind" "$rec"; then
			return 4
		fi
		evict_lock "$f" "$rec"
	done
	return 4
}

# lock_set_step <folder> <step>: owner only, keeps the since time.
lock_set_step() {
	local f=$1 rec tmp kept
	rec=$(lock_record "$f") || return 4
	owner_alive "$rec" && owns_lock "$f" "$rec" || return 4
	kept=$(drop_lock_fields "$rec" 'step|updated')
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
