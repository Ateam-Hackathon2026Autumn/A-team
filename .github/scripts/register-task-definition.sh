#!/usr/bin/env bash
# タスク定義の「いちばん新しいリビジョン」を土台に、イメージだけを差し替えた新しいリビジョンを登録する。
# 登録したリビジョンの ARN を標準出力に出す。
#
#   使い方: register-task-definition.sh <タスク定義のファミリー名> <イメージの URI>
#
# 環境変数・CPU・メモリ・ロールなどは Terraform が管理している。ここで変えるのはイメージだけ。
# Terraform でそれらを変えると新しいリビジョンができるので、次のデプロイからその内容が土台になる。
set -euo pipefail

family="$1"
image="$2"

# describe の結果には、登録のときには渡せない項目（ARN・リビジョン番号・登録日時など）が含まれるので取り除く
definition=$(aws ecs describe-task-definition --task-definition "$family" \
  --query taskDefinition --output json |
  jq --arg image "$image" '
    del(.taskDefinitionArn, .revision, .status, .requiresAttributes, .compatibilities,
        .registeredAt, .registeredBy, .deregisteredAt)
    | .containerDefinitions |= map(.image = $image)
  ')

aws ecs register-task-definition --cli-input-json "$definition" \
  --query taskDefinition.taskDefinitionArn --output text
