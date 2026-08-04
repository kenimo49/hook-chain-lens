#!/usr/bin/env bash
# events.sh — Claude Code hook event taxonomy
# Source: https://code.claude.com/docs/en/hooks (2026-08 spec)

# Events that support the `matcher` field.
HCL_MATCHER_EVENTS=(
    PreToolUse PostToolUse PostToolUseFailure
    PermissionRequest PermissionDenied
    SessionStart Setup SessionEnd
    Notification
    SubagentStart SubagentStop
    PreCompact PostCompact
    ConfigChange DirectoryAdded FileChanged
    StopFailure InstructionsLoaded UserPromptExpansion
    Elicitation ElicitationResult
)

# Events that do NOT accept `matcher` — using it there is a dead field.
HCL_NO_MATCHER_EVENTS=(
    UserPromptSubmit PostToolBatch Stop TeammateIdle
    TaskCreated TaskCompleted
    WorktreeCreate WorktreeRemove
    MessageDisplay CwdChanged
)

hcl_all_events() {
    printf '%s\n' "${HCL_MATCHER_EVENTS[@]}" "${HCL_NO_MATCHER_EVENTS[@]}"
}

hcl_event_supports_matcher() {
    local ev="$1" e
    for e in "${HCL_MATCHER_EVENTS[@]}"; do
        [ "$e" = "$ev" ] && return 0
    done
    return 1
}

hcl_event_is_known() {
    local ev="$1" e
    for e in "${HCL_MATCHER_EVENTS[@]}" "${HCL_NO_MATCHER_EVENTS[@]}"; do
        [ "$e" = "$ev" ] && return 0
    done
    return 1
}
