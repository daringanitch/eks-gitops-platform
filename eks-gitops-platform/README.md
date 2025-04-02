# EKS GitOps Platform with Flux, Istio, PostgreSQL & Komodor

This project bootstraps a production-ready Kubernetes platform on AWS using Terraform and Helm, with GitOps and service mesh integration.

---

## 🚀 Modules Overview

### ✅ `eks/`
- Provisions an AWS EKS Cluster
- Sets up managed node groups

### ✅ `flux/`
- Installs Flux v2 GitOps tooling
- Enables automated deployments from Git

### ✅ `istio/`
- Installs Istio base, control plane, and ingress gateway via Helm

### ✅ `postgres/`
- Deploys a PostgreSQL instance using Bitnami's Helm chart
- Includes persistent storage with PVC

### ✅ `komodor/`
- Deploys Komodor agent to monitor application behavior and surface changes

---

## 📦 Optional App Setup (Istio Ingress)

Add this app manifest under `kubernetes/test-app.yaml` (or Flux GitOps source):

```yaml
apiVersion: v1
kind: Namespace
metadata:
  name: app-namespace
---
apiVersion: apps/v1
kind: Deployment
metadata:
  name: test-app
  namespace: app-namespace
spec:
  replicas: 1
  selector:
    matchLabels:
      app: test-app
  template:
    metadata:
      labels:
        app: test-app
    spec:
      containers:
      - name: test-app
        image: hashicorp/http-echo
        args:
          - "-text=Hello from Istio"
        ports:
        - containerPort: 5678
---
apiVersion: v1
kind: Service
metadata:
  name: test-app
  namespace: app-namespace
spec:
  ports:
  - port: 80
    targetPort: 5678
  selector:
    app: test-app
---
apiVersion: networking.istio.io/v1beta1
kind: Gateway
metadata:
  name: test-gateway
  namespace: app-namespace
spec:
  selector:
    istio: ingressgateway
  servers:
  - port:
      number: 443
      name: https
      protocol: HTTPS
    tls:
      mode: SIMPLE
      credentialName: tls-secret
    hosts:
    - "example.com"
---
apiVersion: networking.istio.io/v1beta1
kind: VirtualService
metadata:
  name: test-app
  namespace: app-namespace
spec:
  hosts:
  - "example.com"
  gateways:
  - test-gateway
  http:
  - match:
    - uri:
        prefix: "/"
    route:
    - destination:
        host: test-app
        port:
          number: 80
```

---

## ⚙️ Terraform Bootstrap Steps

### 1. Configure AWS credentials:
```bash
export AWS_PROFILE=your-profile
export AWS_REGION=us-west-2
```

### 2. Initialize and apply
```bash
terraform init
terraform apply -auto-approve
```

> Repeat for each module (`eks/`, `flux/`, `istio/`, etc.)

---

## 🧪 CI/CD Pipeline Stub (GitHub Actions)

```yaml
name: Terraform Apply

on:
  push:
    branches:
      - main

jobs:
  terraform:
    runs-on: ubuntu-latest

    steps:
      - uses: actions/checkout@v3

      - name: Setup Terraform
        uses: hashicorp/setup-terraform@v2

      - name: Terraform Init and Apply
        run: |
          cd eks
          terraform init
          terraform apply -auto-approve
```

---

## ✅ Roadmap / Extras

- [ ] Add Cert-Manager & Let's Encrypt
- [ ] Enable mTLS and advanced Istio policies
- [ ] Include sealed-secrets or Vault for secret management
- [ ] Add ArgoCD dashboard (optional)
- [ ] Automate app deployment via Flux GitRepository & Kustomization

---

## 📬 Contact & Contributions
Feel free to open PRs or issues to expand this platform!
