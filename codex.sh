#!/bin/bash

# Get script directory
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Global configuration file for persistent settings
GLOBAL_CONFIG_PATH="${SCRIPT_DIR}/.env"

# Resolve configuration from persistent config (.env) if set
if [ -f "$GLOBAL_CONFIG_PATH" ]; then
    SAVED_HOME=$(grep -E '^CODEX_HOME=' "$GLOBAL_CONFIG_PATH" | cut -d'=' -f2- | tr -d '"'\')
    if [ -n "$SAVED_HOME" ]; then
        CODEX_HOME="$SAVED_HOME"
    fi
    SAVED_SRC_HOME=$(grep -E '^SRC_CODEX_HOME=' "$GLOBAL_CONFIG_PATH" | cut -d'=' -f2- | tr -d '"'\')
    if [ -n "$SAVED_SRC_HOME" ]; then
        SRC_CODEX_HOME="$SAVED_SRC_HOME"
    fi
    SAVED_EXEC_PATH=$(grep -E '^CODEX_EXECUTABLE_PATH=' "$GLOBAL_CONFIG_PATH" | cut -d'=' -f2- | tr -d '"'\')
    if [ -n "$SAVED_EXEC_PATH" ]; then
        CODEX_EXECUTABLE_PATH="$SAVED_EXEC_PATH"
    fi
fi

CODEX_HOME="${CODEX_HOME:-$HOME/.codex-v2}"
SRC_CODEX_HOME="${SRC_CODEX_HOME:-$CODEX_HOME}"
CODEX_EXECUTABLE_PATH="${CODEX_EXECUTABLE_PATH:-/Applications/Codex-v2.app/Contents/MacOS/Codex}"
CURRENT_USER=""
PREVIOUS_USER=""
COMMAND=""
COMMAND_ARGS=()

show_help() {
    cat << 'EOF'
Codex Multi-User Launcher Script (macOS Specific)

Usage:
  ./codex.sh [options] [command] [args]

Global Options:
  --codex-home <dir>       Path to CODEX_HOME directory (default: ~/.codex-v2)
  --codex_home <dir>       Alias for --codex-home
  --set-codex-home <dir>   Permanently set default CODEX_HOME directory
  --set-codex_home <dir>   Alias for --set-codex-home
  -u, --current-user <id>  Target user identifier (e.g. 1, 2, user-1)
  --user <id>              Alias for --current-user
  -w, --workspace <path>   Workspace directory to open with Codex (used with start or switch-and-start)
  -p, --previous-user <id> Previous user identifier to backup current session to (used with launch)
  -h, --help               Show this help message

Commands:
  save-creds               Save the active auth.json as the current user's backup credentials.
  launch                   Backup (optional) and restore credentials, then start Codex.
  start                    Directly start Codex with options (e.g. specify user and workspace).
  switch <user>            Switch session to the target user (if not already active) but do not start Codex.
  switch-and-start <user>  Switch session to the target user (if not already active) and start Codex.
  transfer-and-launch <id> Copy credentials from SRC_CODEX_HOME to CODEX_HOME and run CODEX_EXECUTABLE_PATH.

Examples:
  1. Switch to user 1 without starting Codex:
     ./codex.sh switch 1

  2. Switch to user 2 without starting Codex:
     ./codex.sh switch 2

  3. Start Codex under user 1 inside a specific workspace:
     ./codex.sh start -u 1 -w dummy_workspace
     ./codex.sh start --user 1 --workspace dummy

  4. Save current session credentials for user 1:
     ./codex.sh --current-user 1 save-creds

  5. Switch to user 1 and start Codex inside a workspace:
     ./codex.sh switch-and-start user-1 -w dummy_workspace

  6. Permanently set the default CODEX_HOME directory:
     ./codex.sh --set-codex-home /path/to/custom_codex_home

Notes:
  - If the active session is already aligned with the target user (matching account_id),
    no copying takes place, preventing token refresh collisions.
  - User identifiers are normalized (e.g., '1', 'user-1', 'user1' are all mapped to 'user1').
EOF
}

# Normalize user identifiers to user<N> or lowercased alphanumeric string
normalize_user() {
    local input="$1"
    if [ -z "$input" ]; then
        echo ""
        return
    fi
    local clean
    clean=$(echo "$input" | tr -d ' _-')
    clean=$(echo "$clean" | sed -E 's/^(user|u)//i')
    if [[ "$clean" =~ ^[0-9]+$ ]]; then
        echo "user${clean}"
    else
        echo "user${clean}"
    fi
}

python_helper() {
    python3 - "$@" << 'EOF'
import sys
import os
import json

def get_account_id(filepath):
    if not os.path.exists(filepath):
        return ""
    try:
        with open(filepath, 'r') as f:
            data = json.load(f)
            tokens = data.get('tokens')
            if isinstance(tokens, dict):
                return tokens.get('account_id', '')
            return data.get('account_id', '')
    except Exception:
        return ""

def get_mapped_user(config_path, account_id):
    if not os.path.exists(config_path):
        return ""
    try:
        with open(config_path, 'r') as f:
            data = json.load(f)
            return data.get('accounts', {}).get(account_id, '')
    except Exception:
        return ""

def save_mapping(config_path, account_id, user_name):
    data = {}
    if os.path.exists(config_path):
        try:
            with open(config_path, 'r') as f:
                data = json.load(f)
        except Exception:
            pass
    if 'accounts' not in data:
        data['accounts'] = {}
    data['accounts'][account_id] = user_name
    try:
        os.makedirs(os.path.dirname(config_path), exist_ok=True)
        with open(config_path, 'w') as f:
            json.dump(data, f, indent=2)
    except Exception as e:
        print(f"Error saving config: {e}", file=sys.stderr)

if len(sys.argv) < 2:
    sys.exit(1)

mode = sys.argv[1]
if mode == "get_account_id":
    if len(sys.argv) > 2:
        print(get_account_id(sys.argv[2]))
elif mode == "get_mapped_user":
    if len(sys.argv) > 3:
        print(get_mapped_user(sys.argv[2], sys.argv[3]))
elif mode == "save_mapping":
    if len(sys.argv) > 4:
        save_mapping(sys.argv[2], sys.argv[3], sys.argv[4])
EOF
}

# Parse command line options
while [[ $# -gt 0 ]]; do
    case "$1" in
        -h|--help)
            show_help
            exit 0
            ;;
        --codex-home|--codex_home)
            CODEX_HOME="$2"
            shift 2
            ;;
        --set-codex-home|--set-codex_home)
            target_dir="$2"
            if [ -z "$target_dir" ]; then
                echo "Error: Directory path is required for --set-codex-home."
                exit 1
            fi
            abs_dir=$(python3 -c "import os; print(os.path.abspath(os.path.expanduser('$target_dir')))")
            
            # Write or update CODEX_HOME in the .env file
            if [ -f "$GLOBAL_CONFIG_PATH" ]; then
                grep -v '^CODEX_HOME=' "$GLOBAL_CONFIG_PATH" > "${GLOBAL_CONFIG_PATH}.tmp" 2>/dev/null || true
                mv "${GLOBAL_CONFIG_PATH}.tmp" "$GLOBAL_CONFIG_PATH"
            fi
            echo "CODEX_HOME=\"$abs_dir\"" >> "$GLOBAL_CONFIG_PATH"
            
            echo "Permanently set CODEX_HOME to: $abs_dir"
            exit 0
            ;;
        --current-user|--user|-u)
            CURRENT_USER="$2"
            shift 2
            ;;
        --workspace|-w)
            WORKSPACE_INPUT="$2"
            shift 2
            ;;
        --previous-user|-p)
            PREVIOUS_USER="$2"
            shift 2
            ;;
        save-creds|launch|start|switch|switch-and-start|transfer-and-launch)
            if [ -z "$COMMAND" ]; then
                COMMAND="$1"
            else
                COMMAND_ARGS+=("$1")
            fi
            shift
            ;;
        *)
            if [ -z "$COMMAND" ]; then
                COMMAND_ARGS+=("$1")
            else
                COMMAND_ARGS+=("$1")
            fi
            shift
            ;;
    esac
done

# Ensure directories exist
mkdir -p "$CODEX_HOME"
mkdir -p "$SRC_CODEX_HOME"
CONFIG_PATH="${SRC_CODEX_HOME}/launcher_config.json"
AUTH_JSON="${SRC_CODEX_HOME}/auth.json"

switch_session() {
    local target_user_raw="$1"
    if [ -z "$target_user_raw" ]; then
        echo "Error: Target user is required."
        exit 1
    fi
    local target_user_name
    target_user_name=$(normalize_user "$target_user_raw")

    if [ ! -f "$AUTH_JSON" ]; then
        if [ -f "${SRC_CODEX_HOME}/auth.json-${target_user_name}.json" ]; then
            echo "No active session found. Loading credentials for ${target_user_name}..."
            cp "${SRC_CODEX_HOME}/auth.json-${target_user_name}.json" "$AUTH_JSON"
        else
            echo "Warning: Credentials for ${target_user_name} not found. Starting with clean state."
        fi
    else
        local current_acc_id
        current_acc_id=$(python_helper get_account_id "$AUTH_JSON")
        local target_acc_id=""
        if [ -f "${SRC_CODEX_HOME}/auth.json-${target_user_name}.json" ]; then
            target_acc_id=$(python_helper get_account_id "${SRC_CODEX_HOME}/auth.json-${target_user_name}.json")
        fi

        if [ -n "$current_acc_id" ] && [ "$current_acc_id" = "$target_acc_id" ]; then
            echo "No switch needed. Active session already matches ${target_user_name} (Account ID: ${current_acc_id})."
        else
            echo "Switching session to ${target_user_name}..."
            if [ -n "$current_acc_id" ]; then
                local mapped_user
                mapped_user=$(python_helper get_mapped_user "$CONFIG_PATH" "$current_acc_id")
                if [ -n "$mapped_user" ]; then
                    echo "Saving active session for ${mapped_user} (Account ID: ${current_acc_id})...."
                    cp "$AUTH_JSON" "${SRC_CODEX_HOME}/auth.json-${mapped_user}.json"
                else
                    echo "Warning: Active session (Account ID: ${current_acc_id}) is not mapped to any user. Skipping auto-backup to avoid overwriting other profiles."
                fi
            fi

            if [ -f "${SRC_CODEX_HOME}/auth.json-${target_user_name}.json" ]; then
                cp "${SRC_CODEX_HOME}/auth.json-${target_user_name}.json" "$AUTH_JSON"
                echo "Loaded credentials for ${target_user_name}."
            else
                echo "Error: Credentials for ${target_user_name} not found at ${SRC_CODEX_HOME}/auth.json-${target_user_name}.json."
                exit 1
            fi
        fi
    fi
}

launch_codex() {
    local workspace="$1"
    echo "Launching Codex from ${CODEX_EXECUTABLE_PATH}..."
    if [ -x "$CODEX_EXECUTABLE_PATH" ] || command -v "$CODEX_EXECUTABLE_PATH" >/dev/null 2>&1 || [ "$TEST_MODE" = "true" ]; then
        export CODEX_HOME
        
        if [ -n "$workspace" ]; then
            echo "Switching to workspace directory: $workspace"
            cd "$workspace" || { echo "Error: Failed to change directory to $workspace"; exit 1; }
        fi
        
        if [ "$TEST_MODE" = "true" ]; then
            if [ -n "$workspace" ]; then
                echo "[TEST] Executed: $CODEX_EXECUTABLE_PATH \"$workspace\" with CODEX_HOME=$CODEX_HOME"
            else
                echo "[TEST] Executed: $CODEX_EXECUTABLE_PATH with CODEX_HOME=$CODEX_HOME"
            fi
            exit 0
        fi
        if [ -n "$workspace" ]; then
            exec "$CODEX_EXECUTABLE_PATH" "$workspace"
        else
            exec "$CODEX_EXECUTABLE_PATH"
        fi
    else
        echo "Error: Codex executable not found or not in PATH at ${CODEX_EXECUTABLE_PATH}."
        exit 1
    fi
}

case "$COMMAND" in
    save-creds)
        if [ -z "$CURRENT_USER" ]; then
            echo "Error: --current-user <id> is required for save-creds."
            exit 1
        fi
        user_name=$(normalize_user "$CURRENT_USER")
        if [ -f "$AUTH_JSON" ]; then
            current_acc_id=$(python_helper get_account_id "$AUTH_JSON")
            if [ -n "$current_acc_id" ]; then
                python_helper save_mapping "$CONFIG_PATH" "$current_acc_id" "$user_name"
                echo "Mapped Account ID ${current_acc_id} to ${user_name}."
            fi
            cp "$AUTH_JSON" "${SRC_CODEX_HOME}/auth.json-${user_name}.json"
            echo "Saved credentials to ${SRC_CODEX_HOME}/auth.json-${user_name}.json"
        else
            echo "Error: No active credentials found at ${AUTH_JSON} to save."
            exit 1
        fi
        ;;

    launch)
        if [ -z "$CURRENT_USER" ]; then
            echo "Error: --current-user <id> is required for launch."
            exit 1
        fi
        user_name=$(normalize_user "$CURRENT_USER")

        if [ -n "$PREVIOUS_USER" ]; then
            prev_user_name=$(normalize_user "$PREVIOUS_USER")
            if [ -f "$AUTH_JSON" ]; then
                current_acc_id=$(python_helper get_account_id "$AUTH_JSON")
                if [ -n "$current_acc_id" ]; then
                    python_helper save_mapping "$CONFIG_PATH" "$current_acc_id" "$prev_user_name"
                fi
                cp "$AUTH_JSON" "${SRC_CODEX_HOME}/auth.json-${prev_user_name}.json"
                echo "Backed up active credentials as ${prev_user_name}."
            fi
        fi

        if [ -f "${SRC_CODEX_HOME}/auth.json-${user_name}.json" ]; then
            cp "${SRC_CODEX_HOME}/auth.json-${user_name}.json" "$AUTH_JSON"
            echo "Loaded credentials for ${user_name}."
        else
            echo "Warning: Credentials for ${user_name} not found at ${SRC_CODEX_HOME}/auth.json-${user_name}.json."
        fi
        launch_codex
        ;;

    start)
        # If user is provided with start command, perform switch first
        if [ -n "$CURRENT_USER" ]; then
            switch_session "$CURRENT_USER"
        fi
        
        # Determine workspace path if any
        ws_path=""
        if [ -n "$WORKSPACE_INPUT" ]; then
            ws_path=$(python3 -c "import os; print(os.path.abspath(os.path.expanduser('$WORKSPACE_INPUT')))")
            echo "Using workspace: $ws_path"
            mkdir -p "$ws_path"
        fi
        launch_codex "$ws_path"
        ;;

    transfer-and-launch)
        target_raw=""
        if [ -n "${COMMAND_ARGS[0]}" ]; then
            if [[ "${COMMAND_ARGS[0]}" == "-u" || "${COMMAND_ARGS[0]}" == "--user" ]]; then
                target_raw="${COMMAND_ARGS[1]}"
                if [ -n "${COMMAND_ARGS[2]}" ]; then
                    WORKSPACE_INPUT="${COMMAND_ARGS[2]}"
                fi
            else
                target_raw="${COMMAND_ARGS[0]}"
                if [ -n "${COMMAND_ARGS[1]}" ]; then
                    WORKSPACE_INPUT="${COMMAND_ARGS[1]}"
                fi
            fi
        fi
        if [ -z "$target_raw" ]; then
            target_raw="$CURRENT_USER"
        fi

        if [ -z "$target_raw" ]; then
            echo "Error: Target user is required for transfer-and-launch."
            exit 1
        fi

        target_user_name=$(normalize_user "$target_raw")
        
        if [ "$target_user_name" = "user0" ]; then
            src_creds="${SRC_CODEX_HOME}/auth.json"
        else
            src_creds="${SRC_CODEX_HOME}/auth.json-${target_user_name}.json"
        fi
        
        if [ ! -f "$src_creds" ]; then
            echo "Error: Source credentials not found at $src_creds"
            exit 1
        fi
        
        echo "Copying credentials from ${SRC_CODEX_HOME} to ${CODEX_HOME} for ${target_user_name}..."
        cp "$src_creds" "${CODEX_HOME}/auth.json"
        
        # Determine workspace path if any
        ws_path=""
        if [ -n "$WORKSPACE_INPUT" ]; then
            ws_path=$(python3 -c "import os; print(os.path.abspath(os.path.expanduser('$WORKSPACE_INPUT')))")
            echo "Using workspace: $ws_path"
            mkdir -p "$ws_path"
        fi
        launch_codex "$ws_path"
        ;;

    switch|switch-and-start)
        # Target user could be in COMMAND_ARGS or CURRENT_USER
        target_raw=""
        if [ -n "${COMMAND_ARGS[0]}" ]; then
            # Check if command args is -u/--user flag inside switch (e.g. switch -u 1)
            if [[ "${COMMAND_ARGS[0]}" == "-u" || "${COMMAND_ARGS[0]}" == "--user" ]]; then
                target_raw="${COMMAND_ARGS[1]}"
            else
                target_raw="${COMMAND_ARGS[0]}"
            fi
        fi
        if [ -z "$target_raw" ]; then
            target_raw="$CURRENT_USER"
        fi

        if [ -z "$target_raw" ]; then
            echo "Error: Target user is required for switch (e.g. './codex.sh switch user-1')."
            exit 1
        fi

        switch_session "$target_raw"
        
        if [ "$COMMAND" = "switch-and-start" ]; then
            # Determine workspace path if any
            ws_path=""
            if [ -n "$WORKSPACE_INPUT" ]; then
                ws_path=$(python3 -c "import os; print(os.path.abspath(os.path.expanduser('$WORKSPACE_INPUT')))")
                echo "Using workspace: $ws_path"
                mkdir -p "$ws_path"
            fi
            launch_codex "$ws_path"
        else
            echo "Session switched successfully. Run './codex.sh start' to launch Codex."
        fi
        ;;

    *)
        show_help
        exit 1
        ;;
esac
