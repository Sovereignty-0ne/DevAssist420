#!/usr/bin/env bash
# DevAssist420 iOS workspace initializer.
# Additive only: never removes or overwrites an existing project directory.
set -Eeuo pipefail
umask 077

PROJECT_NAME="${DEVASSIST420_PROJECT_NAME:-DevAssist420-iOS}"
ACTION="${1:-create}"

case "$ACTION" in
  create|resume|verify) ;;
  *)
    printf 'status=FAIL_RECOVERABLE\n' >&2
    printf 'usage=%s {create|resume|verify}\n' "$0" >&2
    printf '%s\n' 'recovery=Use resume to add only missing workspace metadata, or verify to inspect the existing path.' >&2
    exit 2
    ;;
esac

if [[ "$ACTION" == "verify" ]]; then
  if [[ ! -d "$PROJECT_NAME" ]]; then
    printf 'status=NOT_FOUND\n'
    printf 'path=%s\n' "$PROJECT_NAME"
    printf '%s\n' 'next=Run create to make a new workspace, or set DEVASSIST420_PROJECT_NAME to the intended path.'
    exit 3
  fi
  printf 'status=FOUND\n'
  printf 'path=%s\n' "$PROJECT_NAME"
  [[ -d "$PROJECT_NAME/.git" ]] && printf '%s\n' 'git=INITIALIZED' || printf '%s\n' 'git=NOT_INITIALIZED'
  [[ -f "$PROJECT_NAME/README.md" ]] && printf '%s\n' 'readme=PRESENT' || printf '%s\n' 'readme=MISSING'
  [[ -f "$PROJECT_NAME/.gitignore" ]] && printf '%s\n' 'gitignore=PRESENT' || printf '%s\n' 'gitignore=MISSING'
  if find "$PROJECT_NAME" -maxdepth 2 -name '*.xcodeproj' -type d -print -quit | grep -q .; then
    printf '%s\n' 'xcode_project=CONTAINER_FOUND'
  else
    printf '%s\n' 'xcode_project=NOT_FOUND'
  fi
  printf '%s\n' 'buildability=UNPROVEN'
  exit 0
fi

if [[ -e "$PROJECT_NAME" ]]; then
  if [[ "$ACTION" == "create" ]]; then
    printf 'status=REQUIRE_CONFIRMATION\n' >&2
    printf 'path=%s\n' "$PROJECT_NAME" >&2
    printf '%s\n' 'reason=The target already exists; no existing files were changed.' >&2
    printf '%s\n' 'next=Run with resume to add only missing metadata, or choose a different DEVASSIST420_PROJECT_NAME.' >&2
    exit 5
  fi
  if [[ ! -d "$PROJECT_NAME" ]]; then
    printf 'status=FAIL_RECOVERABLE\n' >&2
    printf 'reason=Target exists but is not a directory: %s\n' "$PROJECT_NAME" >&2
    printf '%s\n' 'next=Choose a different DEVASSIST420_PROJECT_NAME; the existing path was not changed.' >&2
    exit 4
  fi
  printf 'status=RESUME_EXISTING\n'
  printf 'path=%s\n' "$PROJECT_NAME"
else
  if mkdir "$PROJECT_NAME"; then
    printf 'status=CREATED\n'
    printf 'path=%s\n' "$PROJECT_NAME"
  else
    printf 'status=FAIL_RECOVERABLE\n' >&2
    printf 'reason=Could not create target directory: %s\n' "$PROJECT_NAME" >&2
    printf '%s\n' 'next=Inspect the visible mkdir error and choose an available path; no existing path was removed.' >&2
    exit 4
  fi
fi

cd "$PROJECT_NAME"
mkdir -p Sources Tests

if [[ -e README.md ]]; then
  printf '%s\n' 'preserved=README.md'
else
  cat > README.md <<'README'
# DevAssist420 iOS Workspace

Status: WORKSPACE_SCAFFOLD_ONLY

This initializer creates workspace metadata and source/test directories. It does not generate a buildable Xcode project, SwiftUI application, backend service, signing configuration, or production integration.

Do not report the application as built or runnable until an actual Xcode project, source targets, tests, and a successful Apple-toolchain build are present.
README
  printf '%s\n' 'created=README.md'
fi

if [[ -e .gitignore ]]; then
  printf '%s\n' 'preserved=.gitignore'
else
  cat > .gitignore <<'GITIGNORE'
# Xcode
*.xcuserstate
xcuserdata/
DerivedData/
build/

# Swift Package Manager
.build/
.swiftpm/

# Signing and local configuration
*.mobileprovision
*.p12
*.p8
.env
.env.*
GITIGNORE
  printf '%s\n' 'created=.gitignore'
fi

if [[ -d .git ]]; then
  printf '%s\n' 'git=EXISTING_REPOSITORY_PRESERVED'
  git status --short
else
  git init
  printf '%s\n' 'git=INITIALIZED'
fi

printf '%s\n' 'status=WORKSPACE_SCAFFOLD_ONLY'
printf 'workspace=%s\n' "$(pwd)"
printf '%s\n' 'xcode_project=NOT_GENERATED'
printf '%s\n' 'buildability=UNPROVEN'
printf '%s\n' 'next=Generate the real Xcode project and implement source targets before build or deployment.'
