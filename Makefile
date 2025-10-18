# ===============================
# Makefile - Azure AKS MVP (Terraform + FastAPI)
# ===============================

TF_DIR=./terraform
APP_NAME=fastapi-db

all: guard

fmt:
	cd $(TF_DIR) && terraform fmt -recursive

validate:
	cd $(TF_DIR) && terraform validate

init:
	cd $(TF_DIR) && terraform init

plan:
	cd $(TF_DIR) && terraform plan -out=tfplan

apply:
	cd $(TF_DIR) && terraform apply "tfplan"

destroy:
	cd $(TF_DIR) && terraform destroy -auto-approve

guard: fmt validate plan
	@echo "✅ Terraform fmt/validate/plan OK"

# Build & Push app image to ACR
build:
	# ACR login server is printed by terraform output
	ACR=$$(cd $(TF_DIR) && terraform output -raw acr_login_server); \
	docker build -t $$ACR/$(APP_NAME):v1 ./app

acr-login:
	ACR=$$(cd $(TF_DIR) && terraform output -raw acr_name); \
	az acr login -n $$ACR

push:
	ACR=$$(cd $(TF_DIR) && terraform output -raw acr_login_server); \
	docker push $$ACR/$(APP_NAME):v1

# Get kubeconfig for AKS
kubeconfig:
	AKS=$$(cd $(TF_DIR) && terraform output -raw aks_name); \
	RG=$$(cd $(TF_DIR) && terraform output -raw resource_group); \
	az aks get-credentials -n $$AKS -g $$RG --overwrite-existing

# Install ingress-nginx (Helm)
ingress:
	kubectl create namespace ingress-nginx || true
	helm repo add ingress-nginx https://kubernetes.github.io/ingress-nginx
	helm repo update
	helm upgrade --install ingress-nginx ingress-nginx/ingress-nginx \
	  --namespace ingress-nginx \
	  -f k8s/ingress-nginx-values.yaml

# Render k8s deployment from template using Terraform outputs + env password
render:
	chmod +x scripts/render_k8s.sh
	./scripts/render_k8s.sh

# Deploy app + service + ingress + DB init job
deploy:
	kubectl apply -f k8s/ns.yaml
	kubectl apply -f k8s/app/deployment.yaml
	kubectl apply -f k8s/app/service.yaml
	kubectl apply -f k8s/app/ingress.yaml
	kubectl apply -f k8s/app/db-init-job.yaml

.PHONY: fmt validate init plan apply destroy guard build push kubeconfig ingress deploy acr-login render
