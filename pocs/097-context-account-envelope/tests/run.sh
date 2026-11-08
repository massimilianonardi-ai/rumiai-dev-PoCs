#!/bin/sh
set -eu

poc_dir=$(CDPATH= cd "$(dirname "$0")/.." && pwd)
. "$poc_dir/context-state.sh"

: "${TMPDIR:?set TMPDIR to an authorized disposable directory}"
case "$TMPDIR" in
    /m/src/git/chatgpt/*) ;;
    *) printf '%s\n' 'TMPDIR must stay under /m/src/git/chatgpt' >&2; exit 90 ;;
esac
test_root=$TMPDIR/context-account-envelope.$$
mkdir -p "$test_root/root/state"
chmod 755 "$test_root/root/state"
trap 'rm -rf "$test_root"' 0
trap 'exit 1' HUP INT TERM

uid=$(poc_context_uid)
record=v1:$uid:work:alice:en_US

if poc_context_store_read "$test_root/root" >/dev/null 2>&1; then exit 1; else status=$?; fi
[ "$status" -eq 5 ]
[ ! -e "$test_root/root/state/$uid" ]
poc_context_store_clear "$test_root/root"
[ ! -e "$test_root/root/state/$uid" ]

poc_context_store_write "$test_root/root" "$record"
read_record=$(poc_context_store_read "$test_root/root")
[ "$read_record" = "$record" ]
poc_context_parse "$uid" "$read_record"
[ "$POC_CONTEXT_UID" = "$uid" ]
[ "$POC_CONTEXT_SYSTEM" = work ]
[ "$POC_CONTEXT_USER" = alice ]
[ "$POC_CONTEXT_LOCALE" = en_US ]

account_dir=$test_root/root/state/$uid
file=$account_dir/context-defaults
[ "$(ls -ldn "$account_dir" | awk '{print $1":"$3}')" = "drwx------:$uid" ]
[ "$(ls -ldn "$file" | awk '{print $1":"$3}')" = "-rw-------:$uid" ]

child_record=$(POC_CONTEXT_ENVELOPE=$record sh -c '
    . "$1"
    uid=$(poc_context_uid)
    poc_context_parse "$uid" "$POC_CONTEXT_ENVELOPE"
    printf "%s:%s:%s:%s\n" "$POC_CONTEXT_UID" "$POC_CONTEXT_SYSTEM" "$POC_CONTEXT_USER" "$POC_CONTEXT_LOCALE"
' sh "$poc_dir/context-state.sh")
[ "$child_record" = "$uid:work:alice:en_US" ]

if poc_context_parse "$uid" "v2:$uid:work:alice:en_US"; then exit 1; fi
if poc_context_parse "$uid" "v1:$uid:work:alice:en_US:extra"; then exit 1; fi
if poc_context_parse "$uid" "v1:$uid:work:alice"; then exit 1; fi
if poc_context_parse "$uid" "v1:$((uid + 1)):work:alice:en_US"; then exit 1; fi

marker=$test_root/executed
if poc_context_parse "$uid" "v1:$uid:\$(touch $marker):alice:en_US"; then exit 1; fi
[ ! -e "$marker" ]

unrelated=$account_dir/unrelated
: > "$unrelated"
poc_context_store_clear "$test_root/root"
if poc_context_store_read "$test_root/root" >/dev/null 2>&1; then exit 1; else status=$?; fi
[ "$status" -eq 5 ]
[ -f "$unrelated" ]

poc_context_store_write "$test_root/root" "$record"
poc_context_store_write "$test_root/root" "v1:$uid:work2:bob:it_IT"
[ "$(poc_context_store_read "$test_root/root")" = "v1:$uid:work2:bob:it_IT" ]
set -- "$account_dir"/.context-write.*
[ ! -e "$1" ]

sh -c '. "$1"; poc_context_store_write "$2" "$3"' \
    sh "$poc_dir/context-state.sh" "$test_root/root" "$record" &
writer_a=$!
sh -c '. "$1"; poc_context_store_write "$2" "$3"' \
    sh "$poc_dir/context-state.sh" "$test_root/root" "v1:$uid:work2:bob:it_IT" &
writer_b=$!
wait "$writer_a"
wait "$writer_b"
concurrent_record=$(poc_context_store_read "$test_root/root")
case "$concurrent_record" in
    "$record"|"v1:$uid:work2:bob:it_IT") ;;
    *) exit 1 ;;
esac

chmod 777 "$test_root/root/state"
if poc_context_store_write "$test_root/root" "$record"; then exit 1; fi
chmod 755 "$test_root/root/state"

symlink_root=$test_root/symlink-root
mkdir -p "$symlink_root/real-state"
ln -s "$symlink_root/real-state" "$symlink_root/state"
if poc_context_store_write "$symlink_root" "$record"; then exit 1; fi

printf '%s\n' 'PASS: per-UID data store, permissions, child revalidation, malformed/UID/injection rejection, clear, replacement and symlink refusal'
