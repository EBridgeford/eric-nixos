# shellcheck shell=bash
# Global Git hook (modules/home.nix): refuses commits and pushes whose author or committer email is not the
# configured one. A `-c user.email=…` or `--author` on the command line overrides every config file, so the
# identity is checked where Git resolves it: `git var` sees the same -c settings and GIT_AUTHOR_* variables
# the commit uses.
#   git-identity-guard commit    pre-commit and pre-merge-commit
#   git-identity-guard push      pre-push (refs on stdin): every commit about to leave that no remote has yet
# Allowed: $GIT_IDENTITY_EMAIL, set by the wrapper.
set -euo pipefail
allowed=${GIT_IDENTITY_EMAIL:?}
fail() {
	echo "git-identity-guard: $1" >&2
	echo "git-identity-guard: commits here must use <$allowed>; it comes from your Git config, so drop any -c user.*, --author or GIT_AUTHOR_*/GIT_COMMITTER_* override." >&2
	exit 1
}
email_of() { # $1: an ident line "Name <email> time tz"; prints the email
	local e=${1#*<}
	echo "${e%%>*}"
}
case ${1:-} in
commit)
	for who in AUTHOR COMMITTER; do
		ident=$(git var "GIT_${who}_IDENT") || fail "Git has no ${who,,} identity"
		e=$(email_of "$ident")
		[ "$e" = "$allowed" ] || fail "the ${who,,} email would be <$e>"
	done
	;;
push)
	zero=$(git hash-object --stdin </dev/null | tr '0-9a-f' '0')
	while read -r _local_ref local_oid _remote_ref _remote_oid; do
		[ "$local_oid" = "$zero" ] && continue # a delete sends no commits
		bad=$(git log --format='%h %ae %ce' "$local_oid" --not --remotes | awk -v a="$allowed" '$2 != a || $3 != a' | head -n 5)
		[ -z "$bad" ] || fail "these commits carry another email (author, committer):
$bad"
	done
	;;
*) fail "usage: git-identity-guard commit|push" ;;
esac
