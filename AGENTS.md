# Databricks Scala fork: agent notes

This repository is the Databricks fork of `scala/scala`. Each `db/<scala version>` branch (for example `db/2.12.20`,
`db/2.13.18`) is upstream at that tag plus Databricks patches. The fork is released as
`<scala version>-bin-db-<N>-<hash>` (for example `2.12.20-bin-db-8-1a2b3c4`) to the Databricks S3 Maven repository,
and universe pins it in `maven/pom.xml`. The upstream build documentation is `README.md`; this file covers only the
fork release.

## Releasing

`db-publish.sh` on each `db/*` branch is the whole release process. It builds scala-library, scala-compiler,
scala-reflect (and scalap on 2.12) and uploads them. No CI job publishes; `.github/workflows` only validates.

1. Land the changes for the release on `db/<version>` first.
2. Bump `PATCHLEVEL` in `db-publish.sh` by one, as the last commit, on a branch from the `db/<version>` tip.
   - The version is `$BASE_VERSION-bin-db-$PATCHLEVEL-$HASH`, and `$HASH` is the first 7 characters of `HEAD`. Thus
     the release names the commit you build. Commit before you build; uncommitted changes do not change the hash.
3. Open a PR for the bump. Merge it with a merge commit or a fast-forward push, never squash or rebase: both make a
   new SHA, and then the published version names a commit that is not on the branch. Build from the commit that lands.
4. Build on **JDK 8** (see below), then run `db-publish.sh` from the repository root.
   - It runs `sbt generateBuildCharacterPropertiesFile`, then one optimized build with the public release of the same
     version as STARR (`-Dstarr.version=$BASE_VERSION`), and publishes to a temporary directory.
   - Then it runs `~/universe/bazel/artifacts/resolver/publish.py`, which uploads to
     `s3://databricks-build-artifacts-manual-staging/maven/release/org/scala-lang/<artifact>/<version>/`. It needs a
     universe checkout at `~/universe` and the AWS profile `aws-staging_databricks-build-artifacts-write`
     (`aws sso login --profile aws-staging_databricks-build-artifacts-write --use-device-code`). It stops if an object
     exists already, so a failed run can leave a partial release.
5. Tag the release commit and push the tag: `git tag v<version> <commit>` (for example `v2.12.20-bin-db-8-1a2b3c4`),
   then create a GitHub release for the tag. List the PRs that the release adds since the last tag.
6. Bump the pins in universe: `maven/pom.xml` and the files that the last bump changed, then `maven/update`
   (see universe `maven/CLAUDE.md`).

### JDK 8 is required

- The fork keeps the Java 8 baseline of upstream 2.12/2.13 (`README.md`): consumers of these jars may run on Java 8.
- The build does not compile against a Java 8 class library on a newer JDK: javac has `-source 1.8 -target 1.8`
  without `--release` (`build.sbt`), and scalac has no `-release`. A build on JDK 11+ can link calls to methods that
  Java 8 does not have (for example the covariant `ByteBuffer` methods) and fail with `NoSuchMethodError` on Java 8.
- `db-publish.sh` stops if `java` on `PATH` (what the sbt launcher runs) or `$JAVA_HOME/bin/java` is not 1.8. Put a
  JDK 8 first on `PATH` and set `JAVA_HOME` to it.
- Check after the build: the jar manifests have `Created-By: 1.8.0_...`, and the class files have major version 52.

### Checks before the upload

- Compare the new jars with the previous release: entry lists, then the classes (`javap -c -p`, the ScalaSignature).
  Which differences are expected depends on the release: a change to library or reflect sources, a new upstream base
  version or a new STARR changes many classes. Check that each difference follows from the changes in the release, and
  write the notable ones into the release PR, in particular removed or changed public or protected members (binary
  compatibility for code compiled against the previous release).
- With the public STARR (the default in `db-publish.sh`), scala-library and scala-reflect are compiled by the public
  compiler, not by the fork compiler. Thus a change to the compiler alone does not change their classes; it changes
  only code that the new compiler compiles later.
- The javadoc jars are not reproducible between two runs; the binary and sources jars are.

### On Databricks machines

- Use only the internal Maven proxy: an sbt repositories file with
  `db-maven-proxy-releases: https://maven-proxy.cloud.databricks.com`, and
  `-Dsbt.override.build.repos=true -Dsbt.repository.config=<file>` on each sbt command.
- The proxy sometimes gives HTTP 404 for the first request of a path that is not in its cache. Coursier writes an
  `.error` file and does not try again. Delete that file and run the same command again.

## Tests

The fork CI (`.github/workflows/ci.yml`) runs on a push to `2.*.x`. For a PR on a `db/*` branch, run the same
commands locally (JDK 8): stage 1 `setupPublishCore generateBuildCharacterPropertiesFile headerCheck publishLocal`,
stage 2 `-Dstarr.version=<stage 1 version> setupValidateTest test:compile info testAll`.
