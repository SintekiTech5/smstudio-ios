# Android Project Read-Only Policy

## Stage 0 boundary

For the SMSTUDIO DESKTOP compatibility-analysis stage, the complete Android
project is a read-only reference. Do not modify, refactor, rename, delete,
rewrite, or reformat any Android source or project configuration.

This policy covers, at minimum:

- Kotlin/Java source, including SRT, camera, media, UI, and production code
- Native C/C++ and JNI code
- Gradle files, wrapper files, dependency versions, and build scripts
- Android manifests, resources, permissions, and SDK configuration
- Bundled SRT/OpenSSL/media dependencies and binaries
- Existing tests and documentation within `android/`
- Existing SRT behavior, stream formats, capture settings, and reconnection
  behavior

The Android project may be inspected and cited as evidence only. Any future
change to Android behavior or protocol requires a separate, explicit task and
authorization; desktop compatibility work must not silently add an Android
change.

## Changes permitted in this stage

Only the requested desktop-side analysis documentation is in scope:

- `docs/ANDROID_SRT_PROTOCOL.md`
- `docs/ANDROID_COMPATIBILITY_REPORT.md`
- `docs/MEDIA_STREAM_SPECIFICATION.md`
- `docs/ANDROID_PROJECT_READONLY_POLICY.md`

No Android project file was changed for this Stage 0 documentation task.
Implementation of the Windows receiver is out of scope until the compatibility
analysis is accepted and a separate implementation task is requested.

## Workspace placement note

The current workspace has an `android/` project and Apple/web project files,
but no separate Windows desktop project directory or `.sln`/`.csproj` manifest
was found. Accordingly, the requested `docs/` folder is at the workspace root.
When a dedicated Windows desktop project root is provided or added, these
documents can be moved there without changing Android.
