#!/usr/bin/env bash
# 第7回の STEP 2–3。変更計画を表示したところで終了する。
set -euo pipefail
umask 077
cd "$(dirname "$0")/../.."
export AWS_PROFILE=lecture-practical-ai-engineering AWS_REGION=us-east-1 AWS_PAGER=""
expected=$(aws configure get sso_account_id --profile "$AWS_PROFILE")
identity=$(aws sts get-caller-identity --query '[Account,Arn]' --output text)
read -r account arn <<< "$identity"
if [[ ! "$expected" =~ ^[0-9]{12}$ || "$expected" != "$account" || "$arn" != *":assumed-role/AWSReservedSSO_Student_"* ]]; then
    echo '講座のアカウントとStudentロールを確認してください。' >&2
    exit 1
fi
dir=simplechat/terraform
if [[ ! -e "$dir/terraform.tfvars" ]]; then
    read -r -p 'チャットの招待メールを受け取るご自身のメールアドレス: ' email
    python3 - "$dir/terraform.tfvars" "$account" "$email" <<'PY'
import json
import re
import sys
path, account, email = sys.argv[1:]
if not re.fullmatch(r"[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}", email):
    sys.exit("メールアドレスを確認してください。")
with open(path, "x") as out:
    out.write(f"allowed_account_ids = {json.dumps([account])}\n")
    out.write(f"allowed_emails      = {json.dumps([email])}\n")
PY
else
    echo '既存の terraform.tfvars を使用します。'
fi
./simplechat/scripts/setup-state-bucket.sh
(cd simplechat/frontend && npm ci && npm run build)
cd "$dir"
terraform init -backend-config=backend.hcl
terraform fmt -check
terraform validate
terraform plan -out=day7.tfplan
