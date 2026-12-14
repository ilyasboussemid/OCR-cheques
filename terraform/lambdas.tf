locals {
  src_dir    = "${path.module}/../src"
  builds_dir = "${path.module}/.builds"
}

# ==============================================================================
# Packaging automatique des 6 fonctions Lambda Zip
# ==============================================================================
data "archive_file" "trigger_sfn" {
  type        = "zip"
  source_dir  = "${local.src_dir}/trigger-step-functions"
  output_path = "${local.builds_dir}/trigger-step-functions.zip"
}

data "archive_file" "check_validator" {
  type        = "zip"
  source_dir  = "${local.src_dir}/check-validator-function"
  output_path = "${local.builds_dir}/check-validator-function.zip"
}

data "archive_file" "check_postprocessor" {
  type        = "zip"
  source_dir  = "${local.src_dir}/check-postprocessor-function"
  output_path = "${local.builds_dir}/check-postprocessor-function.zip"
}

data "archive_file" "check_saver_dynamodb" {
  type        = "zip"
  source_dir  = "${local.src_dir}/check-saver-dynamodb"
  output_path = "${local.builds_dir}/check-saver-dynamodb.zip"
}

data "archive_file" "generate_upload_url" {
  type        = "zip"
  source_dir  = "${local.src_dir}/generate-upload-url"
  output_path = "${local.builds_dir}/generate-upload-url.zip"
}

data "archive_file" "get_cheque_data" {
  type        = "zip"
  source_dir  = "${local.src_dir}/get-cheque-data"
  output_path = "${local.builds_dir}/get-cheque-data.zip"
}

# ==============================================================================
# Groupes de logs CloudWatch (geres par Terraform pour un destroy propre)
# ==============================================================================
resource "aws_cloudwatch_log_group" "lambda_logs" {
  for_each = toset([
    "trigger-step-functions",
    "check-validator-function",
    "check-ocr-tesseract",
    "check-postprocessor-function",
    "check-saver-dynamodb",
    "generate-upload-url",
    "get-cheque-data"
  ])

  name              = "/aws/lambda/${each.value}"
  retention_in_days = var.log_retention_days
}

# ==============================================================================
# 1. Lambda : trigger-step-functions (Declenchee par S3 uploads/)
# ==============================================================================
resource "aws_lambda_function" "trigger_sfn" {
  function_name    = "trigger-step-functions"
  role             = aws_iam_role.trigger_sfn_role.arn
  handler          = "lambda_function.lambda_handler"
  runtime          = "python3.12"
  filename         = data.archive_file.trigger_sfn.output_path
  source_code_hash = data.archive_file.trigger_sfn.output_base64sha256
  timeout          = 15
  memory_size      = 128

  environment {
    variables = {
      STATE_MACHINE_ARN = aws_sfn_state_machine.ocr_pipeline.arn
    }
  }

  depends_on = [aws_cloudwatch_log_group.lambda_logs]
}

resource "aws_lambda_permission" "allow_s3_trigger" {
  statement_id  = "AllowExecutionFromS3Bucket"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.trigger_sfn.function_name
  principal     = "s3.amazonaws.com"
  source_arn    = aws_s3_bucket.cheques_storage.arn
}

resource "aws_s3_bucket_notification" "cheque_upload_trigger" {
  bucket = aws_s3_bucket.cheques_storage.id

  lambda_function {
    lambda_function_arn = aws_lambda_function.trigger_sfn.arn
    events              = ["s3:ObjectCreated:*"]
    filter_prefix       = "uploads/"
  }

  depends_on = [aws_lambda_permission.allow_s3_trigger]
}

# ==============================================================================
# 2. Lambda : check-validator-function (Etape 1 Step Functions)
# ==============================================================================
resource "aws_lambda_function" "check_validator" {
  function_name    = "check-validator-function"
  role             = aws_iam_role.ocr_s3_reader_role.arn
  handler          = "lambda_function.lambda_handler"
  runtime          = "python3.12"
  filename         = data.archive_file.check_validator.output_path
  source_code_hash = data.archive_file.check_validator.output_base64sha256
  timeout          = 15
  memory_size      = 128

  depends_on = [aws_cloudwatch_log_group.lambda_logs]
}

# ==============================================================================
# 3. Lambda : check-ocr-tesseract (Etape 2 Step Functions - Conteneur Docker ECR)
# ==============================================================================
resource "aws_lambda_function" "check_ocr_tesseract" {
  function_name = "check-ocr-tesseract"
  role          = aws_iam_role.ocr_s3_reader_role.arn
  package_type  = "Image"
  image_uri     = "${aws_ecr_repository.ocr_tesseract.repository_url}:${var.ocr_image_tag}"
  architectures = ["x86_64"]
  timeout       = 30
  memory_size   = 512

  environment {
    variables = {
      AWS_S3_REGION = var.aws_region
    }
  }

  depends_on = [aws_cloudwatch_log_group.lambda_logs]
}

# ==============================================================================
# 4. Lambda : check-postprocessor-function (Etape 3 Step Functions)
# ==============================================================================
resource "aws_lambda_function" "check_postprocessor" {
  function_name    = "check-postprocessor-function"
  role             = aws_iam_role.postprocessor_role.arn
  handler          = "lambda_function.lambda_handler"
  runtime          = "python3.12"
  filename         = data.archive_file.check_postprocessor.output_path
  source_code_hash = data.archive_file.check_postprocessor.output_base64sha256
  timeout          = 15
  memory_size      = 128

  depends_on = [aws_cloudwatch_log_group.lambda_logs]
}

# ==============================================================================
# 5. Lambda : check-saver-dynamodb (Etape 4 Step Functions)
# ==============================================================================
resource "aws_lambda_function" "check_saver_dynamodb" {
  function_name    = "check-saver-dynamodb"
  role             = aws_iam_role.saver_dynamodb_role.arn
  handler          = "lambda_function.lambda_handler"
  runtime          = "python3.12"
  filename         = data.archive_file.check_saver_dynamodb.output_path
  source_code_hash = data.archive_file.check_saver_dynamodb.output_base64sha256
  timeout          = 15
  memory_size      = 128

  environment {
    variables = {
      DYNAMODB_TABLE = aws_dynamodb_table.cheques_transactions.name
    }
  }

  depends_on = [aws_cloudwatch_log_group.lambda_logs]
}

# ==============================================================================
# 6. Lambda : generate-upload-url (API POST /upload)
# ==============================================================================
resource "aws_lambda_function" "generate_upload_url" {
  function_name    = "generate-upload-url"
  role             = aws_iam_role.upload_url_role.arn
  handler          = "lambda_function.lambda_handler"
  runtime          = "python3.12"
  filename         = data.archive_file.generate_upload_url.output_path
  source_code_hash = data.archive_file.generate_upload_url.output_base64sha256
  timeout          = 15
  memory_size      = 128

  environment {
    variables = {
      S3_BUCKET      = aws_s3_bucket.cheques_storage.bucket
      DYNAMODB_TABLE = aws_dynamodb_table.cheques_transactions.name
    }
  }

  depends_on = [aws_cloudwatch_log_group.lambda_logs]
}

# ==============================================================================
# 7. Lambda : get-cheque-data (API GET /cheques/{id})
# ==============================================================================
resource "aws_lambda_function" "get_cheque_data" {
  function_name    = "get-cheque-data"
  role             = aws_iam_role.get_cheque_data_role.arn
  handler          = "lambda_function.lambda_handler"
  runtime          = "python3.12"
  filename         = data.archive_file.get_cheque_data.output_path
  source_code_hash = data.archive_file.get_cheque_data.output_base64sha256
  timeout          = 15
  memory_size      = 128

  environment {
    variables = {
      DYNAMODB_TABLE = aws_dynamodb_table.cheques_transactions.name
    }
  }

  depends_on = [aws_cloudwatch_log_group.lambda_logs]
}
