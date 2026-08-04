#!/usr/bin/env bash
# discover.sh — enumerate hook sources and emit merged records
# Requires: bash 4+, jq
#
# Output (stdout, one record per line, US-separated, 0x1F):
#   <scope><US><scope_path><US><plugin_name><US><event><US><matcher><US><type><US><command><US><timeout><US><extras_json>
#
# We use ASCII Unit Separator (0x1F) instead of tab because bash's `read`
# collapses runs of IFS whitespace (tab included), which loses empty fields.
#
# Scopes: user | project | local | plugin
# plugin_name is "-" for non-plugin scopes.
# extras_json is compact JSON of remaining fields (if, asyncRewake, etc), "{}" if none.

set -euo pipefail

# US (Unit Separator), 0x1F. Non-whitespace so `read` preserves empty fields.
HCL_SEP=$'\x1f'

hcl_discover_settings_file() {
    # $1 = scope name (user|project|local), $2 = path
    local scope="$1" file="$2"
    [ -f "$file" ] || return 0
    jq -r --arg scope "$scope" --arg path "$file" --arg sep "$HCL_SEP" '
        (.hooks // {}) as $h |
        $h | to_entries[] as $ev |
        $ev.value[]? as $group |
        ($group.matcher // "") as $matcher |
        $group.hooks[]? as $hook |
        [
            $scope,
            $path,
            "-",
            $ev.key,
            $matcher,
            ($hook.type // "command"),
            ($hook.command // $hook.url // ""),
            (($hook.timeout // 60) | tostring),
            ($hook | del(.type, .command, .url, .timeout) | tojson)
        ] | join($sep)
    ' "$file" 2>/dev/null || true
}

hcl_enabled_plugins() {
    # Emits one plugin per line: <plugin_key><US><installPath>
    # Enabled iff installed_plugins.json lists it AND settings.json.enabledPlugins[key] == true
    local settings="${HCL_USER_SETTINGS:-$HOME/.claude/settings.json}"
    local installed="${HCL_INSTALLED:-$HOME/.claude/plugins/installed_plugins.json}"
    [ -f "$installed" ] || return 0

    local enabled_json="{}"
    if [ -f "$settings" ]; then
        enabled_json="$(jq -c '.enabledPlugins // {}' "$settings" 2>/dev/null || echo "{}")"
    fi

    jq -r --argjson enabled "$enabled_json" --arg sep "$HCL_SEP" '
        (.plugins // {}) | to_entries[]
        | select($enabled[.key] == true)
        | .value[0] as $entry
        | [ .key, $entry.installPath ] | join($sep)
    ' "$installed" 2>/dev/null || true
}

hcl_discover_plugin() {
    # $1 = plugin key (e.g. "compact-ops@compact-ops-local")
    # $2 = install path
    local key="$1" install_path="$2"
    local hooks_file="$install_path/hooks/hooks.json"
    [ -f "$hooks_file" ] || return 0
    local plugin_name="${key%@*}"

    jq -r --arg scope "plugin" --arg path "$hooks_file" --arg name "$plugin_name" --arg sep "$HCL_SEP" '
        (.hooks // {}) as $h |
        $h | to_entries[] as $ev |
        $ev.value[]? as $group |
        ($group.matcher // "") as $matcher |
        $group.hooks[]? as $hook |
        [
            $scope,
            $path,
            $name,
            $ev.key,
            $matcher,
            ($hook.type // "command"),
            ($hook.command // $hook.url // ""),
            (($hook.timeout // 60) | tostring),
            ($hook | del(.type, .command, .url, .timeout) | tojson)
        ] | join($sep)
    ' "$hooks_file" 2>/dev/null || true
}

hcl_discover_all() {
    # $1 = cwd (default: PWD)
    local cwd="${1:-$PWD}"
    local user_settings="${HCL_USER_SETTINGS:-$HOME/.claude/settings.json}"

    hcl_discover_settings_file "user" "$user_settings"
    hcl_discover_settings_file "project" "$cwd/.claude/settings.json"
    hcl_discover_settings_file "local" "$cwd/.claude/settings.local.json"

    while IFS="$HCL_SEP" read -r key path; do
        [ -n "$key" ] || continue
        hcl_discover_plugin "$key" "$path"
    done < <(hcl_enabled_plugins)
}
