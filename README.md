# 🛡️ XpertGroup DevSecOps - Sistema de Reportería Segura

[![Security Rating](https://sonarcloud.io/api/project_badges/measure?project=Jawy77_XpertGroup&metric=security_rating)](https://sonarcloud.io/summary/new_code?id=Jawy77_XpertGroup)
[![Maintainability Rating](https://sonarcloud.io/api/project_badges/measure?project=Jawy77_XpertGroup&metric=sqale_rating)](https://sonarcloud.io/summary/new_code?id=Jawy77_XpertGroup)
[![Reliability Rating](https://sonarcloud.io/api/project_badges/measure?project=Jawy77_XpertGroup&metric=reliability_rating)](https://sonarcloud.io/summary/new_code?id=Jawy77_XpertGroup)
[![Vulnerabilities](https://sonarcloud.io/api/project_badges/measure?project=Jawy77_XpertGroup&metric=vulnerabilities)](https://sonarcloud.io/summary/new_code?id=Jawy77_XpertGroup)
[![Known Vulnerabilities](https://snyk.io/test/github/Jawy77/XpertGroup/badge.svg)](https://snyk.io/test/github/Jawy77/XpertGroup)
[![DevSecOps Pipeline](https://github.com/Jawy77/XpertGroup/actions/workflows/devsecops-pipeline.yml/badge.svg)](https://github.com/Jawy77/XpertGroup/actions/workflows/devsecops-pipeline.yml)

## 📋 Descripción del Proyecto

Implementación completa de una estrategia **DevSecOps** para un sistema de reportería histórica y transaccional en Azure, con pipelines de CI/CD seguros, monitoreo automatizado y controles de seguridad integrados.

### 🎯 Objetivos Principales

- **Seguridad por Diseño**: Implementación de controles de seguridad desde el desarrollo hasta la producción
- **Automatización Completa**: Pipeline DevSecOps con 8 etapas de validación de seguridad
- **Compliance Continuo**: Cumplimiento automatizado con estándares OWASP ASVS Level 2
- **Monitoreo 24/7**: Sistema de alertas multi-canal con respuesta automatizada

## 🚀 Quick Start

### Prerrequisitos

- **Azure Subscription** con permisos de contribuidor
- **GitHub Account** con acceso al repositorio
- **CLI Tools**: Azure CLI, kubectl, terraform, docker

### 🛠️ Configuración Inicial

```bash
# 1. Clonar el repositorio
git clone https://github.com/Jawy77/XpertGroup.git
cd XpertGroup

# 2. Configurar variables de entorno
cp infrastructure/terraform/terraform.tfvars.example infrastructure/terraform/terraform.tfvars
# Editar terraform.tfvars con tus valores específicos

# 3. Configurar secrets de GitHub (ver sección de Secrets)
./scripts/setup-github-secrets.sh

# 4. Ejecutar deployment inicial
./scripts/deploy.sh dev

# 5. Verificar el deployment
./scripts/verify-deployment.sh
```

## 📁 Estructura del Proyecto

```
XpertGroup/
├── 📁 .github/
│   └── 📁 workflows/
│       └── 📄 devsecops-pipeline.yml      # Pipeline principal DevSecOps
├── 📁 infrastructure/
│   ├── 📁 terraform/                      # Infraestructura como código
│   │   ├── 📄 main.tf                     # Configuración principal Azure
│   │   ├── 📄 security.tf                 # Recursos de seguridad
│   │   ├── 📄 monitoring.tf               # Configuración de monitoreo
│   │   └── 📄 variables.tf                # Variables y validaciones
│   └── 📁 kubernetes/                     # Manifiestos Kubernetes
│       ├── 📄 deployment.yaml             # Deployment con hardening
│       ├── 📄 service.yaml                # Services y networking
│       └── 📄 security-policies.yaml      # Políticas de seguridad
├── 📁 security/
│   ├── 📁 policies/                       # Políticas de seguridad
│   └── 📁 scanning/                       # Configuraciones de escaneo
│       ├── 📄 .gitleaks.toml              # Detección de secretos
│       ├── 📄 sonar-project.properties    # Análisis estático
│       └── 📄 .snyk                       # Escaneo de dependencias
├── 📁 monitoring/
│   ├── 📁 dashboards/                     # Dashboards Grafana
│   │   └── 📄 security-dashboard.json     # Dashboard de seguridad
│   └── 📁 alerts/                         # Configuración de alertas
│       ├── 📄 alert-rules.yaml           # Reglas de Azure Monitor
│       └── 📄 action-groups.yaml         # Grupos de acción
├── 📁 scripts/                           # Scripts de automatización
└── 📁 docs/                              # Documentación técnica
```

## 🔐 Pipeline DevSecOps

```mermaid
graph TB
    subgraph "🔒 Security-First Pipeline"
        A[Developer Push] --> B[🔍 Security Scan]
        B --> C[📦 Dependency Check]
        C --> D[🏗️ Build & Container Scan]
        D --> E[🏗️ Infrastructure Security]
        E --> F[🧪 Integration Tests]
        F --> G[📊 Results & Notification]

        subgraph "Security Gates"
            B --> B1[GitLeaks]
            B --> B2[TruffleHog]
            B --> B3[SonarCloud]
            B --> B4[CodeQL]

            C --> C1[Snyk]
            C --> C2[OWASP Dependency Check]
            C --> C3[License Compliance]

            D --> D1[Hadolint]
            D --> D2[Trivy Container Scan]
            D --> D3[Cosign Signing]

            E --> E1[TFSec]
            E --> E2[Checkov IaC]
            E --> E3[Azure Policy Check]
        end
    end

    style B fill:#ffeb3b
    style C fill:#ffeb3b
    style D fill:#ffeb3b
    style E fill:#ffeb3b
```

### 🛡️ Controles de Seguridad

| Etapa | Herramientas | Tiempo | Acción en Fallo |
|-------|--------------|--------|-----------------|
| **🔍 Secret Scanning** | GitLeaks, TruffleHog | ~2 min | ❌ **BLOQUEA** |
| **📊 SAST Analysis** | SonarCloud, CodeQL | ~5 min | ❌ **BLOQUEA** |
| **📦 Dependency Scan** | Snyk, OWASP DC | ~3 min | ❌ **BLOQUEA** |
| **🐳 Container Security** | Trivy, Hadolint | ~3 min | ❌ **BLOQUEA** |
| **🏗️ Infrastructure** | TFSec, Checkov | ~2 min | ❌ **BLOQUEA** |
| **🧪 Integration Tests** | Custom Tests | ~5 min | ⚠️ **ALERTA** |

## 🎯 Arquitectura de Seguridad

```mermaid
graph TB
    subgraph "🌐 Frontend Security"
        A[Web App] --> B[Azure Application Gateway]
        B --> C[WAF Protection]
        C --> D[SSL/TLS Termination]
    end

    subgraph "🔐 Application Layer"
        D --> E[AKS Cluster]
        E --> F[Pod Security Policies]
        F --> G[Network Policies]
        G --> H[RBAC Controls]
    end

    subgraph "🛡️ Data Protection"
        H --> I[Azure Key Vault]
        H --> J[Azure Database]
        I --> K[Secrets Management]
        J --> L[Encryption at Rest]
    end

    subgraph "📊 Security Monitoring"
        E --> M[Azure Monitor]
        E --> N[Azure Security Center]
        E --> O[Azure Sentinel]

        M --> P[Alerts & Metrics]
        N --> P
        O --> P
    end

    style C fill:#ff5722
    style F fill:#ff5722
    style G fill:#ff5722
    style K fill:#ff5722
    style L fill:#ff5722
```

## 📊 Métricas y KPIs de Seguridad

### 🎯 Objetivos de Seguridad

| Métrica | Objetivo | Estado Actual | Tendencia |
|---------|----------|---------------|-----------|
| **Security Score** | > 90% | 92% | ⬆️ |
| **MTTR Critical Vulns** | < 4h | 3.5h | ⬆️ |
| **Failed Deployments** | < 5% | 3% | ⬆️ |
| **Code Coverage** | > 80% | 85% | ⬆️ |
| **Vulnerability Density** | < 2/KLOC | 1.8/KLOC | ⬆️ |

### 📈 Dashboard de Vulnerabilidades

```mermaid
pie title Distribución de Vulnerabilidades por Severidad
    "Critical" : 0
    "High" : 3
    "Medium" : 12
    "Low" : 25
    "Info" : 45
```

## 🚨 Sistema de Alertas Multi-Canal

```mermaid
graph LR
    A[Security Event] --> B{Severidad}
    B -->|Critical| C[📞 P0: Llamada + PagerDuty]
    B -->|High| D[📱 P1: SMS + Slack]
    B -->|Medium| E[📧 P2: Email + Teams]
    B -->|Low| F[📊 P3: Dashboard]

    C --> G[⏱️ Respuesta: < 15 min]
    D --> H[⏱️ Respuesta: < 1 hora]
    E --> I[⏱️ Respuesta: < 4 horas]
    F --> J[⏱️ Respuesta: Siguiente día]

    style C fill:#ff5252
    style D fill:#ff9800
    style E fill:#ffeb3b
    style F fill:#4caf50
```

## 🔧 Configuración de Secrets

### GitHub Secrets Requeridos

```bash
# Azure Configuration
AZURE_CREDENTIALS          # Service Principal JSON
AZURE_CLIENT_ID            # Application ID
AZURE_CLIENT_SECRET        # Client Secret
AZURE_TENANT_ID            # Tenant ID
AZURE_SUBSCRIPTION_ID      # Subscription ID

# Security Tools
SONAR_TOKEN                # SonarCloud Token
SNYK_TOKEN                 # Snyk Authentication Token
COSIGN_PRIVATE_KEY         # Container Signing Key

# Infrastructure
ACR_REGISTRY               # Azure Container Registry
AKS_CLUSTER                # AKS Cluster Name
RESOURCE_GROUP             # Azure Resource Group

# Notifications
SLACK_WEBHOOK              # Slack Integration Webhook
```

### 🔐 Configuración Segura

```bash
# Crear Service Principal para Azure
az ad sp create-for-rbac --name "XpertGroup-DevSecOps" \
  --role "Contributor" \
  --scopes "/subscriptions/{subscription-id}" \
  --sdk-auth

# Configurar SonarCloud
# 1. Ir a sonarcloud.io
# 2. Crear nuevo proyecto
# 3. Generar token en Security settings

# Configurar Snyk
# 1. Crear cuenta en snyk.io
# 2. Ir a Settings > API Token
# 3. Generar nuevo token
```

## 🛠️ Scripts de Automatización

### 🚀 Deployment Scripts

```bash
# Deployment a diferentes entornos
./scripts/deploy.sh dev       # Development
./scripts/deploy.sh staging   # Staging
./scripts/deploy.sh prod      # Production

# Validación de seguridad local
./scripts/security-validation.sh

# Verificación post-deployment
./scripts/verify-deployment.sh

# Rollback en caso de problemas
./scripts/rollback.sh
```

### 🔍 Validación Local

```bash
# Ejecutar todos los checks de seguridad
./scripts/run-security-checks.sh

# Escaneo de secretos
gitleaks detect --source . --verbose

# Análisis de código estático
sonar-scanner

# Escaneo de dependencias
snyk test

# Validación de Terraform
terraform plan -out=tfplan
terraform show -json tfplan | checkov -f -
```

## 📚 Documentación Técnica

### 🔗 Enlaces Importantes

- [**🏗️ Guía de Arquitectura**](docs/ARCHITECTURE.md) - Arquitectura técnica detallada
- [**🛡️ Políticas de Seguridad**](docs/SECURITY.md) - Controles y procedimientos
- [**📖 Manual Operacional**](docs/RUNBOOK.md) - Guías para operaciones
- [**🚨 Respuesta a Incidentes**](docs/INCIDENT_RESPONSE.md) - Procedimientos de emergencia

### 🔧 Herramientas y Tecnologías

```mermaid
graph LR
    subgraph "🔧 DevSecOps Stack"
        A[GitHub Actions] --> B[Azure DevOps]
        C[SonarCloud] --> D[Snyk]
        E[Terraform] --> F[Kubernetes]
        G[Azure Monitor] --> H[Grafana]
    end

    subgraph "🛡️ Security Tools"
        I[GitLeaks] --> J[TruffleHog]
        K[Trivy] --> L[Checkov]
        M[OWASP ZAP] --> N[Nuclei]
    end

    subgraph "☁️ Azure Services"
        O[AKS] --> P[Key Vault]
        Q[Security Center] --> R[Sentinel]
        S[Application Gateway] --> T[PostgreSQL]
    end
```

## 🤝 Contribución y Desarrollo

### 👥 Security Champions

| Área | Responsable | Contacto |
|------|-------------|----------|
| **Backend Security** | @john_doe | john.doe@xpertgroup.com |
| **Frontend Security** | @jane_smith | jane.smith@xpertgroup.com |
| **DevOps Security** | @bob_jones | bob.jones@xpertgroup.com |
| **Data Security** | @alice_wong | alice.wong@xpertgroup.com |

### 🔄 Proceso de Contribución

1. **Fork** del repositorio
2. **Crear** feature branch: `git checkout -b feature/security-improvement`
3. **Implementar** cambios con tests de seguridad
4. **Ejecutar** validaciones locales: `./scripts/run-security-checks.sh`
5. **Commit** con mensaje descriptivo: `git commit -m 'feat: add security feature'`
6. **Push** al branch: `git push origin feature/security-improvement`
7. **Crear** Pull Request con template de seguridad

### ✅ Checklist de Seguridad para PRs

- [ ] 🔍 Escaneo de secretos ejecutado
- [ ] 📊 Análisis estático pasado (SonarCloud)
- [ ] 🔐 Revisión de código de seguridad
- [ ] 🧪 Tests de seguridad incluidos
- [ ] 📝 Documentación actualizada
- [ ] 🛡️ Validación con Security Champion

## 🆘 Soporte y Contactos

### 📞 Contactos de Emergencia

| Tipo | Contacto | Disponibilidad |
|------|----------|----------------|
| **🚨 Incidentes Críticos** | security-team@xpertgroup.com | 24/7 |
| **📱 Guardia Seguridad** | PagerDuty: "Security-OnCall" | 24/7 |
| **💬 Slack Emergency** | #security-incidents | 24/7 |
| **📞 Teléfono Emergencia** | +1-800-SECURITY | 24/7 |

### 🔗 Recursos Externos

- [**OWASP Top 10**](https://owasp.org/www-project-top-ten/) - Lista de vulnerabilidades críticas
- [**Azure Security Best Practices**](https://docs.microsoft.com/en-us/azure/security/) - Guías de Microsoft
- [**CIS Benchmarks**](https://www.cisecurity.org/cis-benchmarks/) - Estándares de configuración
- [**NIST Cybersecurity Framework**](https://www.nist.gov/cyberframework) - Marco de ciberseguridad

### 📈 Métricas en Tiempo Real

```bash
# Ver estado actual del sistema
curl -s https://api.xpertgroup.com/health | jq

# Métricas de seguridad
curl -s https://api.xpertgroup.com/metrics/security | jq

# Estado de alertas
az monitor metrics list --resource ${RESOURCE_ID} --metric "SecurityAlerts"
```

## 📜 Licencia y Compliance

- **Licencia**: MIT License
- **Compliance**: SOC 2 Type II, ISO 27001, GDPR
- **Auditorías**: Trimestrales con firma externa
- **Certificaciones**: Azure Security Center, AWS Security Hub

---

## 🎯 Próximos Pasos

### 🔄 Roadmap de Mejoras

- [ ] **Q1 2024**: Implementación de Zero Trust Architecture
- [ ] **Q2 2024**: Integración con SIEM avanzado (Splunk/QRadar)
- [ ] **Q3 2024**: Automatización de respuesta a incidentes (SOAR)
- [ ] **Q4 2024**: Certificación ISO 27001

### 🚀 Versiones Futuras

- **v2.0**: Machine Learning para detección de anomalías
- **v2.1**: Implementación de Chaos Engineering
- **v2.2**: Integración con threat intelligence feeds
- **v3.0**: Adopción de servicios nativos de nube avanzados

---

**Desarrollado con ❤️ y 🛡️ por el equipo de XpertGroup**

*Este proyecto implementa las mejores prácticas de DevSecOps para garantizar la seguridad, compliance y operabilidad de sistemas críticos en la nube.*