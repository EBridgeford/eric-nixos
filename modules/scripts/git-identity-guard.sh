# shellcheck shell=bash
# Global Git hook (modules/home.nix): keeps the personal and work GitHub accounts apart. A repository whose main
# checkout is under $GIT_WORK_ROOT is work, any other is personal (linked worktrees follow their main checkout).
# The work email is in the file $GIT_WORK_IDENTITY; without it, work commits and pushes are refused.
#   git-identity-guard commit    pre-commit and pre-merge-commit: the author and committer email must be that
#                                identity's. `git var` resolves them exactly as the commit will, including
#                                -c user.email=…, --author and GIT_AUTHOR_*/GIT_COMMITTER_* overrides.
#   git-identity-guard push      pre-push (remote and URL as arguments, refs on stdin): a GitHub URL must go
#                                through that identity's SSH host, and every commit no remote has yet must carry
#                                that identity's email as author and committer.
set -euo pipefail

common=$(git rev-parse --path-format=absolute --git-common-dir)
common=$(realpath -- "$common")
case $common/ in
"$(realpath -m -- "$GIT_WORK_ROOT")"/*)
	which=work email=$(git config --file "$GIT_WORK_IDENTITY" user.email || true) host=$GIT_WORK_HOST other=$GIT_PERSONAL_HOST
	;;
*)
	which=personal email=$GIT_PERSONAL_EMAIL host=$GIT_PERSONAL_HOST other=$GIT_WORK_HOST
	;;
esac

fail() {
	echo "git-identity-guard: $1" >&2
	echo "git-identity-guard: this is a $which repository: commits use <$email> and GitHub is reached through the SSH host $host. Both come from your Git config, so drop any -c user.*, --author or GIT_AUTHOR_*/GIT_COMMITTER_* override." >&2
	exit 1
}
[ -n "$email" ] || fail "no user.email in $GIT_WORK_IDENTITY"
email_of() { # $1: an ident line "Name <email> time tz"; prints the email
	local e=${1#*<}
	echo "${e%%>*}"
}

case ${1:-} in
commit)
	for who in AUTHOR COMMITTER; do
		ident=$(git var "GIT_${who}_IDENT") || fail "Git has no ${who,,} identity"
		e=$(email_of "$ident")
		[ "$e" = "$email" ] || fail "the ${who,,} email would be <$e>"
	done
	;;
push)
	url=${3:-}
	# The URL as Git will use it (after url.*.insteadOf). Only GitHub is checked; other hosts pass.
	case $url in
	*"git@$other:"* | *"ssh://git@$other/"* | "$other:"*)
		[ "$other" = "$host" ] || fail "the push goes through $other, the other account's SSH host ($url)"
		;;
	https://github.com/* | http://github.com/*)
		fail "an HTTPS GitHub push would use whichever gh account is active ($url)"
		;;
	esac
	zero=$(git hash-object --stdin </dev/null | tr '0-9a-f' '0')
	while read -r _local_ref local_oid _remote_ref _remote_oid; do
		[ "$local_oid" = "$zero" ] && continue # a delete sends no commits
		bad=$(git log --format='%h %ae %ce' "$local_oid" --not --remotes | awk -v a="$email" '$2 != a || $3 != a' | head -n 5)
		[ -z "$bad" ] || fail "these commits carry another email (author, committer):
$bad"
	done
	;;
*) fail "usage: git-identity-guard commit|push" ;;
esac
