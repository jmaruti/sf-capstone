#!/usr/bin/env bash
# Logs in to a Salesforce org with JWT and runs a validate-only (check-only) deploy.
# Required env: SF_CLIENT_ID, SF_USERNAME, SF_JWT_KEY_FILE
# Optional env: SF_INSTANCE_URL, SF_SOURCE_DIR, SF_TEST_LEVEL, SF_TESTS, SF_WAIT_MINUTES
set -euo pipefail

log() {
  # Structured JSON log line: log <level> <message>
  jq -cn --arg level "$1" --arg msg "$2" --arg ts "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
    '{ts: $ts, level: $level, component: "sf-validate", message: $msg}' >&2
}

: "${SF_CLIENT_ID:?SF_CLIENT_ID is required}"
: "${SF_USERNAME:?SF_USERNAME is required}"
: "${SF_JWT_KEY_FILE:?SF_JWT_KEY_FILE is required}"

SF_INSTANCE_URL="${SF_INSTANCE_URL:-https://login.salesforce.com}"
SF_SOURCE_DIR="${SF_SOURCE_DIR:-force-app}"
SF_TEST_LEVEL="${SF_TEST_LEVEL:-RunLocalTests}"
SF_TESTS="${SF_TESTS:-}"
SF_WAIT_MINUTES="${SF_WAIT_MINUTES:-30}"

[[ -r "$SF_JWT_KEY_FILE" ]] || { log error "JWT key file not readable: $SF_JWT_KEY_FILE"; exit 2; }
[[ -d "$SF_SOURCE_DIR" ]]   || { log error "Source directory not found: $SF_SOURCE_DIR"; exit 2; }

test_args=(--test-level "$SF_TEST_LEVEL")
if [[ "$SF_TEST_LEVEL" == "RunSpecifiedTests" ]]; then
  [[ -n "$SF_TESTS" ]] || { log error "SF_TESTS is required when SF_TEST_LEVEL=RunSpecifiedTests"; exit 2; }
  read -r -a tests <<< "${SF_TESTS//,/ }"
  for t in "${tests[@]}"; do test_args+=(--tests "$t"); done
fi

log info "Authenticating ${SF_USERNAME} via JWT"
sf org login jwt \
  --client-id "$SF_CLIENT_ID" \
  --jwt-key-file "$SF_JWT_KEY_FILE" \
  --username "$SF_USERNAME" \
  --instance-url "$SF_INSTANCE_URL" \
  --alias target-org >/dev/null

log info "Validating ${SF_SOURCE_DIR} with test level ${SF_TEST_LEVEL}"
status=0
sf project deploy validate \
  --source-dir "$SF_SOURCE_DIR" \
  --target-org target-org \
  "${test_args[@]}" \
  --wait "$SF_WAIT_MINUTES" \
  --json > deploy-result.json || status=$?

# Find the deploy ID: from the result on success, or from the error message on failure.
deploy_id="$(jq -r '(.result.id // .data.id // empty)' deploy-result.json)"
if [[ -z "$deploy_id" ]]; then
  deploy_id="$(jq -r '.message // ""' deploy-result.json | grep -oE '0Af[0-9A-Za-z]{15}' | head -n 1 || true)"
fi

# On failure, ask Salesforce for the full deploy report, which always holds the test details.
summary_source="deploy-result.json"
if [[ $status -ne 0 && -n "$deploy_id" ]]; then
  log info "Fetching full report for deploy ${deploy_id}"
  if sf project deploy report --job-id "$deploy_id" --target-org target-org --json > deploy-report.json 2>/dev/null \
     || jq -e '(.result // .data) != null' deploy-report.json >/dev/null 2>&1; then
    summary_source="deploy-report.json"
  else
    log warn "Could not fetch deploy report; summary may be incomplete"
  fi
fi

jq --arg id "$deploy_id" --slurpfile v deploy-result.json '(.result // .data // {}) as $r | {
  success: ($r.success // false),
  deployId: (if $id == "" then null else $id end),
  componentErrors: ($r.numberComponentErrors // 0),
  testErrors: ($r.numberTestErrors // 0),
  componentFailures: [ ($r.details.componentFailures // []) | if type == "array" then .[] else . end
                       | {type: .componentType, name: .fullName, problem: .problem} ],
  testFailures: [ ($r.details.runTestResult.failures // []) | if type == "array" then .[] else . end
                  | {test: "\(.name).\(.methodName)", message: .message} ],
  error: ($v[0].message // null)
}' "$summary_source"

if [[ $status -eq 0 ]]; then
  log info "Validation succeeded"
else
  log error "Validation failed (exit ${status}); full output in deploy-result.json"
fi
exit "$status"
