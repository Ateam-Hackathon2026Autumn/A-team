variable "aws_region" {
  description = "デプロイ先の AWS リージョン。"
  type        = string
  default     = "ap-northeast-1"
}

variable "aws_account_id" {
  description = "対象の AWS アカウント ID。誤ったアカウントへの apply を防ぎます。"
  type        = string

  validation {
    condition     = can(regex("^[0-9]{12}$", var.aws_account_id))
    error_message = "aws_account_id must contain exactly 12 digits."
  }
}

variable "project_name" {
  description = "リソース名の先頭に付くプロジェクト名（ほかの root module と同じ値）。"
  type        = string
  default     = "a-team"
}

variable "github_repository" {
  description = "デプロイを許可する GitHub リポジトリ（owner/repo）。ここに書いたリポジトリ以外からはロールを使えません。"
  type        = string
  default     = "Ateam-Hackathon2026Autumn/A-team"
}

variable "create_oidc_provider" {
  description = "GitHub の OIDC プロバイダーを作るか。同じ AWS アカウントにすでにあるなら false（1アカウントに1つしか作れません）。"
  type        = bool
  default     = true
}

variable "cloudfront_distribution_ids" {
  description = "キャッシュの削除を許可する CloudFront のディストリビューション ID（各環境の terraform output frontend_distribution_id）。"
  type = object({
    stg = string
    prd = string
  })
}
