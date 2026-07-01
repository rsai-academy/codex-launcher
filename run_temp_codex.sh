# Launch Codex in a new Workspace with Specified User
# Example Usage
#./run_temp_codex.sh 1 // 1 points to user 1

export user_id="$1"
source_json="$HOME/.codex/auth.json-user${user_id}.json"
target_json="$HOME/.codex-v2/auth.json"
echo "source: $source_json"
echo "target: $target_json"
cp $source_json $target_json

CODEX_HOME=~/.codex-v2 /Applications/Codex-v2.app/Contents/MacOS/Codex