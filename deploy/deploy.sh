#!/bin/bash
# Non-interactive deploy entry point (used by build tooling; safe to run by
# hand too).
#
#   deploy/deploy.sh --env production
#   deploy/deploy.sh --describe
#
# Runs the existing npm deploy target. Server settings come from
# deploy/deploy.env (see build/deploy.sh).
set -eu

describe=0
env=""
version=""
while [ $# -gt 0 ]; do
    case "$1" in
        --describe) describe=1 ;;
        --env) env="$2"; shift ;;
        --version) version="$2"; shift ;;
        *) echo "deploy.sh: unknown argument '$1'" >&2; exit 1 ;;
    esac
    shift
done

if [ "$describe" -eq 1 ]; then
    echo "envs=production"
    echo "version=none"
    exit 0
fi

case "$env" in
    production) ;;
    *) echo "deploy.sh: --env must be production" >&2; exit 1 ;;
esac
if [ -n "$version" ]; then
    echo "deploy.sh: this project has no --version" >&2
    exit 1
fi

projectDir="$(cd "$(dirname "$0")/.." && pwd)"
cd "$projectDir"

exec npm run deploy:prod </dev/null
