data "aws_iam_policy_document" "lambda_assume_role" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["lambda.amazonaws.com"]
    }
  }
}

data "aws_iam_policy_document" "sfn_assume_role" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["states.amazonaws.com"]
    }
  }
}

# ------------------------------------------------------------------------------
# 1. Role Lambda : trigger-step-functions
# ------------------------------------------------------------------------------
resource "aws_iam_role" "trigger_sfn_role" {
  name               = "${var.project_name}-trigger-sfn-role"
  assume_role_policy = data.aws_iam_policy_document.lambda_assume_role.json
}

resource "aws_iam_role_policy_attachment" "trigger_sfn_logs" {
  role       = aws_iam_role.trigger_sfn_role.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
}

resource "aws_iam_role_policy" "trigger_sfn_start" {
  name = "AllowStartStepFunctions"
  role = aws_iam_role.trigger_sfn_role.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = ["states:StartExecution"]
        Resource = aws_sfn_state_machine.ocr_pipeline.arn
      }
    ]
  })
}

# ------------------------------------------------------------------------------
# 2. Role Lambda : check-validator-function & check-ocr-tesseract (Lecture S3)
# ------------------------------------------------------------------------------
resource "aws_iam_role" "ocr_s3_reader_role" {
  name               = "${var.project_name}-ocr-s3-reader-role"
  assume_role_policy = data.aws_iam_policy_document.lambda_assume_role.json
}

resource "aws_iam_role_policy_attachment" "ocr_s3_reader_logs" {
  role       = aws_iam_role.ocr_s3_reader_role.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
}

resource "aws_iam_role_policy" "ocr_s3_read_policy" {
  name = "AllowS3ReadCheques"
  role = aws_iam_role.ocr_s3_reader_role.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = ["s3:GetObject"]
        Resource = "${aws_s3_bucket.cheques_storage.arn}/*"
      }
    ]
  })
}

# ------------------------------------------------------------------------------
# 3. Role Lambda : check-postprocessor-function (Logs uniquement)
# ------------------------------------------------------------------------------
resource "aws_iam_role" "postprocessor_role" {
  name               = "${var.project_name}-postprocessor-role"
  assume_role_policy = data.aws_iam_policy_document.lambda_assume_role.json
}

resource "aws_iam_role_policy_attachment" "postprocessor_logs" {
  role       = aws_iam_role.postprocessor_role.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
}

# ------------------------------------------------------------------------------
# 4. Role Lambda : check-saver-dynamodb (Ecriture DynamoDB)
# ------------------------------------------------------------------------------
resource "aws_iam_role" "saver_dynamodb_role" {
  name               = "${var.project_name}-saver-dynamodb-role"
  assume_role_policy = data.aws_iam_policy_document.lambda_assume_role.json
}

resource "aws_iam_role_policy_attachment" "saver_dynamodb_logs" {
  role       = aws_iam_role.saver_dynamodb_role.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
}

resource "aws_iam_role_policy" "saver_dynamodb_put" {
  name = "AllowDynamoDBPutItem"
  role = aws_iam_role.saver_dynamodb_role.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = ["dynamodb:PutItem", "dynamodb:UpdateItem"]
        Resource = aws_dynamodb_table.cheques_transactions.arn
      }
    ]
  })
}

# ------------------------------------------------------------------------------
# 5. Role Lambda : generate-upload-url (Presigned PUT S3 + Init PENDING DynamoDB)
# ------------------------------------------------------------------------------
resource "aws_iam_role" "upload_url_role" {
  name               = "${var.project_name}-upload-url-role"
  assume_role_policy = data.aws_iam_policy_document.lambda_assume_role.json
}

resource "aws_iam_role_policy_attachment" "upload_url_logs" {
  role       = aws_iam_role.upload_url_role.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
}

resource "aws_iam_role_policy" "upload_url_permissions" {
  name = "AllowPresignedUploadAndInitRecord"
  role = aws_iam_role.upload_url_role.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = ["s3:PutObject"]
        Resource = "${aws_s3_bucket.cheques_storage.arn}/uploads/*"
      },
      {
        Effect   = "Allow"
        Action   = ["dynamodb:PutItem"]
        Resource = aws_dynamodb_table.cheques_transactions.arn
      }
    ]
  })
}

# ------------------------------------------------------------------------------
# 6. Role Lambda : get-cheque-data (Lecture DynamoDB)
# ------------------------------------------------------------------------------
resource "aws_iam_role" "get_cheque_data_role" {
  name               = "${var.project_name}-get-cheque-data-role"
  assume_role_policy = data.aws_iam_policy_document.lambda_assume_role.json
}

resource "aws_iam_role_policy_attachment" "get_cheque_data_logs" {
  role       = aws_iam_role.get_cheque_data_role.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
}

resource "aws_iam_role_policy" "get_cheque_data_read" {
  name = "AllowDynamoDBGetItem"
  role = aws_iam_role.get_cheque_data_role.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = ["dynamodb:GetItem"]
        Resource = aws_dynamodb_table.cheques_transactions.arn
      }
    ]
  })
}

# ------------------------------------------------------------------------------
# 7. Role AWS Step Functions (Invocation des 4 Lambdas du workflow)
# ------------------------------------------------------------------------------
resource "aws_iam_role" "stepfunctions_role" {
  name               = "${var.project_name}-stepfunctions-role"
  assume_role_policy = data.aws_iam_policy_document.sfn_assume_role.json
}

resource "aws_iam_role_policy" "stepfunctions_invoke_lambdas" {
  name = "AllowInvokePipelineLambdas"
  role = aws_iam_role.stepfunctions_role.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = ["lambda:InvokeFunction"]
        Resource = [
          aws_lambda_function.check_validator.arn,
          "${aws_lambda_function.check_validator.arn}:*",
          aws_lambda_function.check_ocr_tesseract.arn,
          "${aws_lambda_function.check_ocr_tesseract.arn}:*",
          aws_lambda_function.check_postprocessor.arn,
          "${aws_lambda_function.check_postprocessor.arn}:*",
          aws_lambda_function.check_saver_dynamodb.arn,
          "${aws_lambda_function.check_saver_dynamodb.arn}:*"
        ]
      }
    ]
  })
}
