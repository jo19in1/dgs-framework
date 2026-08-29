#!/usr/bin/env bash
#
# Cloud Agent install script for the DGS Framework.
#
# The project targets Java 8 and builds with Gradle 7.3 + Kotlin 1.5.21, none of
# which support the base image's JDK 21. This script provisions a Temurin JDK 8,
# points Gradle at it, works around an upstream dependency that disappeared from
# public repositories, and primes the build so all modules (including the example
# apps) are compiled.
#
# It is idempotent: re-running it reuses an already-installed JDK and simply
# refreshes the Gradle configuration and build outputs.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$REPO_ROOT"

JDK_DIR="$HOME/.local/jdk8"
GRADLE_HOME="$HOME/.gradle"

# 1. Install Temurin JDK 8 (matches the version used by CI).
if [ ! -x "$JDK_DIR/bin/java" ]; then
  echo "Installing Temurin JDK 8 into $JDK_DIR ..."
  mkdir -p "$JDK_DIR"
  curl -fsSL -o /tmp/temurin8.tar.gz \
    "https://api.adoptium.net/v3/binary/latest/8/ga/linux/x64/jdk/hotspot/normal/eclipse?project=jdk"
  tar -xzf /tmp/temurin8.tar.gz -C "$JDK_DIR" --strip-components=1
  rm -f /tmp/temurin8.tar.gz
else
  echo "Temurin JDK 8 already present at $JDK_DIR"
fi
"$JDK_DIR/bin/java" -version

# 2. Make every Gradle invocation use JDK 8 without needing JAVA_HOME exported.
mkdir -p "$GRADLE_HOME/init.d"
if [ -f "$GRADLE_HOME/gradle.properties" ] && grep -q '^org.gradle.java.home=' "$GRADLE_HOME/gradle.properties"; then
  sed -i "s#^org.gradle.java.home=.*#org.gradle.java.home=$JDK_DIR#" "$GRADLE_HOME/gradle.properties"
else
  echo "org.gradle.java.home=$JDK_DIR" >> "$GRADLE_HOME/gradle.properties"
fi

# 3. Work around grgit-core 4.0.2 being removed from public repositories after
#    the JCenter shutdown. It is pulled in transitively by nebula-release-plugin
#    (via the nebula.netflixoss plugin); force the still-published 4.1.1 patch.
cat > "$GRADLE_HOME/init.d/grgit-fix.gradle" <<'GRADLE'
allprojects {
    buildscript {
        configurations.configureEach {
            resolutionStrategy.eachDependency { details ->
                if (details.requested.group == 'org.ajoberstar.grgit' && details.requested.name == 'grgit-core') {
                    details.useVersion '4.1.1'
                    details.because 'grgit-core 4.0.2 removed from public repos (JCenter shutdown)'
                }
            }
        }
    }
}
GRADLE

# 4. Prime the build: compile every module and the example applications.
chmod +x ./gradlew
./gradlew assemble --console=plain

echo "DGS Framework environment ready. Build with ./gradlew, run examples with .cursor/run-example.sh"
