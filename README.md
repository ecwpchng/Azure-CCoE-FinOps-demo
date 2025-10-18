# Azure CCoE/Landing Zone MVP (Terraform + AKS + FastAPI + PostgreSQL)

這個最小可行範例（MVP）會用 Terraform 在 Azure 佈署：
- VNet/Subnets + NAT Gateway（穩定 Egress）
- Log Analytics（AKS Container Insights）
- ACR（容器映像倉庫）
- Storage Account + Blob 容器（示例用途）
- Azure Database for PostgreSQL Flexible Server（公網快速通）
- AKS（含 ACR 拉取權限）
- ingress-nginx（Public Load Balancer）
- FastAPI 範例服務（/health, /customers）→ 實際查 DB 回傳 JSON
- FinOps：Resource Group 月度 Budget（可延伸告警/Action Group）

> **注意**：為了 MVP 快速通，PostgreSQL 以 *允許所有 IP* 的 Firewall 規則啟動。上線前請改成 VNET 整合 + Private Endpoint + 嚴格網路控制。

## 需求
- Azure CLI (`az`) 已登入：`az login`
- Terraform >= 1.6
- Docker
- kubectl、Helm

## 快速啟動（從 0 到可查 DB）

```bash
# 1) 進專案
cd azure-ccoe-lz-mvp

# 2) Terraform 初始化與規劃（請先準備密碼）
export TF_VAR_db_admin_password='YourStrongP@ssw0rd!'
make init
make plan

# 3) 佈署基礎設施
make apply

# 4) 連 AKS kubeconfig
make kubeconfig

# 5) 裝 ingress-nginx（Public Load Balancer）
make ingress

# 6) 建 App 映像、登入 ACR、Push
make build
make acr-login
make push

# 7) 以 Terraform 輸出自動渲染 K8s Deployment（含 Secret）
#    你也可以使用 DB_ADMIN_PASSWORD 變數
export DB_ADMIN_PASSWORD="$TF_VAR_db_admin_password"
make render

# 8) 佈署 App + Service + Ingress + DB 初始化 Job
make deploy

# 9) 取得外網 IP
kubectl get svc -n ingress-nginx
# 看到：ingress-nginx-controller ... EXTERNAL-IP=<IP>

# 10) 驗證
curl http://<EXTERNAL-IP>/health
curl http://<EXTERNAL-IP>/customers
```

若成功，`/customers` 會回傳類似：
```json
{
  "count": 3,
  "items": [
    {"id":1, "name":"Acme Bank","tier":"gold"},
    {"id":2, "name":"Contoso Retail","tier":"silver"},
    {"id":3, "name":"Fabrikam Health","tier":"gold"}
  ]
}
```

## 清理
```bash
make destroy
```

## 擴充建議
- **安全**：PostgreSQL/Storage 加 Private Endpoint、AKS API Server Private、Ingress 換 AppGW + WAF
- **FinOps**：在 PR 階段跑 `terraform plan` + `infracost breakdown`；設定 Action Group + 成本告警
- **效能與彈性**：工作節點池、HPA、PDB、Pod Security 標準化

