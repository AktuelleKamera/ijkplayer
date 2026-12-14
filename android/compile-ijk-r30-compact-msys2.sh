#!/usr/bin/env bash
# Compatibility entry point for existing MSYS2 build commands.
export PATH=/usr/bin:/bin:$PATH
exec bash "$(dirname "$0")/compile-ijk-r30-compact.sh" "$@"
