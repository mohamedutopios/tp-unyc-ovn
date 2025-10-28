#!/bin/bash
# package-lab.sh - Créer des archives distribuables du lab

set -euo pipefail

GREEN='\033[0;32m'
BLUE='\033[0;34m'
YELLOW='\033[1;33m'
NC='\033[0m'

echo -e "${BLUE}📦 Packaging du Lab Troubleshooting OVN${NC}"
echo ""

# Créer le répertoire de travail
WORK_DIR="tp-troubleshooting-ovn"
mkdir -p "$WORK_DIR"

# ============================================================================
# ARCHIVE POUR LES APPRENANTS (sans corrigé)
# ============================================================================
echo -e "${YELLOW}📦 Création archive pour apprenants...${NC}"

cp lab-troubleshooting-setup.sh "$WORK_DIR/"
cp inject-problems.sh "$WORK_DIR/"
cp TP-README.md "$WORK_DIR/"
cp TP-Troubleshooting-Guide.md "$WORK_DIR/"
cp Quick-Reference-Card.md "$WORK_DIR/"

tar -czf tp-troubleshooting-ovn-apprenants.tar.gz "$WORK_DIR"

echo -e "${GREEN}✅ Archive créée : tp-troubleshooting-ovn-apprenants.tar.gz${NC}"
echo "   Contenu : Setup, injection, guides (SANS corrigé formateur)"
echo ""

# ============================================================================
# ARCHIVE COMPLÈTE POUR LE FORMATEUR (avec corrigé)
# ============================================================================
echo -e "${YELLOW}📦 Création archive complète formateur...${NC}"

cp TP-CORRIGE-FORMATEUR.md "$WORK_DIR/"
cp INDEX.md "$WORK_DIR/"

tar -czf tp-troubleshooting-ovn-formateur.tar.gz "$WORK_DIR"

echo -e "${GREEN}✅ Archive créée : tp-troubleshooting-ovn-formateur.tar.gz${NC}"
echo "   Contenu : Tout (avec corrigé et barème)"
echo ""

# Nettoyer
rm -rf "$WORK_DIR"

# Afficher les archives créées
echo -e "${BLUE}═══════════════════════════════════════════════════${NC}"
echo -e "${GREEN}📦 Archives créées :${NC}"
echo ""
ls -lh tp-troubleshooting-ovn-*.tar.gz
echo ""
echo -e "${YELLOW}📚 Distribution :${NC}"
echo "  - tp-troubleshooting-ovn-apprenants.tar.gz → Distribuer aux apprenants"
echo "  - tp-troubleshooting-ovn-formateur.tar.gz  → Réservé au formateur"
echo ""
echo -e "${YELLOW}📝 Extraction :${NC}"
echo "  tar -xzf tp-troubleshooting-ovn-apprenants.tar.gz"
echo "  cd tp-troubleshooting-ovn"
echo "  chmod +x *.sh"
echo "  ./lab-troubleshooting-setup.sh"
echo ""
