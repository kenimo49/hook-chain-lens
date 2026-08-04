#!/usr/bin/env bash
# doctor.sh — diagnostic warnings

hcl_doctor_run() {
    # $1 = cwd
    local cwd="$1"
    local records
    records="$(hcl_discover_all "$cwd")"

    local warn=0 info=0 err=0

    if [ -z "$records" ]; then
        printf '%sNo hooks to diagnose.%s\n' "$HCL_DIM" "$HCL_RESET"
        return 0
    fi

    # Collect (event, matcher) tuples for overlap detection
    declare -A event_matcher_count
    declare -A event_no_matcher_count

    while IFS="$HCL_SEP" read -r scope path plugin event matcher type command timeout extras; do
        [ -n "$event" ] || continue

        local loc="${scope}"
        [ "$scope" = "plugin" ] && loc="plugin:${plugin}"

        # W6: unknown event name (typo suspect)
        if ! hcl_event_is_known "$event"; then
            printf '%s✗ [W6] unknown event%s "%s"\n' "$HCL_RED" "$HCL_RESET" "$event"
            printf '     from: %s (%s)\n' "$loc" "$path"
            printf '     hint: check spelling; see \`hook-chain-lens events\` for full list\n\n'
            err=$((err + 1))
            continue
        fi

        # W7: matcher used on event that does not support matcher
        if [ -n "$matcher" ] && ! hcl_event_supports_matcher "$event"; then
            printf '%s⚠ [W7] dead matcher%s on "%s" (event does not accept matcher)\n' \
                "$HCL_YELLOW" "$HCL_RESET" "$event"
            printf '     matcher: "%s" — will be ignored\n' "$matcher"
            printf '     from: %s (%s)\n\n' "$loc" "$path"
            warn=$((warn + 1))
        fi

        # W1: empty matcher on matcher-supporting event → fires on every trigger
        if [ -z "$matcher" ] && hcl_event_supports_matcher "$event"; then
            event_no_matcher_count[$event]=$((${event_no_matcher_count[$event]:-0} + 1))
        fi

        # Count matcher occurrences per event for W2
        if [ -n "$matcher" ]; then
            local k="${event}|${matcher}"
            event_matcher_count[$k]=$((${event_matcher_count[$k]:-0} + 1))
        fi

        # W3: command file does not exist
        # Expand ${CLAUDE_PLUGIN_ROOT} if this is a plugin hook
        if [ "$type" = "command" ]; then
            local resolved
            resolved="$(hcl_resolve_command_path "$command" "$path" "$scope")"
            if [ -n "$resolved" ] && [ ! -f "$resolved" ]; then
                printf '%s✗ [W3] command file not found%s\n' "$HCL_RED" "$HCL_RESET"
                printf '     event:   %s\n' "$event"
                printf '     command: %s\n' "$command"
                printf '     looked:  %s\n' "$resolved"
                printf '     from:    %s (%s)\n\n' "$loc" "$path"
                err=$((err + 1))
            elif [ -n "$resolved" ] && [ ! -x "$resolved" ] && [ ! -r "$resolved" ]; then
                printf '%s⚠ [W4] command file not executable%s: %s\n' \
                    "$HCL_YELLOW" "$HCL_RESET" "$resolved"
                warn=$((warn + 1))
            fi
        fi

        # W5: timeout outside sensible range
        if [ "$timeout" -lt 1 ] 2>/dev/null; then
            printf '%s⚠ [W5] timeout too low%s: %ss on %s (%s)\n\n' \
                "$HCL_YELLOW" "$HCL_RESET" "$timeout" "$event" "$loc"
            warn=$((warn + 1))
        elif [ "$timeout" -gt 300 ] 2>/dev/null; then
            printf '%sℹ [I1] timeout very high%s: %ss on %s (%s)\n\n' \
                "$HCL_CYAN" "$HCL_RESET" "$timeout" "$event" "$loc"
            info=$((info + 1))
        fi
    done <<< "$records"

    # W1 summary: empty-matcher counts
    local ev
    for ev in "${!event_no_matcher_count[@]}"; do
        local n="${event_no_matcher_count[$ev]}"
        if [ "$n" -ge 2 ]; then
            printf '%s⚠ [W1] "%s" has %d handlers with empty matcher%s\n' \
                "$HCL_YELLOW" "$ev" "$n" "$HCL_RESET"
            printf '     all fire on every %s trigger (order-preserved). Confirm this is intended.\n\n' "$ev"
            warn=$((warn + 1))
        fi
    done

    # W2: duplicate matcher on same event
    local k
    for k in "${!event_matcher_count[@]}"; do
        local n="${event_matcher_count[$k]}"
        if [ "$n" -ge 2 ]; then
            local ev_="${k%%|*}"
            local matcher_="${k#*|}"
            printf '%s⚠ [W2] "%s" has %d handlers sharing matcher%s "%s"\n' \
                "$HCL_YELLOW" "$ev_" "$n" "$HCL_RESET" "$matcher_"
            printf '     all fire together on match. Confirm this is intended.\n\n'
            warn=$((warn + 1))
        fi
    done

    # Summary
    if [ "$err" -eq 0 ] && [ "$warn" -eq 0 ] && [ "$info" -eq 0 ]; then
        printf '%s✓ No issues found.%s\n' "$HCL_GREEN" "$HCL_RESET"
    else
        printf '%s%d error(s), %d warning(s), %d info%s\n' \
            "$HCL_BOLD" "$err" "$warn" "$info" "$HCL_RESET"
    fi

    [ "$err" -eq 0 ]
}

hcl_resolve_command_path() {
    # Try to extract a file path from a command string and resolve it.
    # $1 = raw command, $2 = source path (of hooks.json), $3 = scope
    local command="$1" src_path="$2" scope="$3"

    # Extract the first quoted or bare argument that looks like a file path.
    # Handles: bash "path/to/script.sh"  OR  python3 script.py  OR  /abs/path
    local candidate=""
    if [[ "$command" =~ \"([^\"]+)\" ]]; then
        candidate="${BASH_REMATCH[1]}"
    elif [[ "$command" =~ ^([^[:space:]]+)[[:space:]]+([^[:space:]]+) ]]; then
        # `bash script.sh` → second token
        local first="${BASH_REMATCH[1]}"
        local second="${BASH_REMATCH[2]}"
        case "$first" in
            bash|sh|zsh|python|python3|node|deno|ruby|perl)
                candidate="$second"
                ;;
            *)
                # first token itself might be the script
                [[ "$first" == /* || "$first" == ./* || "$first" == ~* ]] && candidate="$first"
                ;;
        esac
    else
        [[ "$command" == /* || "$command" == ./* || "$command" == ~* ]] && candidate="$command"
    fi

    [ -z "$candidate" ] && return 0

    # Expand ${CLAUDE_PLUGIN_ROOT} for plugin hooks
    if [ "$scope" = "plugin" ]; then
        local plugin_root
        plugin_root="$(dirname "$(dirname "$src_path")")"
        candidate="${candidate//\$\{CLAUDE_PLUGIN_ROOT\}/$plugin_root}"
        candidate="${candidate//\$CLAUDE_PLUGIN_ROOT/$plugin_root}"
    fi
    # Expand $HOME / ~
    candidate="${candidate/#\~/$HOME}"

    printf '%s' "$candidate"
}
