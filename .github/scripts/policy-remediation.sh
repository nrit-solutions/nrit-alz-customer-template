#!/usr/bin/env bash
# Remediates ASSIGNMENT_NAME on ROOT_MG; inputs come from policy-remediation.yml, never from the event payload.
set -euo pipefail

: "${ROOT_MG:?}" "${ASSIGNMENT_NAME:?}" "${RUN_TAG:?}"
poll_seconds=${POLL_SECONDS:-30}
deadline=$(($(date +%s) + ${BUDGET_SECONDS:-6000}))
arm=https://management.azure.com
mg_scope="/providers/Microsoft.Management/managementGroups/$ROOT_MG"
summary=${GITHUB_STEP_SUMMARY:-/dev/stdout}
failed=0

assignments=$(az policy assignment list --scope "$mg_scope" -o json)
assignment_id=$(jq -r --arg name "$ASSIGNMENT_NAME" --arg scope "$mg_scope/" '
  [.[] | select((.name | ascii_downcase) == ($name | ascii_downcase)
    and (.id | ascii_downcase | startswith($scope | ascii_downcase)))][0].id // empty' <<<"$assignments")
if [ -z "$assignment_id" ]; then
  echo "::notice::$ASSIGNMENT_NAME is not assigned on $ROOT_MG yet. Nothing to remediate; this job runs again after the next landing-zones apply."
  exit 0
fi

set_id=$(jq -r --arg id "$assignment_id" '.[] | select(.id == $id) | .policyDefinitionId' <<<"$assignments")
set_def=$(az rest --method get --url "$arm$set_id?api-version=2023-04-01")
mapfile -t refs < <(jq -r '.properties.policyDefinitions[]?.policyDefinitionReferenceId' <<<"$set_def")
if [ "${#refs[@]}" -eq 0 ]; then
  echo "::error::$ASSIGNMENT_NAME does not assign an initiative with policies ($set_id)."
  exit 1
fi

subs=()
url="$arm$mg_scope/descendants?api-version=2020-05-01"
while [ -n "$url" ]; do
  page=$(az rest --method get --url "$url")
  mapfile -t -O "${#subs[@]}" subs < <(jq -r \
    '.value[] | select(.type == "Microsoft.Management/managementGroups/subscriptions") | .name' <<<"$page")
  url=$(jq -r '.nextLink // empty' <<<"$page")
done

pids=() scanned=()
for sub in "${subs[@]}"; do
  if ! sub_state=$(az rest --method get --url "$arm/subscriptions/$sub?api-version=2022-12-01" --query state -o tsv); then
    echo "::error::Could not read the state of subscription $sub; it is not scanned."
    failed=1
    continue
  fi
  case "$sub_state" in
    Enabled | PastDue) ;;
    *)
      echo "::notice::Skipping subscription $sub ($sub_state): it is read-only or gone, so it cannot be remediated."
      continue
      ;;
  esac
  az policy state trigger-scan --subscription "$sub" -o none &
  pids+=("$!") scanned+=("$sub")
done
if [ "${#scanned[@]}" -eq 0 ]; then
  echo "::error::No subscription under $ROOT_MG could be scanned, so the assignment has nothing to evaluate."
  exit 1
fi

echo "Scanning ${#scanned[@]} subscription(s) under $ROOT_MG"
for i in "${!pids[@]}"; do
  while kill -0 "${pids[$i]}" 2>/dev/null && [ "$(date +%s)" -lt "$deadline" ]; do
    sleep "$poll_seconds"
  done
  if kill -0 "${pids[$i]}" 2>/dev/null; then
    kill "${pids[$i]}" 2>/dev/null || true
    echo "::error::Compliance scan for subscription ${scanned[$i]} did not finish in time."
    failed=1
  elif ! wait "${pids[$i]}"; then
    echo "::error::Compliance scan failed for subscription ${scanned[$i]}."
    failed=1
  fi
done

assignment_filter=$(tr '[:upper:]' '[:lower:]' <<<"$assignment_id")
# shellcheck disable=SC2016 # $count is OData, not shell
states=$(az policy state list --management-group "$ROOT_MG" \
  --filter "policyAssignmentId eq '$assignment_filter'" \
  --apply 'groupby((policyDefinitionReferenceId, complianceState), aggregate($count as count))' \
  -o json)
total=$(jq '[.[].count] | add // 0' <<<"$states")
if [ "$total" -eq 0 ]; then
  echo "::error::The scan finished but there are no policy states for $ASSIGNMENT_NAME. Without them this job cannot tell compliant from not evaluated."
  exit 1
fi

noncompliant_count() {
  jq --arg ref "$1" \
    '[.[] | select((.policyDefinitionReferenceId | ascii_downcase) == ($ref | ascii_downcase) and (.complianceState | ascii_downcase) == "noncompliant") | .count] | add // 0' \
    <<<"$states"
}

declare -A found task state ok bad
n=0
for ref in "${refs[@]}"; do
  found[$ref]=$(noncompliant_count "$ref")
  [ "${found[$ref]}" -gt 0 ] || continue
  n=$((n + 1))
  task[$ref]="diag-$RUN_TAG-$n"
  ok[$ref]=0 bad[$ref]=0
  body=$(jq -nc --arg a "$assignment_id" --arg r "$ref" \
    '{properties: {policyAssignmentId: $a, policyDefinitionReferenceId: $r}}')
  if az rest --method put --body "$body" -o none \
    --url "$arm$mg_scope/providers/Microsoft.PolicyInsights/remediations/${task[$ref]}?api-version=2021-10-01"; then
    echo "Started ${task[$ref]} for $ref (${found[$ref]} non-compliant)"
  else
    echo "::error::Could not create ${task[$ref]} for $ref."
    state[$ref]=NotStarted
  fi
done

pending=$n
while [ "$pending" -gt 0 ]; do
  pending=0
  for ref in "${!task[@]}"; do
    case "${state[$ref]:-}" in Succeeded | Complete | Failed | Canceled | NotStarted) continue ;; esac
    pending=$((pending + 1))
    if ! status=$(az policy remediation show --name "${task[$ref]}" --management-group "$ROOT_MG" -o json); then
      echo "::warning::Could not read ${task[$ref]}; trying again."
      continue
    fi
    state[$ref]=$(jq -r '.provisioningState' <<<"$status")
    ok[$ref]=$(jq '.deploymentStatus.successfulDeployments // 0' <<<"$status")
    bad[$ref]=$(jq '.deploymentStatus.failedDeployments // 0' <<<"$status")
    case "${state[$ref]}" in Succeeded | Complete | Failed | Canceled) pending=$((pending - 1)) ;; esac
  done
  [ "$pending" -gt 0 ] || break
  if [ "$(date +%s)" -ge "$deadline" ]; then
    for ref in "${!task[@]}"; do
      case "${state[$ref]:-}" in Succeeded | Complete | Failed | Canceled | NotStarted) ;; *) state[$ref]=TimedOut ;; esac
    done
    break
  fi
  sleep "$poll_seconds"
done

{
  echo "## Policy remediation: $ASSIGNMENT_NAME on $ROOT_MG"
  echo
  echo "| Policy | Non-compliant resources | Succeeded | Failed | Result |"
  echo "| --- | --- | --- | --- | --- |"
  for ref in "${refs[@]}"; do
    if [ -z "${task[$ref]:-}" ]; then
      echo "| \`$ref\` | 0 | 0 | 0 | nothing to remediate |"
      continue
    fi
    result=${state[$ref]:-TimedOut}
    if [ "$result" != Succeeded ] && [ "$result" != Complete ] || [ "${bad[$ref]}" -gt 0 ]; then
      failed=1
    elif [ "${ok[$ref]}" -lt "${found[$ref]}" ]; then
      result="$result, $((${found[$ref]} - ${ok[$ref]})) not deployed: compliant or gone since the scan, or check the task"
    fi
    echo "| \`$ref\` | ${found[$ref]} | ${ok[$ref]} | ${bad[$ref]} | $result (\`${task[$ref]}\`) |"
  done
  echo
  if [ "$n" -eq 0 ]; then
    echo "No non-compliant resources in $total policy states. Nothing to remediate."
  fi
} >>"$summary"

if [ "$failed" -ne 0 ]; then
  echo "::error::A scan or remediation task failed, timed out or had failed deployments. See the log and the job summary."
  exit 1
fi
