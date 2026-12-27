#!/usr/bin/env bash
# dev/static-check.sh
# Light precheck for the Stay With Me probe: compiles the dev mod and the harness mod with the
# game's own Lua compiler. The full cross-check (the harness's bin/static-check.sh) reports
# pre-existing findings in Bridge itself (optional-mod requires, translations), so it is not
# run before each game here.
set -euo pipefail
. "$(dirname "$0")/harness/lib/harness.sh"

BUILD="${CACHE:-$TMP_REAL/$CACHE_NAME-check}"
JAR="$GAME_DIR/projectzomboid.jar"
mkdir -p "$BUILD"
compile_java "$HARNESS/check/GameProbe.java" "$BUILD"

list_lua() {
    (cd "$1" && find "${@:2}" -name '*.lua' | sort | while read -r file; do
        printf '%s\t%s\n' "$(win_path "$1/$file")" "$file"
    done)
}
{
    list_lua "$REPO" "${DEV_MOD_DIR#"$REPO/"}"
    list_lua "$REPO" "${HARNESS_MOD_DIR#"$REPO/"}"
} > "$BUILD/lua-files.txt"

(cd "$GAME_DIR" && "$JAVA" -cp "$(win_path "$BUILD")$CP_SEP$(win_path "$JAR")" GameProbe "@$(win_path "$BUILD/lua-files.txt")")
