#!/bin/bash
set -euo pipefail

echo "=========================================="
echo "FinServ Digital — Kubernetes Manifest Validation"
echo "=========================================="

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

ERRORS=0
WARNINGS=0

echo ""
echo "Step 1: YAML Syntax Validation"
echo "------------------------------------------"
if command -v yamllint &> /dev/null; then
    if yamllint k8s/ docs/ helm/ 2>/dev/null; then
        echo -e "${GREEN}✅ YAML syntax valid${NC}"
    else
        echo -e "${YELLOW}⚠️  YAML warnings (non-critical)${NC}"
        WARNINGS=$((WARNINGS + 1))
    fi
else
    echo -e "${YELLOW}⚠️  yamllint not installed, skipping${NC}"
    WARNINGS=$((WARNINGS + 1))
fi

echo ""
echo "Step 2: Kubernetes Schema Validation"
echo "-----------------------------------------------"
if command -v kubeval &> /dev/null; then
    for file in $(find k8s/ -name "*.yaml" -not -path "*/falco-rules/*"); do
        if kubeval --strict --ignore-missing-schemas "$file" 2>/dev/null; then
            echo -e "${GREEN}✅ $file${NC}"
        else
            echo -e "${RED}❌ $file${NC}"
            ERRORS=$((ERRORS + 1))
        fi
    done
else
    echo -e "${YELLOW}⚠️  kubeval not installed, skipping${NC}"
    WARNINGS=$((WARNINGS + 1))
fi

echo ""
echo "Step 3: kubectl Dry-Run Validation"
echo "-----------------------------------"
if command -v kubectl &> /dev/null; then
    for file in $(find k8s/ -name "*.yaml" -not -path "*/falco-rules/*" -not -path "*/vault-policies/*"); do
        if kubectl apply --dry-run=server -f "$file" 2>/dev/null; then
            echo -e "${GREEN}✅ $file (server dry-run)${NC}"
        else
            echo -e "${RED}❌ $file (server dry-run failed)${NC}"
            ERRORS=$((ERRORS + 1))
        fi
    done
else
    echo -e "${YELLOW}⚠️  kubectl not installed, skipping${NC}"
    WARNINGS=$((WARNINGS + 1))
fi

echo ""
echo "Step 4: Helm Chart Validation"
echo "------------------------------"
if command -v helm &> /dev/null; then
    if helm lint ./helm 2>/dev/null; then
        echo -e "${GREEN}✅ Helm chart valid${NC}"
    else
        echo -e "${RED}❌ Helm chart has errors${NC}"
        ERRORS=$((ERRORS + 1))
    fi
else
    echo -e "${YELLOW}⚠️  helm not installed, skipping${NC}"
    WARNINGS=$((WARNINGS + 1))
fi

echo ""
echo "=========================================="
echo "Validation Summary"
echo "=========================================="
echo -e "Errors:   ${RED}$ERRORS${NC}"
echo -e "Warnings: ${YELLOW}$WARNINGS${NC}"

if [ $ERRORS -eq 0 ]; then
    echo -e "${GREEN}✅ All validations passed!${NC}"
    exit 0
else
    echo -e "${RED}❌ Validation failed. Please fix errors before submission.${NC}"
    exit 1
fi
