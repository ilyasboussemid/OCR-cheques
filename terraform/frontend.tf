data "aws_caller_identity" "current" {}

locals {
  frontend_bucket_name = "cheques-ocr-frontend-${data.aws_caller_identity.current.account_id}"
  frontend_index_html = replace(
    file("${path.module}/../frontend/index.html"),
    "placeholder=\"https://xxxxxxxxxx.execute-api.eu-west-3.amazonaws.com\"",
    "value=\"${aws_apigatewayv2_api.cheque_ocr_api.api_endpoint}\""
  )
}

resource "aws_s3_bucket" "frontend" {
  bucket        = local.frontend_bucket_name
  force_destroy = true
}

resource "aws_s3_bucket_website_configuration" "frontend" {
  bucket = aws_s3_bucket.frontend.id

  index_document {
    suffix = "index.html"
  }

  error_document {
    key = "index.html"
  }
}

resource "aws_s3_bucket_public_access_block" "frontend" {
  bucket = aws_s3_bucket.frontend.id

  block_public_acls       = false
  block_public_policy     = false
  ignore_public_acls      = false
  restrict_public_buckets = false
}

resource "aws_s3_bucket_policy" "frontend_public_read" {
  bucket = aws_s3_bucket.frontend.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid       = "PublicReadGetObject"
        Effect    = "Allow"
        Principal = "*"
        Action    = ["s3:GetObject"]
        Resource  = "${aws_s3_bucket.frontend.arn}/*"
      }
    ]
  })

  depends_on = [aws_s3_bucket_public_access_block.frontend]
}

resource "aws_s3_object" "frontend_index" {
  bucket       = aws_s3_bucket.frontend.id
  key          = "index.html"
  content      = local.frontend_index_html
  content_type = "text/html; charset=utf-8"
  etag         = md5(local.frontend_index_html)
}

output "frontend_website_url" {
  description = "URL publique du frontend heberge en S3 Static Website"
  value       = "http://${aws_s3_bucket_website_configuration.frontend.website_endpoint}"
}