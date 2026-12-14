# Pipeline OCR Serverless sur AWS (Terraform + Docker + Tesseract)

Architecture serverless evenementielle de traitement et d'extraction automatique de donnees sur cheques bancaires, entierement deployee en **Infrastructure as Code (Terraform)** sur `eu-west-3` (cout nul au repos, sans service IA payant).

## Architecture

1. **API Gateway HTTP (`POST /upload`)** -> `generate-upload-url` genere une URL pre-signee S3 et initialise la transaction (`PENDING`) dans DynamoDB.
2. **Amazon S3 (`cheques-images-s3storage`)** -> Le depot dans `uploads/` declenche `trigger-step-functions`.
3. **AWS Step Functions (`OCR-stepfunctions`)** orchestre 4 fonctions Lambda :
   - `check-validator-function` (Zip) : verifie le format et la taille du fichier.
   - `check-ocr-tesseract` (Conteneur Docker sur Amazon ECR) : pretraitement OpenCV (Upscaling x2 + CLAHE) + Tesseract OCR (`fra+eng`) + Regex.
   - `check-postprocessor-function` (Zip) : normalisation des champs (`amount_num`, `beneficiary`, `date`, `cmc7`) et calcul du score de confiance.
   - `check-saver-dynamodb` (Zip) : persistance dans **Amazon DynamoDB** (`cheques-transactions`) avec statut `PROCESSED`.
4. **API Gateway HTTP (`GET /cheques/{id}`)** -> `get-cheque-data` renvoie le JSON extrait pour pre-remplir le formulaire metier (`frontend/index.html`).

## Structure du projet

```text
.
├── terraform/
│   ├── versions.tf               # Provider AWS & Archive
│   ├── variables.tf              # Variables configurables
│   ├── terraform.tfvars.example  # Exemple de surcharge locale
│   ├── storage.tf                # S3 (CORS + encryption), DynamoDB, ECR (+ lifecycle), Budget
│   ├── iam.tf                    # Roles et politiques IAM (moindre privilege)
│   ├── lambdas.tf                # 6 Lambdas Zip (archive_file) + 1 Lambda Docker ECR + CloudWatch Logs
│   ├── stepfunctions.tf          # Machine a etats OCR-stepfunctions avec Retry
│   ├── api_gateway.tf            # HTTP API (POST /upload, GET /cheques/{id}, CORS, throttling)
│   └── outputs.tf                # URLs API, ECR, S3, DynamoDB, Step Functions
├── docker/
│   └── check-ocr-tesseract/
│       ├── Dockerfile            # Python 3.12 + Tesseract OCR + OpenCV
│       └── lambda_function.py    # Moteur OCR + extraction Regex
├── src/                          # Code source des 6 Lambdas Python Zip
├── scripts/
│   ├── deploy.sh                 # Deploiement automatise (AWS CloudShell / Linux / macOS)
│   ├── deploy.ps1                # Deploiement automatise (Windows PowerShell)
│   └── destroy.sh                # Nettoyage complet en une commande
└── frontend/
    └── index.html                # Interface web de test & pre-remplissage automatique
```

## Deploiement rapide

### Option A : AWS CloudShell / Linux / macOS
```bash
chmod +x scripts/deploy.sh scripts/destroy.sh
./scripts/deploy.sh
```

### Option B : Windows (PowerShell avec Terraform, AWS CLI et Docker Desktop)
```powershell
.\scripts\deploy.ps1
```

### Deploiement manuel pas-a-pas
```bash
cd terraform
terraform init

# 1. Creer d'abord le depot ECR pour pouvoir pousser l'image Docker
terraform apply -target=aws_ecr_repository.ocr_tesseract -auto-approve

# 2. Construire et pousser l'image Docker OCR
ECR_URL=$(terraform output -raw ecr_repository_url)
aws ecr get-login-password --region eu-west-3 | docker login --username AWS --password-stdin "${ECR_URL%/*}"
docker build --platform linux/amd64 --provenance=false -t check-ocr-tesseract ../docker/check-ocr-tesseract
docker tag check-ocr-tesseract:latest "${ECR_URL}:latest"
docker push "${ECR_URL}:latest"

# 3. Deployer le reste de l'infrastructure (Lambdas, Step Functions, S3, DynamoDB, API Gateway)
terraform apply -auto-approve
```

## Test rapide

1. Ouvrez `frontend/index.html` dans votre navigateur.
2. Collez l'URL `api_endpoint` affichee par `terraform output`.
3. Selectionnez une image de cheque : l'upload S3, l'execution Step Functions et le pre-remplissage s'enchainent automatiquement.

## Tout supprimer proprement

```bash
./scripts/destroy.sh
```
Le bucket S3 (`force_destroy = true`), le depot ECR (`force_delete = true`), les 7 groupes de logs CloudWatch, les roles IAM, DynamoDB, Step Functions et l'API Gateway sont integralement supprimes.
