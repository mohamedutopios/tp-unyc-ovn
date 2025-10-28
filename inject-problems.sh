#!/bin/bash
# inject-all-problems.sh - Injection automatique de TOUS les problèmes pour le TP troubleshooting

set -euo pipefail

GREEN='\033[0;32m'
BLUE='\033[0;34m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m'

echo -e "${BLUE}╔═══════════════════════════════════════════════════════════╗${NC}"
echo -e "${BLUE}║    💣 Injection de TOUS les problèmes                    ║${NC}"
echo -e "${BLUE}╚═══════════════════════════════════════════════════════════╝${NC}"
echo ""

# ============================================================================
# PROBLÈME 1 : Suppression du logical router
# ============================================================================
echo -e "${YELLOW}💣 Problème 1/3"

multipass exec control -- bash << 'EOF'
# Supprimer le logical router lr-main
sudo ovn-nbctl lr-del lr-main
EOF

echo -e "${RED}✓ Logical router supprimé${NC}"
echo ""

# ============================================================================
# PROBLÈME 2 : ACL qui bloque tout le trafic
# ============================================================================
echo -e "${YELLOW}💣 Problème 2/3 "

multipass exec control -- bash << 'EOF'
# Ajouter une ACL qui bloque tout le trafic sur ls-A
sudo ovn-nbctl acl-add ls-A from-lport 1000 'ip4' drop

# Ajouter une ACL qui bloque tout le trafic sur ls-B
sudo ovn-nbctl acl-add ls-B from-lport 1000 'ip4' drop
EOF

echo -e "${RED}✓ ACL restrictives ajoutées${NC}"
echo ""

# ============================================================================
# PROBLÈME 3 : Désynchronisation ovn-controller sur compute1
# ============================================================================
echo -e "${YELLOW}💣 Problème 3/3"

# Arrêter ovn-controller sur compute1
multipass exec compute1 -- sudo systemctl stop ovn-controller

echo "Attente 5 secondes..."
sleep 5

# Faire des modifications dans OVN pendant que compute1 est déconnecté
multipass exec control -- bash << 'EOF'
# Ajouter une ACL supplémentaire spécifique
sudo ovn-nbctl acl-add ls-A from-lport 2000 \
  'ip4.src==10.0.1.10 && ip4.dst==10.0.1.20 && icmp4' drop
EOF

# Redémarrer ovn-controller MAIS corrompre la connexion
multipass exec compute1 -- sudo bash << 'EOF'
# Modifier temporairement la configuration pour pointer vers une mauvaise DB
sudo ovs-vsctl set open_vswitch . external_ids:ovn-remote="tcp:192.0.2.1:6642"

# Démarrer avec mauvaise config
sudo systemctl start ovn-controller
EOF

echo -e "${RED}✓ ovn-controller désynchronisé sur compute1${NC}"
echo ""

# ============================================================================
# RÉSUMÉ DES PROBLÈMES INJECTÉS
# ============================================================================
echo -e "${RED}╔═══════════════════════════════════════════════════════════╗${NC}"
echo -e "${RED}║          💥 TOUS LES PROBLÈMES SONT INJECTÉS 💥          ║${NC}"
echo -e "${RED}╚═══════════════════════════════════════════════════════════╝${NC}"
echo ""

echo -e "${YELLOW}📋 Résumé des problèmes injectés :${NC}"
echo ""
echo -e "${RED}❌ Problème 1"
echo "   → Inter-subnet routing cassé"
echo "   → vmA1 ne peut plus joindre vmB1/vmB2"
echo ""
echo -e "${RED}❌ Problème 2"
echo "   → Même les communications intra-subnet"
echo ""
echo -e "${RED}❌ Problème 3"
echo "   → Connexion SB DB cassée"
echo ""
