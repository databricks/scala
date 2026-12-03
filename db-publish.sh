#!/bin/bash

set -eo pipefail

PATCHLEVEL="8"

# Release jars must be built on JDK 8 (see AGENTS.md). The sbt launcher runs `java` from PATH; other launchers use
# $JAVA_HOME/bin/java. Check both.
for JAVA_CMD in java ${JAVA_HOME:+"$JAVA_HOME/bin/java"}; do
  JAVA_VERSION=$("$JAVA_CMD" -version 2>&1 | sed -n 's/.* version "\([^"]*\)".*/\1/p' | head -1)
  case "$JAVA_VERSION" in
    1.8.*) echo "******************** $JAVA_CMD is JDK $JAVA_VERSION" ;;
    *) echo "ERROR: db-publish.sh needs JDK 8, but $JAVA_CMD is version '$JAVA_VERSION'. Put a JDK 8 first on PATH (and set JAVA_HOME to it)." >&2; exit 1 ;;
  esac
done

TEMP_REPO=$(mktemp -d)
sbt generateBuildCharacterPropertiesFile
BASE_VERSION=$(grep '^maven\.version\.base=' buildcharacter.properties | sed 's/.*=//')
HASH=$(grep '^version\.number=' buildcharacter.properties | sed 's/.*-//')
FULL_VERSION="$BASE_VERSION-bin-db-$PATCHLEVEL-$HASH"
echo "******************** Publishing $FULL_VERSION to $TEMP_REPO"
sbt -Dstarr.version=$BASE_VERSION "setupBootstrapQuick \"$TEMP_REPO\" \"$FULL_VERSION\" \"$TEMP_REPO\"; clean; library/publish; compiler/publish; reflect/publish; scalap/publish"
echo "******************** Artifacts in $TEMP_REPO"
ls -lR $TEMP_REPO
echo "******************** Publishing $FULL_VERSION to S3"
(cd ~/universe; ./bazel/artifacts/resolver/publish.py --repo $TEMP_REPO "org.scala-lang:scala-library:$FULL_VERSION" "org.scala-lang:scala-compiler:$FULL_VERSION" "org.scala-lang:scala-reflect:$FULL_VERSION" "org.scala-lang:scalap:$FULL_VERSION")

rm -rf $TEMP_REPO
