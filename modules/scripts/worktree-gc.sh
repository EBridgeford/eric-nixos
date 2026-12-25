# shellcheck shell=bash
# Removes agent worktrees that are finished: no tracked changes and no untracked files (ignored ones such as
# target/ go with the worktree), HEAD already on the repository's default branch (or every commit of it
# patch-equivalent to one there), nothing touched for WORKTREE_GC_IDLE_DAYS days, and no process working in it.
# Everything else is listed with the reason it stays. Branches are kept: `git worktree remove` never deletes one.
# WORKTREE_GC_DRY_RUN=1 lists what it would remove and removes nothing.
set -u
idle_days=${WORKTREE_GC_IDLE_DAYS:-3}
dry_run=${WORKTREE_GC_DRY_RUN:-}
IFS=: read -r -a roots <<<"${WORKTREE_GC_ROOTS:-$HOME/.nosnap/worktrees}"
now=$(date +%s)

# Directories some process has as its working directory.
busy=$(for p in /proc/[0-9]*; do readlink "$p/cwd" 2>/dev/null; done | sort -u)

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

declare -A repos=()
for root in "${roots[@]}"; do
	[ -d "$root" ] || continue
	while IFS= read -r -d '' gitfile; do
		d=$(dirname "$gitfile")
		common=$(git -C "$d" rev-parse --path-format=absolute --git-common-dir 2>/dev/null) || {
			echo "keep $d: not a git worktree"
			continue
		}
		repo=$(dirname "$common")
		[ "$(git -C "$d" rev-parse --show-toplevel)" = "$d" ] || continue
		if grep -qxF -- "$d" <<<"$busy" || grep -q -- "^$d/" <<<"$busy"; then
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
		if ! git -C "$repo" merge-base --is-ancestor "$head" "$base" && git -C "$repo" cherry "$base" "$head" | grep -q '^+'; then
			echo "keep $d: commits not on $base"
			continue
		fi
		newest=$(find "$d" \( -path "$d/.git" -o -path "$d/target" \) -prune -o -type f -printf '%T@\n' 2>/dev/null | sort -n | tail -n 1)
		newest=${newest%.*}
		if [ -n "$newest" ] && [ $((now - newest)) -lt $((idle_days * 86400)) ]; then
			echo "keep $d: used in the last $idle_days days"
			continue
		fi
		if [ -n "$dry_run" ]; then
			echo "would remove $d (repository $repo, merged into $base)"
			continue
		fi
		if git -C "$common" worktree remove "$d"; then
			echo "removed $d (repository $repo, merged into $base)"
			repos[$repo]=1
		else
			echo "keep $d: git worktree remove failed"
		fi
	done < <(find "$root" -mindepth 1 -maxdepth 3 -name .git -type f -print0)
done
for repo in "${!repos[@]}"; do git -C "$repo" worktree prune; done
