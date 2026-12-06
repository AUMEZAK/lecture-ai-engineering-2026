#!/usr/bin/env bash
# 第7回の配布手順に沿ってアプリ、state の順に削除する。
set -euo pipefail
umask 077
cd "$(dirname "$0")/../../simplechat/terraform"
export AWS_PROFILE=lecture-practical-ai-engineering AWS_REGION=us-east-1 AWS_PAGER=""
unset STATE_BUCKET SKIP_STATE_CHECK
account=$(aws sts get-caller-identity --query Account --output text)
role=$(aws sts get-caller-identity --query Arn --output text)
expected=$(aws configure get sso_account_id --profile "$AWS_PROFILE")
bucket="simplechat-tfstate-${account}-us-east-1"
[[ "$account" == "$expected" && "$role" == *":assumed-role/AWSReservedSSO_Student_"* ]] || { echo '講座の実行先と一致しません。'; exit 1; }
python3 - "$bucket" <<'PY'
import json,sys
from pathlib import Path
config=json.loads(Path('.terraform/terraform.tfstate').read_text())['backend']
if config['type'] != 's3' or config['config']['bucket'] != sys.argv[1] or config['config']['key'] != 'simplechat/terraform.tfstate':
    sys.exit('初回デプロイのstate保存先と一致しません。')
PY
[[ "$(terraform workspace show)" == default ]] || { echo '想定外のworkspaceです。'; exit 1; }
state=$(terraform state list)
if [[ -n "$state" ]]; then
    [[ "$(terraform output -raw cloudfront_distribution_id)" == E2I14W2NTF107P ]] || { echo '第7回の配信IDと一致しません。'; exit 1; }
    echo '削除対象を確認し、第7回の資源のみであれば yes を入力してください。'
    terraform destroy -no-color
fi
remaining=$(terraform state list)
[[ -z "$remaining" ]] || { echo '管理中の資源が残っています。'; exit 1; }
aws s3api head-bucket --bucket "$bucket" --expected-bucket-owner "$account"
# 他のstateやファイルが追記されている場合は、バケットごとの削除を中止する。
aws s3api list-object-versions --bucket "$bucket" --output json | python3 -c '
import json, sys
d=json.load(sys.stdin)
allowed={"simplechat/terraform.tfstate","simplechat/terraform.tfstate.tflock"}
if any(i["Key"] not in allowed for k in ("Versions","DeleteMarkers") for i in d.get(k,[])):
    sys.exit("第7回のstate以外のオブジェクトがあるため、バケットの削除を中止しました。")
'
../scripts/delete-state-bucket.sh
[[ ! -f backend.hcl ]] || { echo 'stateバケットの削除結果を確認できませんでした。'; exit 1; }
aws s3api wait bucket-not-exists --bucket "$bucket"
echo '第7回のTerraform stateが空であることと、stateバケットの削除を確認しました。'
