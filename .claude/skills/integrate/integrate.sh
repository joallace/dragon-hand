#!/usr/bin/env bash
# Branch/worktree integration helper for the /integrate skill. Read-only:
# it never merges, checks out, moves a ref, removes or deletes anything.
# Trial merges are `git merge-tree --write-tree` (dangling objects only).
#
#   integrate.sh report  [base]       unmerged branches: age, ahead/behind,
#                                     worktree, trial merge vs base, branch
#                                     pairs that conflict with each other
#   integrate.sh check   <merge> [..] audit merge commit(s): files and markdown
#                                     headings lost vs both parents, docs where
#                                     one side's changes were dropped wholesale
#   integrate.sh cleanup [base]       merged branches and their worktrees, with
#                                     dirty / live-job flags (prints commands,
#                                     runs none)
#
# base defaults to local `main` (the branch the user merges into).
# Exit status: 0 = nothing flagged, 1 = something needs a look, 2 = usage.
set -uo pipefail

JOBS_DIR="${CLAUDE_JOBS_DIR:-$HOME/.claude/jobs}"
flagged=0
# The main checkout (first entry of the worktree list).
TOP=$(git worktree list --porcelain | head -1 | sed 's/^worktree //')

die() { echo "integrate.sh: $*" >&2; exit 2; }

age() { git log -1 --format=%cr "$1" 2>/dev/null; }

# Branch -> worktree path ("" if none), from `git worktree list --porcelain`.
declare -A WT_OF=()
load_worktrees() {
	local path="" line
	while IFS= read -r line; do
		case "$line" in
			"worktree "*) path="${line#worktree }" ;;
			"branch refs/heads/"*) WT_OF["${line#branch refs/heads/}"]="$path" ;;
		esac
	done < <(git worktree list --porcelain)
}

# Worktree paths that a Claude job not yet finished is working in.
declare -A LIVE_WT=()
LIVE_UNKNOWN=0
load_live_jobs() {
	if ! command -v jq >/dev/null; then
		echo "!! jq not found: live Claude jobs can't be detected; nothing is offered for removal" >&2
		LIVE_UNKNOWN=1
		return 0
	fi
	local f st wt
	for f in "$JOBS_DIR"/*/state.json; do
		[ -f "$f" ] || continue
		st=$(jq -r '.state // ""' "$f" 2>/dev/null)
		wt=$(jq -r '.worktreePath // ""' "$f" 2>/dev/null)
		[ -n "$wt" ] || continue
		case "$st" in done|stopped|failed) ;; *) LIVE_WT["$wt"]="$st" ;; esac
	done
}

# Uncommitted/untracked entries in worktree $1; "?" if git status fails
# (broken or locked worktree), which callers treat as not clean.
dirty_count() {
	local out
	out=$(git -C "$1" status --porcelain 2>/dev/null) || { echo "?"; return; }
	[ -z "$out" ] && echo 0 || wc -l <<<"$out"
}
is_clean() { [ "$(dirty_count "$1")" = 0 ]; }

# Trial merge of $2 into $1. Sets MT_TREE (result tree), MT_CONFLICTS
# (newline list of conflicted paths) and returns merge-tree's status.
trial_merge() {
	local out rc
	out=$(git merge-tree --write-tree --name-only --no-messages "$1" "$2" 2>/dev/null)
	rc=$?
	MT_TREE=$(printf '%s\n' "$out" | head -1)
	MT_CONFLICTS=$(printf '%s\n' "$out" | tail -n +2 | sed '/^$/d' | sort -u)
	return $rc
}

# Markdown headings of <rev>:<path> (empty if the file is missing there).
headings() {
	git show "$1:$2" 2>/dev/null | grep -E '^#{1,6} ' | sed 's/[[:space:]]*$//' | sort -u
}

# How many times heading $1 occurs in <rev>:<path> ($2, $3).
heading_count() {
	git show "$2:$3" 2>/dev/null | sed 's/[[:space:]]*$//' | grep -cxF -- "$1"
}

exists_in() { git cat-file -e "$1:$2" 2>/dev/null; }

# True if 3-way applying base->lost onto result changes nothing, i.e. the
# result already holds the "lost" side's edits. Args are blob ids (base may
# be empty for a file both sides added).
WORK=""
reapplies_cleanly_as_noop() {
	[ -n "$WORK" ] || { WORK=$(mktemp -d "${TMPDIR:-/tmp}/integrate.XXXXXX"); trap 'rm -rf "$WORK"' EXIT; }
	git cat-file blob "$1" >"$WORK/res"
	if [ -n "$2" ]; then git cat-file blob "$2" >"$WORK/base"; else : >"$WORK/base"; fi
	git cat-file blob "$3" >"$WORK/lost"
	git merge-file -p "$WORK/res" "$WORK/base" "$WORK/lost" >"$WORK/out" 2>/dev/null || return 1
	cmp -s "$WORK/out" "$WORK/res"
}

# Three-way audit of a merge result tree against its two sides.
#   audit_merge <ours> <theirs> <mergebase> <result-tree-or-commit> <label>
# Prints problems indented; returns 1 if any.
audit_merge() {
	local ours=$1 theirs=$2 mb=$3 res=$4 bad=0 path h
	local changed_o changed_t
	# --no-renames: a rename must list its old path too, or that path would
	# look like a file the merge lost.
	changed_o=$(git diff --no-renames --name-only "$mb" "$ours")
	changed_t=$(git diff --no-renames --name-only "$mb" "$theirs")

	# Files that one side added/kept-and-changed but the result lacks.
	while IFS= read -r path; do
		[ -n "$path" ] || continue
		if ! exists_in "$res" "$path"; then
			if { exists_in "$ours" "$path" && ! grep -qxF "$path" <<<"$changed_t"; } ||
				{ exists_in "$theirs" "$path" && ! grep -qxF "$path" <<<"$changed_o"; } ||
				{ exists_in "$ours" "$path" && exists_in "$theirs" "$path"; }; then
				echo "    LOST FILE  $path (present on a side that did not delete it)"
				bad=1
			fi
		fi
	done < <(printf '%s\n%s\n' "$changed_o" "$changed_t" | sort -u)

	# Files only one side changed: a merge takes that side, so a result still
	# equal to the merge base means the change was thrown away (any file type).
	local changed_r one
	changed_r=$(git diff --no-renames --name-only "$mb" "$res")
	one=$(printf '%s\n%s\n' "$changed_o" "$changed_t" | sed '/^$/d' | sort | uniq -u)
	while IFS= read -r path; do
		[ -n "$path" ] || continue
		grep -qxF -- "$path" <<<"$changed_r" && continue
		exists_in "$res" "$path" || continue # deletions: LOST FILE above
		echo "    DROPPED  $path: one side changed it, the result is still the merge base's"
		bad=1
	done <<<"$one"

	# Markdown both sides touched: headings expected in the result.
	# A heading is expected if a side has it and the other side did not
	# remove it (it is on that side too, or it was never in the merge base).
	local both
	both=$(comm -12 <(sort -u <<<"$changed_o") <(sort -u <<<"$changed_t") | grep -E '\.md$')
	while IFS= read -r path; do
		[ -n "$path" ] || continue
		exists_in "$res" "$path" || continue
		local ho ht hb hr
		ho=$(headings "$ours" "$path"); ht=$(headings "$theirs" "$path")
		hb=$(headings "$mb" "$path"); hr=$(headings "$res" "$path")
		# Counted per heading, so losing one of two "## Notes" sections shows.
		# Expected count = 3-way: base count plus each side's change.
		while IFS= read -r h; do
			[ -n "$h" ] || continue
			local co ct cb cr want
			co=$(heading_count "$h" "$ours" "$path"); ct=$(heading_count "$h" "$theirs" "$path")
			cb=$(heading_count "$h" "$mb" "$path"); cr=$(heading_count "$h" "$res" "$path")
			want=$((co + ct - cb))
			[ $want -lt 0 ] && want=0
			# Both sides adding the same heading usually merges to one copy.
			[ $co -gt $cb ] && [ $ct -gt $cb ] && want=$((co > ct ? co : ct))
			if [ "$cr" -lt "$want" ]; then
				echo "    LOST HEADING  $path: $h (expected $want, result has $cr)"
				bad=1
			fi
		done < <(printf '%s\n%s\n' "$ho" "$ht" | sort -u)
		# One side's edits dropped wholesale: result identical to the other
		# side, and re-applying the lost side's change (3-way) would still
		# alter it. A side that already contains the other's edits isn't lost.
		local bo bt br
		bo=$(git rev-parse -q --verify "$ours:$path" 2>/dev/null)
		bt=$(git rev-parse -q --verify "$theirs:$path" 2>/dev/null)
		br=$(git rev-parse -q --verify "$res:$path" 2>/dev/null)
		if [ -n "$bo" ] && [ -n "$bt" ] && [ "$bo" != "$bt" ] && { [ "$br" = "$bo" ] || [ "$br" = "$bt" ]; }; then
			local side="theirs" lost=$bt
			[ "$br" = "$bt" ] && { side="ours"; lost=$bo; }
			if ! reapplies_cleanly_as_noop "$br" "$(git rev-parse -q --verify "$mb:$path" 2>/dev/null)" "$lost"; then
				echo "    ONE-SIDED  $path: result equals one parent, $side side's edits are gone"
				bad=1
			fi
		fi
	done <<<"$both"
	return $bad
}

cmd_report() {
	local base=${1:-main} b mb ahead behind wt wtinfo st
	git rev-parse -q --verify "$base" >/dev/null || die "no such base: $base"
	load_worktrees; load_live_jobs
	echo "== Base: $base ($(git rev-parse --short "$base"), $(age "$base"))"
	if git rev-parse -q --verify origin/main >/dev/null; then
		read -r behind ahead < <(git rev-list --left-right --count origin/main..."$base")
		local note=""; [ "$base" = main ] && note=" (unpushed)"
		echo "   vs origin/main: $ahead ahead$note, $behind behind"
	fi
	local -a unmerged=()
	while IFS= read -r b; do
		[ "$b" = "$base" ] && continue
		unmerged+=("$b")
	done < <(git branch --no-merged "$base" --format='%(refname:short)' |
		while IFS= read -r x; do printf '%s %s\n' "$(git log -1 --format=%ct "$x")" "$x"; done |
		sort -rn | cut -d' ' -f2)

	echo
	echo "== ${#unmerged[@]} branch(es) not merged into $base (newest first)"
	local -A CLEAN=()
	for b in "${unmerged[@]}"; do
		mb=$(git merge-base "$base" "$b")
		read -r behind ahead < <(git rev-list --left-right --count "$base"..."$b")
		wt=${WT_OF[$b]:-}
		wtinfo="no worktree"
		if [ -n "$wt" ]; then
			wtinfo="worktree ${wt#"$TOP/"}"
			if [ ! -d "$wt" ]; then wtinfo+=" (directory gone)"
			elif ! is_clean "$wt"; then wtinfo+=", $(dirty_count "$wt") uncommitted"; fi
			[ -n "${LIVE_WT[$wt]:-}" ] && wtinfo+=", LIVE JOB (${LIVE_WT[$wt]})"
		fi
		echo
		echo "-- $b  [$(age "$b"); +$ahead/-$behind vs $base; $wtinfo]"
		git log --format='     %h %s' -3 "$base".."$b"
		[ "$ahead" -gt 3 ] && echo "     ... $((ahead - 3)) more"
		local rc=0
		trial_merge "$base" "$b" || rc=$?
		if [ $rc -gt 1 ]; then
			echo "   merge: git merge-tree failed (unrelated histories?)"
			flagged=1
		elif [ $rc = 0 ]; then
			if audit_merge "$base" "$b" "$mb" "$MT_TREE" "$b"; then
				echo "   merge: clean"
			else
				echo "   merge: clean, but the audit above flags lost content"
				flagged=1
			fi
			CLEAN[$b]=1
		else
			echo "   merge: CONFLICTS in"
			sed 's/^/     /' <<<"$MT_CONFLICTS"
			flagged=1
		fi
		# Deleted docs are a review point even when the merge is clean.
		local dels
		dels=$(git diff --name-only --diff-filter=D "$mb" "$b" -- '*.md' 'docs/*')
		if [ -n "$dels" ]; then
			echo "   deletes docs (confirm intended):"
			sed 's/^/     /' <<<"$dels"
			flagged=1
		fi
	done

	# Among branches that merge cleanly into base: does merging A first make
	# B conflict? (B merged into a dangling commit of base+A; no ref is made.)
	echo
	echo "== Clean branches that conflict once another is merged first"
	local -a clean=()
	for b in "${unmerged[@]}"; do [ -n "${CLEAN[$b]:-}" ] && clean+=("$b"); done
	local i j n=${#clean[@]} any=0 tree_a commit_a
	for ((i = 0; i < n; i++)); do
		trial_merge "$base" "${clean[i]}"
		tree_a=$MT_TREE
		commit_a=$(git commit-tree "$tree_a" -p "$base" -p "${clean[i]}" -m tmp </dev/null)
		for ((j = i + 1; j < n; j++)); do
			if ! trial_merge "$commit_a" "${clean[j]}"; then
				echo "   ${clean[i]} + ${clean[j]}: $(tr '\n' ' ' <<<"$MT_CONFLICTS")"
				any=1
			fi
		done
	done
	[ $any = 0 ] && echo "   none"
	return $flagged
}

cmd_check() {
	[ $# -ge 1 ] || die "check needs a merge commit (e.g. HEAD)"
	local c p1 p2 mb
	for c in "$@"; do
		git rev-parse -q --verify "$c^{commit}" >/dev/null || die "not a commit: $c"
		p1=$(git rev-parse -q --verify "$c^1") || true
		p2=$(git rev-parse -q --verify "$c^2") || { echo "== $c is not a merge commit, skipped"; continue; }
		mb=$(git merge-base "$p1" "$p2")
		echo "== $(git log -1 --format='%h %s' "$c")"
		git rev-parse -q --verify "$c^3" >/dev/null &&
			echo "   note: octopus merge, only the first two parents are audited"
		if audit_merge "$p1" "$p2" "$mb" "$c" "$c"; then
			echo "   ok: no file or heading lost vs either parent"
		else
			flagged=1
		fi
	done
	return $flagged
}

cmd_cleanup() {
	local base=${1:-main} b wt n
	git rev-parse -q --verify "$base" >/dev/null || die "no such base: $base"
	load_worktrees; load_live_jobs
	local top=$TOP cur
	cur=$(git rev-parse --show-toplevel)
	echo "== Branches merged into $base (or origin/main) that can go"
	local -a merged=()
	while IFS= read -r b; do
		case "$b" in main|master|"$base") continue ;; esac
		merged+=("$b")
	done < <({ git branch --merged "$base" --format='%(refname:short)'
		git rev-parse -q --verify origin/main >/dev/null &&
			git branch --merged origin/main --format='%(refname:short)'; } | sort -u)
	n=0
	local into
	for b in "${merged[@]}"; do
		wt=${WT_OF[$b]:-}
		# Which base holds it: `git branch -d` only accepts a branch merged
		# into HEAD or its upstream, so this tells where to run the delete.
		into=""
		git merge-base --is-ancestor "$b" "$base" && into=$base
		git rev-parse -q --verify origin/main >/dev/null &&
			git merge-base --is-ancestor "$b" origin/main && into="${into:+$into, }origin/main"
		if [ "$wt" = "$top" ] || [ "$wt" = "$cur" ]; then
			echo "   [skip: current/main checkout]  $b  $wt"; continue
		fi
		# A worktree whose branch was never committed to (reflog = just the
		# creation): someone may be starting in it, or its work is uncommitted.
		# It is "merged" only because it has nothing of its own. Never offered.
		if [ -n "$wt" ] && [ "$(git reflog show --format=%H "refs/heads/$b" -- 2>/dev/null | wc -l)" = 1 ]; then
			echo "   [skip: never committed to, may be in use]  $b  $wt"; continue
		fi
		if [ -n "$wt" ] && [ -n "${LIVE_WT[$wt]:-}" ]; then
			echo "   [skip: live job ${LIVE_WT[$wt]}]  $b  $wt"; flagged=1; continue
		fi
		if [ "$LIVE_UNKNOWN" = 1 ] && [ -n "$wt" ]; then
			echo "   [skip: live jobs unknown (no jq)]  $b  $wt"; flagged=1; continue
		fi
		if [ -z "$wt" ]; then
			echo "   [no worktree]  $b ($(age "$b"), merged into $into)"
			echo "      git branch -d $b"
			n=$((n + 1)); continue
		fi
		if [ ! -d "$wt" ]; then
			echo "   [directory gone]  $b ($(age "$b"))  $wt"
			echo "      git worktree prune"
			echo "      git branch -d $b"
			n=$((n + 1)); continue
		fi
		if ! is_clean "$wt"; then
			echo "   [skip: $(dirty_count "$wt") uncommitted change(s) (? = git status failed), look first]  $b  $wt"
			flagged=1; continue
		fi
		echo "   [removable]  $b ($(age "$b"), $(du -sh "$wt" 2>/dev/null | cut -f1), merged into $into)  $wt"
		echo "      git worktree remove $wt"
		echo "      git branch -d $b"
		n=$((n + 1))
	done
	echo "   $n removable (run each command on its own; never --force / -D)"
	return $flagged
}

sub=${1:-report}; shift || true
case "$sub" in
	report) cmd_report "$@" ;;
	check) cmd_check "$@" ;;
	cleanup) cmd_cleanup "$@" ;;
	-h|--help|help) sed -n '2,19p' "$0" | grep '^#' | sed 's/^# \{0,1\}//' ;;
	*) die "unknown subcommand: $sub (report | check | cleanup)" ;;
esac
