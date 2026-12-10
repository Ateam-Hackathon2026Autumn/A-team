# GitHub Actions からデプロイするための IAM ロール（参考実装）
#
# 何を作るか:
#   - GitHub の OIDC プロバイダー（AWS が「GitHub Actions が発行したトークン」を信用するための登録）
#   - デプロイ用のロール2つ: <project>-github-deploy-stg / <project>-github-deploy-prd
#
# なぜアクセスキーではなく OIDC か:
#   アクセスキーを GitHub の Secrets に置くと、漏れたときに期限なく使われ続ける。
#   OIDC では、ジョブが動くたびに数十分だけ有効な認証情報を AWS からもらう。GitHub に秘密の値を置かずに済む。
#
# 誰がこのロールを使えるか（下の trust）:
#   このリポジトリの、Environment が stg（または prd）のジョブだけ。
#   フォークしたリポジトリや、Environment を指定していないジョブ（PR のテストなど）は使えない。
#   prd の Environment 側で「v* のタグだけ」「承認者が必要」と設定すれば、本番に出せる条件を GitHub で絞れる。
#
# 何ができるか（下の permissions）:
#   アプリのリリースに必要な操作だけ。VPC・RDS・IAM などインフラを変える権限は持たせない。
#
# 使い方（1回だけ。ほかの root module と同じく、人が手元で apply する）:
#   1. dev・prod の環境を apply しておく（このファイルは、そこで作られるリソースの名前を参照する）
#   2. このフォルダで terraform init / apply（state の置き場所は、ほかと同じように backend を設定する）
#   3. terraform output の値を、GitHub の Environment（stg・prd）の Variables に登録する
#
# GitHub の環境名と AWS の環境名の対応:  stg → dev、prd → prod

provider "aws" {
  region              = var.aws_region
  allowed_account_ids = [var.aws_account_id]

  default_tags {
    tags = {
      Project   = var.project_name
      Component = "github-actions"
      ManagedBy = "Terraform"
    }
  }
}

locals {
  oidc_host = "token.actions.githubusercontent.com"

  # GitHub の Environment 名 → AWS 側の環境名。source はイメージのコピー元（prd は stg のイメージを使う）
  environments = {
    stg = { aws_environment = "dev", source = null }
    prd = { aws_environment = "prod", source = "dev" }
  }

  arn_prefix = {
    ecr = "arn:aws:ecr:${var.aws_region}:${var.aws_account_id}:repository"
    ecs = "arn:aws:ecs:${var.aws_region}:${var.aws_account_id}"
    iam = "arn:aws:iam::${var.aws_account_id}"
  }

  oidc_provider_arn = var.create_oidc_provider ? aws_iam_openid_connect_provider.github[0].arn : "${local.arn_prefix.iam}:oidc-provider/${local.oidc_host}"
}

resource "aws_iam_openid_connect_provider" "github" {
  count = var.create_oidc_provider ? 1 : 0

  url            = "https://${local.oidc_host}"
  client_id_list = ["sts.amazonaws.com"]
}

# ---------------------------------------------------------------- 誰が使えるか

data "aws_iam_policy_document" "trust" {
  for_each = local.environments

  statement {
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [local.oidc_provider_arn]
    }

    condition {
      test     = "StringEquals"
      variable = "${local.oidc_host}:aud"
      values   = ["sts.amazonaws.com"]
    }

    # ここが一番大事。sub（誰からの依頼か）を「このリポジトリの、この Environment のジョブ」に限定する。
    # この条件を付け忘れると、GitHub 上のどのリポジトリからでもこのロールを使えてしまう。
    condition {
      test     = "StringEquals"
      variable = "${local.oidc_host}:sub"
      values   = ["repo:${var.github_repository}:environment:${each.key}"]
    }
  }
}

resource "aws_iam_role" "deploy" {
  for_each = local.environments

  name               = "${var.project_name}-github-deploy-${each.key}"
  description        = "GitHub Actions deploy role for the ${each.key} environment"
  assume_role_policy = data.aws_iam_policy_document.trust[each.key].json
  # 1回のデプロイ（マイグレーション最大15分＋サービスの入れ替え）が収まる長さ
  max_session_duration = 3600
}

# ---------------------------------------------------------------- 何ができるか

data "aws_iam_policy_document" "permissions" {
  for_each = local.environments

  # --- イメージ（ECR）
  statement {
    sid       = "EcrLogin"
    actions   = ["ecr:GetAuthorizationToken"]
    resources = ["*"] # このアクションはリソースを指定できない
  }

  statement {
    sid = "EcrPushOwnRepository"
    actions = [
      "ecr:BatchCheckLayerAvailability",
      "ecr:BatchGetImage",
      "ecr:CompleteLayerUpload",
      "ecr:DescribeImages",
      "ecr:GetDownloadUrlForLayer",
      "ecr:InitiateLayerUpload",
      "ecr:PutImage",
      "ecr:UploadLayerPart",
    ]
    resources = ["${local.arn_prefix.ecr}/${var.project_name}-${each.value.aws_environment}/backend"]
  }

  # prd だけ: stg のイメージを読む（コピー元）。stg のリポジトリには書けない
  dynamic "statement" {
    for_each = each.value.source == null ? [] : [each.value.source]

    content {
      sid       = "EcrReadSourceRepository"
      actions   = ["ecr:BatchGetImage", "ecr:DescribeImages", "ecr:GetDownloadUrlForLayer"]
      resources = ["${local.arn_prefix.ecr}/${var.project_name}-${statement.value}/backend"]
    }
  }

  # --- タスク定義（ECS）
  statement {
    sid       = "EcsTaskDefinitions"
    actions   = ["ecs:DescribeTaskDefinition", "ecs:RegisterTaskDefinition"]
    resources = ["*"] # この2つはリソースを指定できない。悪用を防ぐのは下の PassRole の制限
  }

  # タスク定義には「このロールでコンテナを動かす」という指定が入る。
  # 渡せるロールをこの環境の2つに限定する（強い権限のロールを指定したタスクを勝手に動かせないように）
  statement {
    sid     = "PassOnlyThisEnvironmentsTaskRoles"
    actions = ["iam:PassRole"]
    resources = [
      "${local.arn_prefix.iam}:role/${var.project_name}-${each.value.aws_environment}-ecs-execution",
      "${local.arn_prefix.iam}:role/${var.project_name}-${each.value.aws_environment}-ecs-task",
    ]

    condition {
      test     = "StringEquals"
      variable = "iam:PassedToService"
      values   = ["ecs-tasks.amazonaws.com"]
    }
  }

  # --- マイグレーション（単発のタスク）
  statement {
    sid       = "EcsRunMigrationTask"
    actions   = ["ecs:RunTask"]
    resources = ["${local.arn_prefix.ecs}:task-definition/${var.project_name}-${each.value.aws_environment}-migration:*"]

    condition {
      test     = "ArnEquals"
      variable = "ecs:cluster"
      values   = ["${local.arn_prefix.ecs}:cluster/${var.project_name}-${each.value.aws_environment}"]
    }
  }

  statement {
    sid       = "EcsWatchTasks"
    actions   = ["ecs:DescribeTasks"]
    resources = ["${local.arn_prefix.ecs}:task/${var.project_name}-${each.value.aws_environment}/*"]
  }

  statement {
    sid       = "EcsListTasks"
    actions   = ["ecs:ListTasks"]
    resources = ["*"]

    condition {
      test     = "ArnEquals"
      variable = "ecs:cluster"
      values   = ["${local.arn_prefix.ecs}:cluster/${var.project_name}-${each.value.aws_environment}"]
    }
  }

  # --- サービスの更新
  statement {
    sid       = "EcsUpdateBackendService"
    actions   = ["ecs:DescribeServices", "ecs:UpdateService"]
    resources = ["${local.arn_prefix.ecs}:service/${var.project_name}-${each.value.aws_environment}/${var.project_name}-${each.value.aws_environment}-backend"]
  }

  # --- フロントエンド
  statement {
    sid       = "FrontendBucketList"
    actions   = ["s3:ListBucket"]
    resources = ["arn:aws:s3:::${var.project_name}-${each.value.aws_environment}-frontend-${var.aws_account_id}-${var.aws_region}"]
  }

  statement {
    sid       = "FrontendBucketObjects"
    actions   = ["s3:DeleteObject", "s3:GetObject", "s3:PutObject"]
    resources = ["arn:aws:s3:::${var.project_name}-${each.value.aws_environment}-frontend-${var.aws_account_id}-${var.aws_region}/*"]
  }

  statement {
    sid       = "FrontendInvalidateCache"
    actions   = ["cloudfront:CreateInvalidation"]
    resources = ["arn:aws:cloudfront::${var.aws_account_id}:distribution/${var.cloudfront_distribution_ids[each.key]}"]
  }
}

resource "aws_iam_role_policy" "deploy" {
  for_each = local.environments

  name   = "deploy"
  role   = aws_iam_role.deploy[each.key].id
  policy = data.aws_iam_policy_document.permissions[each.key].json
}
