#!/bin/bash
# PreToolUse hook: the first time in a session that Claude is about to fetch the
# Claude Code or Claude API documentation with curl, wget or WebFetch, deny the
# call and name livedocs. Every later call in that session passes.
#
# - Any problem lets the call through without output: this must never break a session.
# - Only bash 3.2 (the one macOS has) is needed. mkdir and find run at most once
#   per session, when the reminder is given.
# - hooks.json starts this script only for commands that run curl or wget. That
#   filter is best effort and older Claude Code versions ignore it, so the script
#   checks the command itself.

exec 2>/dev/null
LC_ALL=C
MAX_INPUT=8192   # a longer call passes unread, to keep the check short

input=$(</dev/stdin)
case $input in
    *code.claude.com/docs*|*platform.claude.com/docs*|*platform.claude.com/llms.txt*) ;;
    *docs.claude.com*|*docs.anthropic.com*) ;;
    *) exit 0 ;;
esac
(( ${#input} <= MAX_INPUT )) || exit 0

# Set `value` to the JSON string stored under key $1. A key inside another string
# has its quotes escaped, so it cannot match.
json_string() {
    local pattern="\"$1\"[[:space:]]*:[[:space:]]*\"(([^\"\\\\]|\\\\.)*)\""
    [[ $input =~ $pattern ]] || return 1
    value=${BASH_REMATCH[1]}
    value=${value//\\\\/$'\001'}
    value=${value//\\n/$'\n'}
    value=${value//\\t/$'\t'}
    value=${value//\\/}
    value=${value//$'\001'/\\}
}

is_docs() {
    local url=${1#--url=}
    url=${url#https://}
    url=${url#http://}
    case $url in
        code.claude.com/docs|code.claude.com/docs[/?#]*) ;;
        platform.claude.com/docs|platform.claude.com/docs[/?#]*) ;;
        platform.claude.com/llms.txt|platform.claude.com/llms.txt[?#]*) ;;
        docs.claude.com|docs.claude.com[/?#]*) ;;
        docs.anthropic.com|docs.anthropic.com[/?#]*) ;;
        *) return 1 ;;
    esac
}

# The word just read is complete: it is a command name, or an argument.
end_word() {
    [[ -n $word ]] || return
    if [[ -n $at_command ]]; then
        case $word in
            [A-Za-z_]*=*|-*|[0-9]*) ;;   # assignment, or an option of a word below
            if|then|elif|else|while|until|do|'!'|'{'|'}') ;;
            time|timeout|nice|nohup|stdbuf|command|builtin|exec|env|sudo|xargs) ;;
            curl|wget|*/curl|*/wget) at_command='' fetching=1 ;;
            *) at_command='' ;;
        esac
    elif [[ -n $fetching ]] && is_docs "$word"; then
        found=1
    fi
    word=''
}

new_command() { end_word; at_command=1 fetching=''; }

# $1 is what opened it: "(" for a subshell, "$" for $(...), "`" for backticks.
open_nested() {
    end_word
    nested[depth]=$1 outer_quote[depth]=$quote outer_fetching[depth]=$fetching
    (( depth += 1 ))
    quote='' at_command=1 fetching=''
}

close_nested() {
    end_word
    (( depth -= 1 ))
    quote=${outer_quote[depth]} fetching=${outer_fetching[depth]} at_command=''
    [[ ${nested[depth]} == '(' && -z $fetching ]] && at_command=1
}

# Does shell command $1 give curl or wget a documentation address? Quoted text,
# comments, here-documents and the arguments of other commands do not count.
fetches_docs() {
    local text=$1 length=${#1} i=0 char next heredoc=''
    local word='' quote='' at_command=1 fetching='' found='' depth=0
    local -a nested outer_quote outer_fetching
    while (( i < length )); do
        char=${text:i:1} next=${text:i+1:1}
        (( i += 1 ))
        if [[ $quote == "'" ]]; then
            if [[ $char == "'" ]]; then quote=''; else word+=$char; fi
            continue
        fi
        case $char in
            \\) [[ $next == $'\n' ]] || word+=$next; (( i += 1 )); continue ;;
            '$') if [[ $next == '(' ]]; then open_nested '$'; (( i += 1 )); continue; fi ;;
            '`')
                if (( depth > 0 )) && [[ ${nested[depth-1]} == '`' ]]
                then close_nested; else open_nested '`'; fi
                continue ;;
        esac
        if [[ $quote == '"' ]]; then
            if [[ $char == '"' ]]; then quote=''; else word+=$char; fi
            continue
        fi
        case $char in
            \'|\") quote=$char ;;
            ' '|$'\t') end_word ;;
            $'\n') new_command; [[ -z $heredoc ]] || break ;;
            ';'|'&'|'|') new_command ;;
            '(') open_nested '(' ;;
            ')') if (( depth > 0 )); then close_nested; else new_command; fi ;;
            '<'|'>')
                end_word
                case ${text:i:2} in
                    '<<') (( i += 2 )) ;;
                    '<'*) [[ $char == '<' ]] && heredoc=1; (( i += 1 )) ;;
                    '&'*) (( i += 1 )) ;;
                esac ;;
            '#')
                if [[ -n $word ]]; then word+=$char; continue; fi
                while (( i < length )) && [[ ${text:i:1} != $'\n' ]]; do (( i += 1 )); done ;;
            *) word+=$char ;;
        esac
    done
    [[ -z $quote ]] && end_word
    [[ -n $found ]]
}

json_string session_id && [[ $value =~ ^[A-Za-z0-9_-]+$ ]] || exit 0
[[ -n $CLAUDE_PLUGIN_DATA ]] || exit 0
notes=$CLAUDE_PLUGIN_DATA/docs-reminder
note=$notes/$value
[[ ! -e $note ]] || exit 0

json_string tool_name || exit 0
case $value in
    Bash) json_string command && fetches_docs "$value" || exit 0 ;;
    WebFetch) json_string url && is_docs "$value" || exit 0 ;;
    *) exit 0 ;;
esac

[[ -d $notes ]] || mkdir -p "$notes" || exit 0

# The note is an empty file named after the session. With noclobber only one of
# several calls at the same time can create it; the others pass.
set -o noclobber
: > "$note" || exit 0

printf '%s\n' '{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"deny","permissionDecisionReason":"Read this documentation through livedocs first: use the skill livedocs:look-up, or the tool fetch_docs of the LiveDocs MCP server with this address. If livedocs does not work, make the same call again and it will go through; this reminder comes once per session."}}'

find "$notes" -type f -mtime +30 -exec rm -f {} + >/dev/null
exit 0
