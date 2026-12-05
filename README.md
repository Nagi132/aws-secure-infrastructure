# AWS Secure Infrastructure with Terraform

A personal cloud security and Infrastructure as Code (IaC) project that provisions an event-driven, VPC-connected file-processing application on AWS. The focus is on network controls, workload identity, secure state management, and automated infrastructure validation rather than application complexity.

## Architecture

```mermaid
flowchart TB
    User[Developer / AWS CLI]
    GH[GitHub Actions]
    STS[AWS IAM / STS]
    State[(S3 remote Terraform state)]
    subgraph AWS["AWS · us-east-1"]
        Data[(S3 application bucket)]
        subgraph VPC["VPC · 10.0.0.0/16"]
            IGW[Internet gateway]
            PubRT[Public route table]
            PrivRT[Private route table]
            subgraph AZA["Availability Zone A"]
                PubA["Public · 10.0.1.0/24"]
                PrivA["Private · 10.0.11.0/24"]
            end
            subgraph AZB["Availability Zone B"]
                PubB["Public · 10.0.2.0/24"]
                PrivB["Private · 10.0.12.0/24"]
            end
            Lambda["Lambda · Python 3.12"]
            EP[S3 gateway endpoint]
            IGW --- PubRT
            PubRT --- PubA & PubB
            PrivRT --- PrivA & PrivB
            Lambda -. VPC attachment .-> PrivA & PrivB
            Lambda -->|HTTPS 443| PrivRT
            PrivRT --> EP
        end
        Role[Lambda execution role]
        Logs[CloudWatch Logs]
        Data -. S3 ObjectCreated event .-> Lambda
        EP -->|Read input / write output| Data
        Role -. Authorization .-> Lambda
        Lambda -. Service-managed logging .-> Logs
    end
    User -->|Authenticated upload| Data
    User -->|Terraform state and lock| State
    GH -->|OIDC token| STS
    STS -->|Temporary credentials| GH
```

The private subnets have no default internet route. Lambda accesses S3 through a gateway endpoint without a NAT gateway or public IP. Public subnets have an internet gateway route, but automatic public IP assignment is disabled. The diagram shows logical connectivity; S3 invokes Lambda through the AWS service plane, not through an inbound VPC connection.

### Application flow

1. Upload a UTF-8 `.txt` file to the S3 `input/` prefix.
2. An S3 event triggers the Lambda function.
3. Lambda reads the file using its execution role, converts its contents to uppercase, and writes it to `output/`.
4. CloudWatch records processing activity. The event prefix filter prevents output files from retriggering the function.

## Security controls

| Area | Implementation |
| --- | --- |
| Network | Two Availability Zones, separate public/private route tables, default security group with no ingress or egress rules |
| Workload access | Dedicated security group with no inbound rules and HTTPS egress limited to the regional S3 prefix list |
| Private connectivity | S3 gateway endpoint policy limited to the application bucket and selected S3 actions |
| IAM | Lambda can read `input/*` and write `output/*`; no object deletion permission is granted by its S3 policy |
| Storage | S3 public access blocks, SSE-S3 encryption, versioning, and a policy denying insecure transport for non-service principals |
| Terraform state | Separate encrypted, versioned S3 bucket; native S3 locking; destruction protection in bootstrap configuration |
| Federation | GitHub OIDC trust limited to a specific repository and branch; temporary AWS credentials, no stored AWS access keys |
| CI | Terraform formatting and validation, plus Checkov static security scanning |
| Logging | CloudWatch application logs with seven-day retention |

The Lambda execution role also uses the AWS-managed `AWSLambdaVPCAccessExecutionRole` for VPC networking and logging. Its S3 access is narrowly scoped; the managed policy's EC2 and logging permissions are broader than a fully custom production execution policy.

## Technology stack

Terraform · AWS VPC · S3 · Lambda · IAM · STS / OIDC · CloudWatch · Python / boto3 · GitHub Actions · Checkov

## Repository structure

```text
.
├── .github/workflows/
│   ├── aws-auth-test.yml       # Manual OIDC authentication test
│   └── terraform-ci.yml        # Formatting, validation and security scanning
├── bootstrap/
│   ├── main.tf                 # State bucket and its security controls
│   └── github-oidc.tf           # GitHub identity provider and IAM role
├── modules/network/            # Reusable VPC, subnet and routing module
├── lambda/handler.py            # File-processing application
├── backend.tf                  # S3 remote state configuration
├── main.tf                     # Providers and network module invocation
├── variables.tf                # Environment and network parameters
├── outputs.tf                  # Deployment outputs
├── moved.tf                    # Non-destructive network module migration
├── endpoints.tf                # S3 gateway endpoint
├── security.tf                 # Workload security group
├── storage.tf                  # Application bucket and security controls
├── iam.tf                      # Lambda execution role and policies
└── lambda.tf                   # Lambda, logs and S3 event notification
```

The configuration defines 29 managed resources in the main stack and seven in the separate bootstrap stack (36 total, excluding Terraform data sources and AWS-created dependent resources).

## Deployment

### Prerequisites

- Terraform 1.17.2 (the version used in this project), AWS CLI v2, and Git.
- An AWS account with authorized deployment permissions and temporary credentials. For local development, this lab used `aws login` with an MFA-enabled IAM user.
- An AWS region and Availability Zones matching the configuration (defaults: `us-east-1a` and `us-east-1b`).
- A billing budget alert. A budget sends notifications; it does not cap spending.

### 1. Authenticate locally

PowerShell example:

```powershell
aws login --profile terraform-lab
$env:AWS_PROFILE = "terraform-lab"
aws sts get-caller-identity
```

Use an authorized non-root identity. The profile name is local to the developer's computer.

### 2. Bootstrap the backend (new deployment only)

The repository currently contains deployment-specific settings. Before deploying to a different account or repository, update the GitHub OIDC subject in `bootstrap/github-oidc.tf` to match the trusted repository and branch. New repositories may use immutable owner/repository IDs in the subject. If an OIDC provider for GitHub already exists in the AWS account, reuse or import it rather than creating a duplicate.

```powershell
terraform -chdir=bootstrap init
terraform -chdir=bootstrap plan
terraform -chdir=bootstrap apply
terraform -chdir=bootstrap output -raw state_bucket_name
```

The bootstrap stack uses local state; protect and back it up outside Git. Set `bucket` in `backend.tf` to the newly created state bucket before initializing the main stack. For a different AWS account, also update the authentication workflow's role ARN using the bootstrap output `github_actions_role_arn`. Do not point a new deployment at someone else's state bucket.

Allow newly enabled S3 versioning to propagate before storing state (AWS recommends waiting 15 minutes).

### 3. Deploy the application infrastructure

From the repository root:

```powershell
terraform init
terraform fmt -check -recursive
terraform validate
terraform plan
terraform apply
terraform output
```

Review the plan before approving any changes. When migrating an existing local state to this backend, use `terraform init -migrate-state` after backing up the original state, rather than treating it as a fresh deployment.

### 4. Test the application

```powershell
$bucket = terraform output -raw data_bucket_name
$file = "test-$((Get-Date).ToString('yyyyMMddHHmmss')).txt"
"Hello from my secure AWS infrastructure!" | Set-Content -Encoding ascii $file
aws s3 cp $file "s3://$bucket/input/$file"
# After asynchronous processing completes:
aws s3 cp "s3://$bucket/output/$file" -
aws logs tail /aws/lambda/secure-lab-processor --since 10m --region us-east-1
Remove-Item $file
```

Expected result:

```text
HELLO FROM MY SECURE AWS INFRASTRUCTURE!
```

## GitHub Actions

Two independent workflows are implemented:

| Workflow | Purpose | Trigger |
| --- | --- | --- |
| AWS Authentication Test | Exchanges a GitHub OIDC token for temporary AWS credentials and calls `sts get-caller-identity` | Manual |
| Terraform CI | Checks formatting, validates the main and bootstrap configurations, and scans Terraform with Checkov | Push / PR to `master`, or manual |

The OIDC role is intentionally not granted infrastructure deployment permissions. CI does not require AWS credentials; Terraform plan/apply remain manual. This is automated CI and a federation proof of concept, not an automated deployment pipeline.

## Validation and security assessment

- Successfully deployed the VPC and demonstrated configuration drift detection and remediation.
- Refactored 13 existing network resource addresses into a reusable module without infrastructure recreation.
- Migrated 24 existing resources to encrypted remote S3 state with no infrastructure changes.
- Successfully authenticated GitHub Actions to AWS without permanent access keys.
- Verified end-to-end S3-triggered Lambda processing by retrieving the transformed output object.
- Hardened the default VPC security group and confirmed the corresponding Checkov check passed in the subsequent CI run.

### Checkov results

| Scan | Passed | Failed | Skipped |
| --- | ---: | ---: | ---: |
| Before default security group hardening | 72 | 17 | 0 |
| After hardening | 73 | 16 | 0 |

[Latest reviewed CI run](https://github.com/Nagi132/aws-secure-infrastructure/actions/runs/47491619854).

Checkov runs in reporting mode (`--soft-fail`), so a green workflow does not mean all security checks passed. These are static checks of Terraform, not a complete audit of the running AWS account. State locking is configured but concurrent lock contention has not been independently demonstrated. The successful application test does not independently prove all denied actions or network paths are blocked.

### Known limitations and deferred controls

| Checkov finding | Count | Rationale / future improvement |
| --- | ---: | --- |
| S3 KMS encryption | 2 | SSE-S3 is enabled; evaluate customer-managed keys and key policies for production |
| S3 cross-region replication | 2 | Single-region lab; add disaster recovery requirements and replication if needed |
| S3 access logging | 2 | Add dedicated access-log storage or appropriate audit logging |
| S3 lifecycle configuration | 2 | Define safe retention for data and state versions; avoid expiring active state |
| State bucket event notifications | 1 | Add operational monitoring and event handling if required |
| CloudWatch KMS encryption | 1 | Default service encryption is used; consider customer-managed KMS |
| CloudWatch one-year retention | 1 | Seven-day retention is intentional for the lab |
| Lambda X-Ray tracing | 1 | Distributed tracing deferred |
| Lambda concurrency limit | 1 | Account had only 10 unreserved concurrent executions; reserved concurrency was not configured |
| Lambda dead-letter queue | 1 | Add asynchronous failure handling for production reliability |
| Lambda code signing | 1 | Add trusted artifact signing and verification |
| VPC flow logging | 1 | Add network traffic logging and retention controls |
| **Total** | **16** | |

Other production enhancements include narrowly scoped deployment roles, CI deployment approval gates, pinned action revisions and scanner versions, secret scanning, and stronger application retry/idempotency handling. This project is a learning environment, not a production security certification or a claim of complete Zero Trust enforcement.

## Cost and cleanup

The design intentionally avoids NAT gateways, load balancers, paid interface endpoints, and continuously running compute. S3 storage (including old object versions), requests, Lambda invocations and CloudWatch logs may still incur charges.

To decommission the lab, back up the remote state and verify the account and region. Remove only this application's test objects, including their versions and delete markers, from the application bucket; `force_destroy = false` prevents automatic deletion of nonempty bucket contents. Review `terraform plan -destroy` and destroy the main stack before touching bootstrap. Keep the state bucket until the main stack is fully removed and state backups are secured. Bootstrap cleanup is deliberately separate: its bucket is protected by `prevent_destroy` and must not be removed until no deployment depends on it. Do not delete unrelated resources or shared OIDC providers.

## Project highlights

This project demonstrates declarative infrastructure deployment, configuration drift remediation, non-destructive module refactoring, remote state migration, identity federation, network and IAM defense in depth, and practical security finding triage.
