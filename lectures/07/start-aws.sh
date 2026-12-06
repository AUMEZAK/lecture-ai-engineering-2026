#!/usr/bin/env bash
set -euo pipefail

profile=lecture-practical-ai-engineering
export AWS_PAGER=""
command -v aws >/dev/null || { echo 'AWS CLI がありません。Codespace のコンテナを Rebuild してください。' >&2; exit 1; }
read -r -p '講座から割り当てられた12桁のAWSアカウントIDを入力してください: ' account
[[ "$account" =~ ^[0-9]{12}$ ]] || { echo '12桁の数字を確認してください。' >&2; exit 1; }

python3 - "$account" <<'PY'
import configparser
import os
from pathlib import Path
import sys

path = Path(os.environ.get("AWS_CONFIG_FILE", "~/.aws/config")).expanduser()
path.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
sections = {
    "sso-session aie-sso": {
        "sso_start_url": "https://d-9567b5c296.awsapps.com/start",
        "sso_region": "ap-northeast-1",
        "sso_registration_scopes": "sso:account:access",
    },
    "profile lecture-practical-ai-engineering": {
        "sso_session": "aie-sso",
        "sso_account_id": sys.argv[1],
        "sso_role_name": "Student",
        "region": "us-east-1",
        "output": "json",
    },
}
# Preserve unrelated profiles and comments; reject conflicting settings before writing.
import fcntl
with open(os.open(path, os.O_RDWR | os.O_CREAT, 0o600), "r+", encoding="utf-8") as config:
    fcntl.flock(config, fcntl.LOCK_EX)
    parser = configparser.RawConfigParser()
    parser.read_string(config.read())
    pending = []
    for section, values in sections.items():
        if parser.has_section(section):
            if any(parser.get(section, k, fallback="").rstrip("/") != v for k, v in values.items()):
                raise SystemExit(f"{section} の既存設定が教材指定と異なるため停止しました。")
        else:
            pending.append("\n[" + section + "]\n" + "".join(f"{k} = {v}\n" for k,v in values.items()))
    config.write("".join(pending))
PY

export AWS_PROFILE="$profile"
aws sso login --profile "$profile" --use-device-code --no-browser
identity=$(aws sts get-caller-identity --profile "$profile" --query '[Account,Arn]' --output text)
read -r actual_account arn <<< "$identity"
if [[ "$actual_account" != "$account" || "$arn" != *":assumed-role/AWSReservedSSO_Student_"* ]]; then
    echo '割り当てアカウントまたはStudentロールが一致しないため停止しました。' >&2
    exit 1
fi
echo 'AWSアカウントとStudentロールの一致を確認しました。'
aws bedrock-runtime converse --profile "$profile" --region us-east-1 \
    --model-id us.amazon.nova-lite-v1:0 \
    --messages '[{"role":"user","content":[{"text":"Hello"}]}]' \
    --query 'output.message.content[0].text' --output text
echo 'STEP 1 完了。指定モデルの応答を確認しました。'
