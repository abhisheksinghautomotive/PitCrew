# Terraform Remote State Bootstrap Implementation Plan

> **For Claude:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task.

**Goal:** Create a versioned S3 bucket and a DynamoDB lock table to store and coordinate Terraform remote state securely and prevent corruption.

**Architecture:** Use a dedicated bootstrap configuration located in `terraform/bootstrap/` running with local state initially. Once resources are created, configure the S3 backend in `backend.tf` and run `terraform init -migrate-state` to migrate the bootstrap state into the newly created remote backend.

**Tech Stack:** Terraform 1.5+, AWS Provider 5.x.

---

## User Review Required

> [!IMPORTANT]
> The S3 bucket name is dynamically generated using the AWS Account ID (`pitcrew-tfstate-${account_id}`) to ensure global uniqueness without hardcoding.
> The DynamoDB table name is fixed to `pitcrew-tflock` per the issue requirements.
> AWS region is locked to `ap-south-1` as per global project constraints.

## Open Questions

None.

## Proposed Changes

### Component: Terraform Bootstrap

#### [NEW] [versions.tf](file:///Users/abhisheksingh/Desktop/PitCrew/terraform/bootstrap/versions.tf)
Declares the required Terraform and AWS provider versions, forcing region `ap-south-1`.

#### [NEW] [variables.tf](file:///Users/abhisheksingh/Desktop/PitCrew/terraform/bootstrap/variables.tf)
Defines environment variables and default tags.

#### [NEW] [main.tf](file:///Users/abhisheksingh/Desktop/PitCrew/terraform/bootstrap/main.tf)
Provisions:
1. `aws_s3_bucket` for remote state storage.
2. `aws_s3_bucket_versioning` to enable versioning.
3. `aws_s3_bucket_server_side_encryption_configuration` for encryption.
4. `aws_s3_bucket_public_access_block` to enforce private access.
5. `aws_dynamodb_table` named `pitcrew-tflock` with `LockID` as primary key.

#### [NEW] [outputs.tf](file:///Users/abhisheksingh/Desktop/PitCrew/terraform/bootstrap/outputs.tf)
Outputs bucket and lock table details.

#### [NEW] [backend.tf](file:///Users/abhisheksingh/Desktop/PitCrew/terraform/bootstrap/backend.tf)
Contains the commented-out or initially empty backend configuration, to be updated during the migration step.

---

### Task 1: Create Bootstrap files (versions, variables, main, outputs, backend)

**Files:**
- Create: [versions.tf](file:///Users/abhisheksingh/Desktop/PitCrew/terraform/bootstrap/versions.tf)
- Create: [variables.tf](file:///Users/abhisheksingh/Desktop/PitCrew/terraform/bootstrap/variables.tf)
- Create: [main.tf](file:///Users/abhisheksingh/Desktop/PitCrew/terraform/bootstrap/main.tf)
- Create: [outputs.tf](file:///Users/abhisheksingh/Desktop/PitCrew/terraform/bootstrap/outputs.tf)
- Create: [backend.tf](file:///Users/abhisheksingh/Desktop/PitCrew/terraform/bootstrap/backend.tf)

**Step 1: Write the files**
We will populate the files with standard, secure HCL definitions.

**Step 2: Run validate**
Run: `terraform -chdir=/Users/abhisheksingh/Desktop/PitCrew/terraform/bootstrap init` followed by `terraform -chdir=/Users/abhisheksingh/Desktop/PitCrew/terraform/bootstrap validate`
Expected: Success.

**Step 3: Run security scan**
Verify configuration with `tflint` if available.

### Task 2: Apply Local Bootstrap State and Migrate to S3 Remote Backend

**Files:**
- Modify: [backend.tf](file:///Users/abhisheksingh/Desktop/PitCrew/terraform/bootstrap/backend.tf)

**Step 1: Apply bootstrap locally**
Run: `terraform -chdir=/Users/abhisheksingh/Desktop/PitCrew/terraform/bootstrap apply -auto-approve`
Expected: Creates S3 bucket and DynamoDB table.

**Step 2: Configure backend.tf with S3 Backend**
Update `backend.tf` to point to the newly created bucket.

**Step 3: Migrate State**
Run: `terraform -chdir=/Users/abhisheksingh/Desktop/PitCrew/terraform/bootstrap init -migrate-state`
Expected: Prompts to migrate state to S3, completes successfully.

---

## Verification Plan

### Automated Tests
- `terraform validate` in `terraform/bootstrap/`
- `tflint` or similar lint checking if installed.

### Manual Verification
- Verify the resources exist in the AWS console or using AWS CLI:
  `aws s3api get-bucket-versioning --bucket pitcrew-tfstate-<account_id>`
  `aws dynamodb describe-table --table-name pitcrew-tflock`
