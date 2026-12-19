# AWS IAM Role-Based Access Control (RBAC)

![AWS](https://img.shields.io/badge/AWS-IAM-FF9900?logo=amazonaws&logoColor=white)
![Bash](https://img.shields.io/badge/Bash-AWS%20CLI-4EAA25?logo=gnubash&logoColor=white)
![License](https://img.shields.io/badge/license-MIT-blue)

A least-privilege access model for an AWS account, built with IAM groups and customer-managed JSON
policies and provisioned entirely with the AWS CLI. MFA is enforced by policy, old access keys are
flagged for rotation, and CloudTrail plus AWS Config record every privilege change.

## Architecture

```
                 ┌──────────────────────── AWS account ────────────────────────┐
                 │                                                             │
  IAM users ───► │  Admins ─────────► AdminPolicy (all actions, MFA required)  │
                 │  Developers ─────► DeveloperPolicy (EC2/Lambda/S3 dev-*)    │
                 │  ReadOnlyUsers ──► ReadOnlyPolicy (Describe/Get/List)       │
                 │        └── every group ──► EnforceMFAPolicy                 │
                 │                                                             │
                 │  CloudTrail (multi-region) ─┐                               │
                 │  AWS Config (all resources) ┴──► S3 audit bucket            │
                 └─────────────────────────────────────────────────────────────┘
```

## What's in the repo

```
policies/
├── admin-policy.json          # Full access, only when signed in with MFA
├── developer-policy.json      # Day-to-day dev work, limited to dev-* buckets and Environment=dev instances
├── read-only-policy.json      # Describe / Get / List on core services
└── enforce-mfa-policy.json    # Denies everything except MFA setup until the user signs in with MFA
scripts/
├── setup-iam.sh               # Creates policies and groups, attaches them, sets the password policy (idempotent)
├── check-access-key-age.sh    # Lists active access keys older than N days (default 90) for rotation
└── enable-auditing.sh         # Creates a private S3 bucket, a multi-region CloudTrail trail and an AWS Config recorder
```

## Design decisions

- **Groups, not per-user policies.** Permissions are attached only to groups, so moving someone between
  roles is a single `add-user-to-group` / `remove-user-from-group` call.
- **Least privilege for developers.** Developers can start and stop EC2 instances only when they are
  tagged `Environment=dev` (explicit `Deny` with `aws:ResourceTag`), and can write only to `dev-*` buckets.
- **MFA enforced in policy.** `enforce-mfa-policy.json` uses `NotAction` + `aws:MultiFactorAuthPresent`, so a
  new user can set up their MFA device and change their password, but nothing else, until they sign in with MFA.
- **Credential hygiene.** Account password policy: 14+ characters, 90-day expiry, last 5 passwords
  cannot be reused. `check-access-key-age.sh` flags keys older than 90 days.
- **Auditability.** CloudTrail log-file validation is on, and the audit bucket blocks all public access.

## How to run it

Prerequisites: AWS CLI v2 configured with an administrator profile, and `bash`.

```bash
# 1. Policies, groups, password policy
./scripts/setup-iam.sh

# 2. Add users to groups
aws iam create-user --user-name jane.dev
aws iam add-user-to-group --user-name jane.dev --group-name Developers

# 3. Turn on auditing (bucket name must be globally unique)
./scripts/enable-auditing.sh my-iam-audit-logs-123456 us-east-1

# 4. Check for keys that need rotating
./scripts/check-access-key-age.sh 90
```

## Verifying it works

- Sign in as a Developers user **without** MFA: every action except MFA setup returns `AccessDenied`.
- With MFA: `aws ec2 stop-instances` works on an `Environment=dev` instance and fails on any other.
- CloudTrail → Event history shows `AttachGroupPolicy`, `AddUserToGroup` and other IAM events.
- AWS Config → Resources shows the timeline of each IAM group and policy.

## Clean up

Detach the policies from the groups, delete the users, groups and policies, stop the Config recorder,
delete the trail, then empty and delete the audit bucket.

## License

MIT
