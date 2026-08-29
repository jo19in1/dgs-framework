#!/usr/bin/env bash
#
# Convenience launcher for the DGS example Spring Boot applications.
#
# The example modules do not apply the Spring Boot Gradle plugin, so there is no
# `bootRun` task. This script compiles the requested module, derives its runtime
# classpath from Gradle, and launches the application's main class directly.
#
# Usage:
#   .cursor/run-example.sh                     # runs the Web MVC example on :8080
#   .cursor/run-example.sh <module> <mainClass>
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$REPO_ROOT"

MODULE="${1:-graphql-dgs-example-java}"
MAIN_CLASS="${2:-com.netflix.graphql.dgs.example.ExampleApp}"

./gradlew ":$MODULE:assemble" --console=plain

CP_INIT="$(mktemp /tmp/dgs-print-cp.XXXXXX.gradle)"
trap 'rm -f "$CP_INIT"' EXIT
cat > "$CP_INIT" <<'GRADLE'
allprojects {
    tasks.register('printRuntimeCp') {
        doLast {
            def ss = project.extensions.findByName('sourceSets')
            if (ss && ss.findByName('main')) {
                println 'RUNTIME_CP_START'
                println ss.main.runtimeClasspath.asPath
                println 'RUNTIME_CP_END'
            }
        }
    }
}
GRADLE

CP="$(./gradlew ":$MODULE:printRuntimeCp" -I "$CP_INIT" -q --console=plain 2>/dev/null \
  | sed -n '/RUNTIME_CP_START/,/RUNTIME_CP_END/p' | sed '1d;$d')"

if [ -z "$CP" ]; then
  echo "Failed to resolve runtime classpath for module :$MODULE" >&2
  exit 1
fi

echo "Launching $MAIN_CLASS from module :$MODULE ..."
exec java -cp "$CP" "$MAIN_CLASS"
