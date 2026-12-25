#!/usr/bin/env bash
# Pulls the SDK spec (api/openapi.sdk.yaml) into openapi/openapi.yaml from
# the exact forge-dashboard commit pinned in openapi/SPEC_COMMIT. Never
# hand-edit the spec copy itself -- bump the pin and re-run this instead
# (rules/sdk-generation.md's "one spec, many SDKs").
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
sha=$(cat openapi/SPEC_COMMIT)
curl -fsSL --retry 6 --retry-max-time 120 --retry-all-errors "https://raw.githubusercontent.com/alrayyes/forge-dashboard/${sha}/api/openapi.sdk.yaml" \
  -o openapi/openapi.yaml
