# Codex Multi-User Launcher (macOS)

A robust shell-based profile and session launcher script for **Codex v2** on macOS. This utility allows you to maintain multiple independent user sessions while sharing the same working directory, preventing simultaneous logins from overwriting active tokens or causing session conflicts.

> [!IMPORTANT]
> This launcher script is specific to **macOS** and executes the Codex binary located at `/Applications/Codex-v2.app/Contents/MacOS/Codex`.

---

## Key Features
- **Account Identification & Swapping**: Automatically parses the unique `account_id` nested inside the credentials (`auth.json`) to accurately identify and isolate user sessions.
- **Redundant Write Protection**: Compares active session and target session account IDs before performing any file copy/restores to avoid token expiration and refresh-token mismatches.
- **Auto-Backups**: Automatically saves changes and refresh tokens to their corresponding profile backups before loading a different session.
- **Workspace Support**: Resolves and initializes workspaces on startup, passing them directly to Codex.
- **Local .env Configuration**: Persists your custom `CODEX_HOME` directory configurations locally within the project folder.

---

## Popular Commands & Usage

### 1. Switch User Session (Without Starting Codex)
Switches the active credentials `auth.json` in `CODEX_HOME` to the specified profile.

```bash
# Switch to User 1
./codex.sh switch 1

# Switch to User 2
./codex.sh switch 2
```

### 2. Start Codex for User 1 in a Specific Workspace
Loads User 1's profile and boots up Codex directly in a designated directory.
```bash
./codex.sh start -u 1 -w dummy
# OR
./codex.sh start --user 1 --workspace dummy
```

---

## General CLI Options

```
Usage:
  ./codex.sh [options] [command] [args]

Global Options:
  --codex-home <dir>       Path to CODEX_HOME directory (default: ~/.codex-v2)
  --codex_home <dir>       Alias for --codex-home
  --set-codex-home <dir>   Permanently set default CODEX_HOME directory in the local .env
  --set-codex_home <dir>   Alias for --set-codex-home
  -u, --current-user <id>  Target user identifier (e.g. 1, 2, user-1)
  --user <id>              Alias for --current-user
  -w, --workspace <path>   Workspace directory to open with Codex
  -p, --previous-user <id> Previous user identifier to backup current session to (used with launch)
  -h, --help               Show this help message

Commands:
  save-creds               Save the active auth.json as the current user's backup credentials.
  launch                   Backup (optional) and restore credentials, then start Codex.
  start                    Directly start Codex with options (e.g. specify user and workspace).
  switch <user>            Switch session to the target user (but do not start Codex).
  switch-and-start <user>  Switch session to the target user and start Codex.
  transfer-and-launch <id> [repo_dir] Copy credentials from SRC_CODEX_HOME to CODEX_HOME and run CODEX_EXECUTABLE_PATH.
```

---

## Notes
- User profiles are automatically normalized (e.g., `1`, `-u 1`, `user-1` all resolve to profile files matching `auth.json-user1.json`).
- Profile mapping configuration is stored under `SRC_CODEX_HOME/launcher_config.json`.
- Environment configurations (`CODEX_HOME`, `SRC_CODEX_HOME`, and `CODEX_EXECUTABLE_PATH`) reside in the local `.env` file. You can adjust the executable path if your codex binary is in your PATH (e.g. `codex`).
- **Separation of Concerns**: Session management commands (`switch`, `save-creds`) operate exclusively inside `SRC_CODEX_HOME`. The `transfer-and-launch` command bridges the gap by copying credentials from `SRC_CODEX_HOME` into `CODEX_HOME` and then executing Codex.
