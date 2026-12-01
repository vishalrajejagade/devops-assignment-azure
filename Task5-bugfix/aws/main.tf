# FIXED version of the Task 5 snippet. See NOTES.md, Task 5.

variable "bucket_name" {
  description = "The single bucket roleC is allowed to use."
  type        = string
  default     = "acme-shared-data-111111111111"
}

data "aws_iam_policy_document" "roleC_trust" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRole"]

    # Fix 1: roleB is an IAM *role*, so its ARN is ...:role/roleB, not ...:user/roleB.
    principals {
      type        = "AWS"
      identifiers = ["arn:aws:iam::000000000000:role/roleB"]
    }
  }
}

resource "aws_iam_role" "roleC" {
  name               = "roleC"
  assume_role_policy = data.aws_iam_policy_document.roleC_trust.json
}

resource "aws_iam_role_policy" "roleC_s3" {
  name = "roleC-s3-access"
  role = aws_iam_role.roleC.id

  # Fix 2: scope s3:* to ONE bucket (the bucket ARN for bucket-level actions
  # and bucket/* for object-level actions) instead of Resource = "*".
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid    = "FullAccessToSingleBucket"
      Effect = "Allow"
      Action = "s3:*"

      Resource = [
        "arn:aws:s3:::${var.bucket_name}",
        "arn:aws:s3:::${var.bucket_name}/*",
      ]
    }]
  })
}
