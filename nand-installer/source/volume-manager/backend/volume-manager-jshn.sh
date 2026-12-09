_JSHN_OPS=""
_JSHN_RS=$(printf '\036')
_JSHN_US=$(printf '\037')

json_load() {
    case "$1" in
        ""|"{}"|"{ }") return 0 ;;
    esac
    eval "$(printf '%s' "$1" | /usr/libexec/volmgr-jshn load)"
}

json_get_var() {
    eval "$1=\${_JSHN_K_$2:-}"
}

json_get_vars() {
    local _k
    for _k in "$@"; do
        json_get_var "$_k" "$_k"
    done
}

json_init() { _JSHN_OPS=""; }
json_add_object() { _JSHN_OPS="${_JSHN_OPS}O${1:-}${_JSHN_RS}"; }
json_close_object() { _JSHN_OPS="${_JSHN_OPS}E${_JSHN_RS}"; }
json_add_string() { _JSHN_OPS="${_JSHN_OPS}S${1}${_JSHN_US}${2:-}${_JSHN_RS}"; }
json_add_int() { _JSHN_OPS="${_JSHN_OPS}I${1}${_JSHN_US}${2:-0}${_JSHN_RS}"; }
json_add_boolean() { _JSHN_OPS="${_JSHN_OPS}B${1}${_JSHN_US}${2:-0}${_JSHN_RS}"; }

json_dump() {
    printf '%s' "$_JSHN_OPS" | /usr/libexec/volmgr-jshn dump
}
