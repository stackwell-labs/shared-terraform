variable "app_name" {
  description = "The Lambda function's name (rust-lambda-service's app_name). The role is <app_name>-lambda-role, its policy <app_name>-lambda-policy, and the logs grant is scoped to /aws/lambda/<app_name>."
  type        = string
}

variable "aws_region" {
  description = "AWS region. Used to scope the CloudWatch Logs IAM statements."
  type        = string
  default     = "us-east-1"
}

variable "extra_policy_statements" {
  description = "Additional IAM policy statements merged into the role's inline policy (e.g. DynamoDB, S3, KMS access). Each element is a statement object as it would appear in an IAM policy document's Statement array. Statements may differ in shape (one with a Condition beside one without, a list Resource beside a string one)."
  # `any`, not list(any): list(any) makes every element one object type, so a
  # statement with a Condition could not sit beside one without
  # (shared-terraform#28). The statements are only jsonencode'd, which takes a
  # tuple as is. The validation keeps what the list type used to promise.
  type    = any
  default = []

  validation {
    condition     = try(alltrue([for s in concat(var.extra_policy_statements, []) : can(keys(s))]), false)
    error_message = "extra_policy_statements must be a list of statement objects."
  }
}

variable "tags" {
  description = "Tags for the role."
  type        = map(string)
  default     = {}
}
