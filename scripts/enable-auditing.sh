#!/usr/bin/env bash
# Turns on a multi-region CloudTrail trail and AWS Config recording so every IAM change is logged.
# Usage: ./scripts/enable-auditing.sh <globally-unique-bucket-name> [region]
set -euo pipefail

BUCKET=${1:?"bucket name required"}
REGION=${2:-us-east-1}
ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)

if [[ "$REGION" == "us-east-1" ]]; then
  aws s3api create-bucket --bucket "$BUCKET" --region "$REGION"
else
  aws s3api create-bucket --bucket "$BUCKET" --region "$REGION" \
    --create-bucket-configuration LocationConstraint="$REGION"
fi
aws s3api put-public-access-block --bucket "$BUCKET" \
  --public-access-block-configuration BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true

# Bucket policy that lets CloudTrail and AWS Config write their logs
cat > /tmp/audit-bucket-policy.json <<POLICY
{
  "Version": "2012-10-17",
  "Statement": [
    {"Sid": "AclCheck", "Effect": "Allow",
     "Principal": {"Service": ["cloudtrail.amazonaws.com", "config.amazonaws.com"]},
     "Action": "s3:GetBucketAcl", "Resource": "arn:aws:s3:::${BUCKET}"},
    {"Sid": "Write", "Effect": "Allow",
     "Principal": {"Service": ["cloudtrail.amazonaws.com", "config.amazonaws.com"]},
     "Action": "s3:PutObject", "Resource": "arn:aws:s3:::${BUCKET}/AWSLogs/${ACCOUNT_ID}/*",
     "Condition": {"StringEquals": {"s3:x-amz-acl": "bucket-owner-full-control"}}}
  ]
}
POLICY
aws s3api put-bucket-policy --bucket "$BUCKET" --policy file:///tmp/audit-bucket-policy.json

aws cloudtrail create-trail --name iam-audit-trail --s3-bucket-name "$BUCKET" \
  --is-multi-region-trail --include-global-service-events --enable-log-file-validation
aws cloudtrail start-logging --name iam-audit-trail

aws iam create-service-linked-role --aws-service-name config.amazonaws.com 2>/dev/null || true
aws configservice put-configuration-recorder \
  --configuration-recorder "name=default,roleARN=arn:aws:iam::${ACCOUNT_ID}:role/aws-service-role/config.amazonaws.com/AWSServiceRoleForConfig" \
  --recording-group allSupported=true,includeGlobalResourceTypes=true
aws configservice put-delivery-channel --delivery-channel "name=default,s3BucketName=${BUCKET}"
aws configservice start-configuration-recorder --configuration-recorder-name default

echo "CloudTrail and AWS Config are recording. Logs go to s3://${BUCKET}"
