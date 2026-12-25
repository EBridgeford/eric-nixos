# shellcheck shell=bash
# Removes agent worktrees that are finished, with `git twig remove` (Git's removal: target/ and other ignored files
# go with the worktree, branches stay). Finished means: no tracked changes and no untracked files, HEAD already on
# the repository's default branch (or every commit of it patch-equivalent to one there), nothing touched for
# WORKTREE_GC_IDLE_HOURS hours, and no process working in it. Every other worktree is listed with the reason it
# stays; nothing here forces a removal. Also clears twig staging (<git dir>/twigs/staging/*) left more than a day
# by failed creations, while no git-twig runs.
# WORKTREE_GC_DRY_RUN=1 lists what it would remove and removes nothing.
# Runs under writeShellApplication's errexit, nounset and pipefail.
set -euo pipefail
idle_hours=${WORKTREE_GC_IDLE_HOURS:-6}
dry_run=${WORKTREE_GC_DRY_RUN:-}
IFS=: read -r -a roots <<<"${WORKTREE_GC_ROOTS:-$HOME/.worktrees}"
now=$(date +%s)

# Directories some process has as its working directory.
busy=$(for p in /proc/[0-9]*; do readlink "$p/cwd" 2>/dev/null || true; done | sort -u)

default_branch() { # $1: repository; prints a ref that names its default branch
	local r=$1 ref
	ref=$(git -C "$r" symbolic-ref -q --short refs/remotes/origin/HEAD 2>/dev/null) && {
		if git -C "$r" rev-parse -q --verify "refs/heads/${ref#origin/}" >/dev/null; then echo "${ref#origin/}"; else echo "$ref"; fi
		return
	}
	for ref in main master dev; do
		git -C "$r" rev-parse -q --verify "refs/heads/$ref" >/dev/null && {
			echo "$ref"
			return
		}
	done
	return 1
}

declare -A commons=()
for root in "${roots[@]}"; do
	[ -d "$root" ] || continue
	while IFS= read -r -d '' gitfile; do
		d=$(dirname "$gitfile")
		common=$(git -C "$d" rev-parse --path-format=absolute --git-common-dir 2>/dev/null) || {
			echo "keep $d: not a git worktree"
			continue
		}
		[ "$(git -C "$d" rev-parse --show-toplevel)" = "$d" ] || continue
		commons[$common]=1
		repo=$(dirname "$common")
		if grep -qxF -- "$d" <<<"$busy" || grep -qF -- "$d/" <<<"$busy"; then
			echo "keep $d: a process works in it"
			continue
		fi
		if [ -n "$(git -C "$d" status --porcelain --untracked-files=normal)" ]; then
			echo "keep $d: uncommitted or untracked changes"
			continue
		fi
		base=$(default_branch "$repo") || {
			echo "keep $d: no default branch in $repo"
			continue
		}
		head=$(git -C "$d" rev-parse HEAD)
		# Commits of HEAD with no patch-equivalent commit on base. No pipe: under pipefail a reader that stops early
		# (grep -q) fails the writer with SIGPIPE, and unmerged work would read as merged.
		unmerged=$(git -C "$repo" rev-list --count --cherry-pick --right-only --no-merges "$base...$head") || {
			echo "keep $d: cannot compare with $base"
			continue
		}
		if [ "$unmerged" -ne 0 ]; then
			echo "keep $d: $unmerged commits not on $base"
			continue
		fi
		newest=$(find "$d" \( -path "$d/.git" -o -path "$d/target" \) -prune -o -printf '%T@\n' 2>/dev/null | sort -n | tail -n 1 || true)
		newest=${newest%.*}
		if [ -n "$newest" ] && [ $((now - newest)) -lt $((idle_hours * 3600)) ]; then
			echo "keep $d: used in the last $idle_hours hours"
			continue
		fi
		if [ -n "$dry_run" ]; then
			echo "would remove $d (repository $repo, merged into $base)"
			continue
		fi
		if (cd "$common" && git-twig remove "$d"); then
			echo "removed $d (repository $repo, merged into $base)"
		else
			echo "keep $d: git twig remove failed"
		fi
	done < <(find "$root" -mindepth 1 -maxdepth 3 -name .git -type f -print0)
done

for common in "${!commons[@]}"; do
	[ -n "$dry_run" ] || git -C "$common" worktree prune
	staging="$common/twigs/staging"
	[ -d "$staging" ] || continue
	if pgrep -x git-twig >/dev/null; then
		echo "keep $staging: git-twig is running"
		continue
	fi
	while IFS= read -r -d '' stale; do
		if [ -n "$dry_run" ]; then
			echo "would remove twig staging $stale"
		else
			rm -rf -- "$stale" && echo "removed twig staging $stale"
		fi
	done < <(find "$staging" -mindepth 1 -maxdepth 1 -mmin +1440 -print0)
done
