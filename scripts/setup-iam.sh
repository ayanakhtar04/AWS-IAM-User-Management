#!/usr/bin/env bash
# Creates the RBAC groups, customer-managed policies and an example user per group.
# Usage: ./scripts/setup-iam.sh            (run from the repo root, AWS CLI configured as an admin)
set -euo pipefail

ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
echo "Using AWS account ${ACCOUNT_ID}"

create_policy() {   # name file
  local arn="arn:aws:iam::${ACCOUNT_ID}:policy/$1"
  if aws iam get-policy --policy-arn "$arn" >/dev/null 2>&1; then
    echo "Policy $1 already exists"
  else
    aws iam create-policy --policy-name "$1" --policy-document "file://policies/$2" >/dev/null
    echo "Created policy $1"
  fi
}

create_group() {    # name
  aws iam get-group --group-name "$1" >/dev/null 2>&1 || aws iam create-group --group-name "$1" >/dev/null
  echo "Group $1 ready"
}

create_policy AdminPolicy       admin-policy.json
create_policy DeveloperPolicy   developer-policy.json
create_policy ReadOnlyPolicy    read-only-policy.json
create_policy EnforceMFAPolicy  enforce-mfa-policy.json

for group in Admins Developers ReadOnlyUsers; do create_group "$group"; done

aws iam attach-group-policy --group-name Admins        --policy-arn "arn:aws:iam::${ACCOUNT_ID}:policy/AdminPolicy"
aws iam attach-group-policy --group-name Developers    --policy-arn "arn:aws:iam::${ACCOUNT_ID}:policy/DeveloperPolicy"
aws iam attach-group-policy --group-name ReadOnlyUsers --policy-arn "arn:aws:iam::${ACCOUNT_ID}:policy/ReadOnlyPolicy"
# Every group must use MFA before doing anything else
for group in Admins Developers ReadOnlyUsers; do
  aws iam attach-group-policy --group-name "$group" --policy-arn "arn:aws:iam::${ACCOUNT_ID}:policy/EnforceMFAPolicy"
done

# Password policy: long passwords, rotation every 90 days, no reuse
aws iam update-account-password-policy \
  --minimum-password-length 14 \
  --require-symbols --require-numbers --require-uppercase-characters --require-lowercase-characters \
  --max-password-age 90 --password-reuse-prevention 5

echo "Done. Add users with: aws iam create-user --user-name NAME && aws iam add-user-to-group --user-name NAME --group-name Developers"
