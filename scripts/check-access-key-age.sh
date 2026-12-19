#!/usr/bin/env bash
# Lists active IAM access keys older than MAX_AGE_DAYS (default 90) so they can be rotated.
# Usage: ./scripts/check-access-key-age.sh [MAX_AGE_DAYS]
set -euo pipefail

MAX_AGE_DAYS=${1:-90}
now=$(date +%s)
found=0

for user in $(aws iam list-users --query 'Users[].UserName' --output text); do
  while read -r key_id status created; do
    [[ -z "${key_id}" || "${status}" != "Active" ]] && continue
    age_days=$(( (now - $(date -d "${created}" +%s)) / 86400 ))
    if (( age_days > MAX_AGE_DAYS )); then
      echo "ROTATE: user=${user} key=${key_id} age=${age_days}d"
      found=1
    fi
  done < <(aws iam list-access-keys --user-name "$user" \
             --query 'AccessKeyMetadata[].[AccessKeyId,Status,CreateDate]' --output text)
done

(( found == 0 )) && echo "No active access keys older than ${MAX_AGE_DAYS} days."
exit 0
