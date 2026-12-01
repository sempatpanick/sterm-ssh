# Source this file from an interactive Bash session.
if [[ $- == *i* ]] && ! declare -F __sterm_report_prompt >/dev/null; then
    __sterm_report_prompt() {
        local last_status=$?
        printf '\033]133;D;%s\007\033]133;A\007' "$last_status"
        return "$last_status"
    }

    if [[ $(declare -p PROMPT_COMMAND 2>/dev/null) == "declare -a "* ]]; then
        PROMPT_COMMAND=(__sterm_report_prompt "${PROMPT_COMMAND[@]}")
    else
        PROMPT_COMMAND="__sterm_report_prompt${PROMPT_COMMAND:+; $PROMPT_COMMAND}"
    fi
    # Bash 4.4+ expands PS0 immediately before running a command.
    if (( BASH_VERSINFO[0] > 4 || BASH_VERSINFO[0] == 4 && BASH_VERSINFO[1] >= 4 )); then
        PS0="${PS0-}"$'\033]133;C\007'
    fi
fi
