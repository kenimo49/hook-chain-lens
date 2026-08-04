#!/usr/bin/env bash
# list.sh — render merged hook chain, grouped by event

hcl_list_render() {
    # $1 = cwd, $2 = filter_event (optional, empty = all), $3 = format (text|json)
    local cwd="$1" filter="${2:-}" fmt="${3:-text}"
    local records
    # Stable-sort by event column so all handlers for one event render together,
    # while preserving discovery order (scope precedence) within each event.
    records="$(hcl_discover_all "$cwd" | sort -t "$HCL_SEP" -k4,4 -s)"

    if [ "$fmt" = "json" ]; then
        hcl_list_render_json "$records" "$filter"
        return
    fi

    hcl_list_render_text "$records" "$filter" "$cwd"
}

hcl_list_render_text() {
    local records="$1" filter="$2" cwd="$3"

    if [ -z "$records" ]; then
        printf '%sNo hooks configured in this environment.%s\n' "$HCL_DIM" "$HCL_RESET"
        printf '  cwd:  %s\n' "$cwd"
        printf '  user: %s\n' "${HCL_USER_SETTINGS:-$HOME/.claude/settings.json}"
        return
    fi

    local current_event=""
    local counter=0
    while IFS="$HCL_SEP" read -r scope path plugin event matcher type command timeout extras; do
        [ -n "$event" ] || continue
        if [ -n "$filter" ] && [ "$event" != "$filter" ]; then
            continue
        fi

        if [ "$event" != "$current_event" ]; then
            [ -n "$current_event" ] && printf '\n'
            printf '%s%s%s:\n' "$HCL_BOLD" "$event" "$HCL_RESET"
            current_event="$event"
            counter=0
        fi

        counter=$((counter + 1))
        local source_label
        case "$scope" in
            plugin)  source_label="${HCL_CYAN}[plugin:${plugin}]${HCL_RESET}" ;;
            user)    source_label="${HCL_BLUE}[user]${HCL_RESET}" ;;
            project) source_label="${HCL_BLUE}[project]${HCL_RESET}" ;;
            local)   source_label="${HCL_BLUE}[local]${HCL_RESET}" ;;
            *)       source_label="[$scope]" ;;
        esac

        printf '  %d. %s\n' "$counter" "$source_label"
        printf '     %stype:%s    %s\n' "$HCL_DIM" "$HCL_RESET" "$type"
        printf '     %scommand:%s %s\n' "$HCL_DIM" "$HCL_RESET" "$command"
        if [ -n "$matcher" ]; then
            printf '     %smatcher:%s %s\n' "$HCL_DIM" "$HCL_RESET" "$matcher"
        else
            printf '     %smatcher:%s %s(none — fires on every %s)%s\n' \
                "$HCL_DIM" "$HCL_RESET" "$HCL_DIM" "$event" "$HCL_RESET"
        fi
        printf '     %stimeout:%s %ss\n' "$HCL_DIM" "$HCL_RESET" "$timeout"
        # Show extras if any interesting fields remain
        if [ -n "$extras" ] && [ "$extras" != "{}" ]; then
            local extras_pretty
            extras_pretty="$(printf '%s' "$extras" | jq -c '.' 2>/dev/null || echo "$extras")"
            printf '     %sextras:%s  %s\n' "$HCL_DIM" "$HCL_RESET" "$extras_pretty"
        fi
        printf '     %sfrom:%s    %s\n' "$HCL_DIM" "$HCL_RESET" "$path"
    done <<< "$records"

    printf '\n'
}

hcl_list_render_json() {
    local records="$1" filter="$2"
    # Build JSON array from records; filter by event if given.
    # Fields are US-separated; use jq for safe escaping.
    printf '%s\n' "$records" | jq -R --arg sep "$HCL_SEP" --arg filter "$filter" -s '
        split("\n")
        | map(select(length > 0))
        | map(split($sep))
        | map(select(length >= 9))
        | map({
            scope: .[0], path: .[1], plugin: .[2], event: .[3],
            matcher: .[4], type: .[5], command: .[6],
            timeout: (.[7] | tonumber? // .[7]),
            extras: (.[8] | fromjson? // .[8])
          })
        | if $filter != "" then map(select(.event == $filter)) else . end
    '
}
