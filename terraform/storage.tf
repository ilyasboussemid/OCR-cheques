# ------------------------------------------------------------------------------
# Amazon S3 : Stockage des images de cheques
# ------------------------------------------------------------------------------
resource "aws_s3_bucket" "cheques_storage" {
  bucket        = var.s3_bucket_name
  force_destroy = true
}

resource "aws_s3_bucket_public_access_block" "cheques_storage" {
  bucket = aws_s3_bucket.cheques_storage.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_server_side_encryption_configuration" "cheques_storage" {
  bucket = aws_s3_bucket.cheques_storage.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_cors_configuration" "cheques_storage" {
  bucket = aws_s3_bucket.cheques_storage.id

  cors_rule {
    allowed_headers = ["*"]
    allowed_methods = ["PUT", "GET", "HEAD"]
    allowed_origins = ["*"]
    expose_headers  = ["ETag"]
    max_age_seconds = 3000
  }
}

resource "aws_s3_bucket_lifecycle_configuration" "cheques_storage" {
  bucket = aws_s3_bucket.cheques_storage.id

  rule {
    id     = "cleanup-old-uploads"
    status = "Enabled"

    filter {
      prefix = "uploads/"
    }

    expiration {
      days = 30
    }
  }
}

# ------------------------------------------------------------------------------
# Amazon DynamoDB : Persistance des donnees extraites
# ------------------------------------------------------------------------------
resource "aws_dynamodb_table" "cheques_transactions" {
  name         = var.dynamodb_table_name
  billing_mode = "PAY_PER_REQUEST"
  hash_key     = "transaction_id"

  attribute {
    name = "transaction_id"
    type = "S"
  }
}

# ------------------------------------------------------------------------------
# Amazon ECR : Registre prive pour le conteneur Docker OCR (Tesseract + OpenCV)
# ------------------------------------------------------------------------------
resource "aws_ecr_repository" "ocr_tesseract" {
  name                 = var.ecr_repository_name
  image_tag_mutability = "MUTABLE"
  force_delete         = true

  image_scanning_configuration {
    scan_on_push = false
  }
}

resource "aws_ecr_lifecycle_policy" "ocr_tesseract_cleanup" {
  repository = aws_ecr_repository.ocr_tesseract.name

  policy = jsonencode({
    rules = [
      {
        rulePriority = 1
        description  = "Conserver uniquement les 2 dernieres images pour rester sous le Free Tier ECR (500 Mo)"
        selection = {
          tagStatus   = "any"
          countType   = "imageCountMoreThan"
          countNumber = 2
        }
        action = {
          type = "expire"
        }
      }
    ]
  })
}

# ------------------------------------------------------------------------------
# AWS Budgets (Optionnel) : Alerte Zero depense
# ------------------------------------------------------------------------------
resource "aws_budgets_budget" "zero_spend" {
  count = var.enable_zero_spend_budget && var.budget_alert_email != "" ? 1 : 0

  name         = "${var.project_name}-zero-spend"
  budget_type  = "COST"
  limit_amount = "0.01"
  limit_unit   = "USD"
  time_unit    = "MONTHLY"

  notification {
    comparison_operator        = "GREATER_THAN"
    threshold                  = 100
    threshold_type             = "PERCENTAGE"
    notification_type          = "ACTUAL"
    subscriber_email_addresses = [var.budget_alert_email]
  }
}
