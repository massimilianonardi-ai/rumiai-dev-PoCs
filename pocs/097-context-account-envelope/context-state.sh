# Experimental POSIX sh routines for PoC 097. Source; do not execute directly.

poc_context_uid()
{
    _poc_uid=$(id -u 2>/dev/null) || return 1
    case "$_poc_uid" in
        ''|*[!0-9]*) return 1 ;;
    esac
    printf '%s\n' "$_poc_uid"
}

poc_context_identifier()
{
    case "$1" in
        ''|[!A-Za-z0-9]*|*[!A-Za-z0-9_.-]*) return 1 ;;
    esac
}

poc_context_parse()
{
    _poc_expected_uid=$1
    _poc_record=$2
    case "$_poc_expected_uid" in
        ''|*[!0-9]*) return 2 ;;
    esac

    _poc_version=${_poc_record%%:*}
    case "$_poc_record" in
        *:*) _poc_rest=${_poc_record#*:} ;;
        *) return 2 ;;
    esac
    _poc_uid=${_poc_rest%%:*}
    case "$_poc_rest" in
        *:*) _poc_rest=${_poc_rest#*:} ;;
        *) return 2 ;;
    esac
    _poc_system=${_poc_rest%%:*}
    case "$_poc_rest" in
        *:*) _poc_rest=${_poc_rest#*:} ;;
        *) return 2 ;;
    esac
    _poc_user=${_poc_rest%%:*}
    case "$_poc_rest" in
        *:*) _poc_locale=${_poc_rest#*:} ;;
        *) return 2 ;;
    esac

    case "$_poc_locale" in
        ''|*:* ) return 2 ;;
    esac
    [ "$_poc_version" = v1 ] || return 3
    case "$_poc_uid" in
        ''|*[!0-9]*) return 2 ;;
    esac
    [ "$_poc_uid" = "$_poc_expected_uid" ] || return 4
    poc_context_identifier "$_poc_system" || return 2
    poc_context_identifier "$_poc_user" || return 2
    poc_context_identifier "$_poc_locale" || return 2

    POC_CONTEXT_UID=$_poc_uid
    POC_CONTEXT_SYSTEM=$_poc_system
    POC_CONTEXT_USER=$_poc_user
    POC_CONTEXT_LOCALE=$_poc_locale
}

poc_context_mode_owner()
{
    _poc_path=$1
    _poc_expected_mode=$2
    _poc_expected_owner=$3
    _poc_ls=$(ls -ldn "$_poc_path" 2>/dev/null) || return 1
    _poc_mode=$(printf '%s\n' "$_poc_ls" | awk 'NR == 1 { print $1 }')
    _poc_owner=$(printf '%s\n' "$_poc_ls" | awk 'NR == 1 { print $3 }')
    [ "$_poc_mode" = "$_poc_expected_mode" ] || return 1
    [ "$_poc_owner" = "$_poc_expected_owner" ]
}

poc_context_state_root_safe()
{
    _poc_state=$1
    _poc_uid=$2
    _poc_ls=$(ls -ldn "$_poc_state" 2>/dev/null) || return 1
    _poc_mode=$(printf '%s\n' "$_poc_ls" | awk 'NR == 1 { print $1 }')
    _poc_owner=$(printf '%s\n' "$_poc_ls" | awk 'NR == 1 { print $3 }')
    case "$_poc_owner" in
        0|"$_poc_uid") ;;
        *) return 1 ;;
    esac
    printf '%s\n' "$_poc_mode" | awk '
        NR == 1 && substr($0, 6, 1) != "w" && substr($0, 9, 1) != "w" { ok = 1 }
        END { if (!ok) exit 1 }
    '
}

poc_context_account_dir()
{
    _poc_root=$1
    _poc_uid=$2
    _poc_create=$3
    [ -n "$_poc_root" ] || return 1
    [ -d "$_poc_root" ] && [ ! -L "$_poc_root" ] || return 1
    _poc_state=$_poc_root/state
    [ -d "$_poc_state" ] && [ ! -L "$_poc_state" ] || return 1
    poc_context_state_root_safe "$_poc_state" "$_poc_uid" || return 1
    _poc_account=$_poc_state/$_poc_uid
    [ ! -L "$_poc_account" ] || return 1
    if [ ! -e "$_poc_account" ]; then
        [ "$_poc_create" = create ] || return 5
        (umask 077; mkdir -m 700 "$_poc_account") 2>/dev/null || return 1
    fi
    [ -d "$_poc_account" ] && [ ! -L "$_poc_account" ] || return 1
    poc_context_mode_owner "$_poc_account" drwx------ "$_poc_uid" || return 1
    printf '%s\n' "$_poc_account"
}

poc_context_store_write()
{
    _poc_root=$1
    _poc_record=$2
    _poc_uid=$(poc_context_uid) || return 1
    poc_context_parse "$_poc_uid" "$_poc_record" || return 1
    _poc_account=$(poc_context_account_dir "$_poc_root" "$_poc_uid" create) || return 1
    _poc_file=$_poc_account/context-defaults
    if [ -e "$_poc_file" ] || [ -L "$_poc_file" ]; then
        [ -f "$_poc_file" ] && [ ! -L "$_poc_file" ] || return 1
        poc_context_mode_owner "$_poc_file" -rw------- "$_poc_uid" || return 1
    fi
    _poc_temp_dir=
    _poc_counter=0
    while [ "$_poc_counter" -lt 100 ]; do
        _poc_candidate=$_poc_account/.context-write.$$.$_poc_counter
        if (umask 077; mkdir -m 700 "$_poc_candidate") 2>/dev/null; then
            _poc_temp_dir=$_poc_candidate
            break
        fi
        _poc_counter=$((_poc_counter + 1))
    done
    [ -n "$_poc_temp_dir" ] || return 1
    _poc_temp=$_poc_temp_dir/record
    (umask 077; set -C; printf '%s\n' "$_poc_record" > "$_poc_temp") 2>/dev/null || {
        rm -f "$_poc_temp"
        rmdir "$_poc_temp_dir"
        return 1
    }
    chmod 600 "$_poc_temp" || { rm -f "$_poc_temp"; rmdir "$_poc_temp_dir"; return 1; }
    poc_context_mode_owner "$_poc_temp" -rw------- "$_poc_uid" || { rm -f "$_poc_temp"; rmdir "$_poc_temp_dir"; return 1; }
    mv -f "$_poc_temp" "$_poc_file" || { rm -f "$_poc_temp"; rmdir "$_poc_temp_dir"; return 1; }
    rmdir "$_poc_temp_dir"
}

poc_context_store_read()
{
    _poc_root=$1
    _poc_uid=$(poc_context_uid) || return 1
    _poc_account=$(poc_context_account_dir "$_poc_root" "$_poc_uid" existing) || return $?
    _poc_file=$_poc_account/context-defaults
    [ ! -L "$_poc_file" ] || return 1
    [ -e "$_poc_file" ] || return 5
    [ -f "$_poc_file" ] && [ ! -L "$_poc_file" ] || return 1
    poc_context_mode_owner "$_poc_file" -rw------- "$_poc_uid" || return 1
    _poc_lines=$(awk 'END { print NR }' "$_poc_file") || return 1
    [ "$_poc_lines" = 1 ] || return 1
    IFS= read -r _poc_record < "$_poc_file" || [ -n "$_poc_record" ] || return 1
    poc_context_parse "$_poc_uid" "$_poc_record" || return 1
    printf '%s\n' "$_poc_record"
}

poc_context_store_clear()
{
    _poc_root=$1
    _poc_uid=$(poc_context_uid) || return 1
    _poc_account=$(poc_context_account_dir "$_poc_root" "$_poc_uid" existing) || {
        _poc_status=$?
        [ "$_poc_status" -eq 5 ] && return 0
        return "$_poc_status"
    }
    _poc_file=$_poc_account/context-defaults
    [ ! -L "$_poc_file" ] || return 1
    [ -e "$_poc_file" ] || return 0
    [ -f "$_poc_file" ] && [ ! -L "$_poc_file" ] || return 1
    poc_context_mode_owner "$_poc_file" -rw------- "$_poc_uid" || return 1
    rm -f "$_poc_file"
}
