#!/bin/bash
# lab-troubleshooting-setup.sh - Setup complet du lab de troubleshooting OVN
# Topologie : 1 control + 2 computes avec 4 VMs (namespaces)

set -euo pipefail

GREEN='\033[0;32m'
BLUE='\033[0;34m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m'

echo -e "${BLUE}╔═══════════════════════════════════════════════════════════╗${NC}"
echo -e "${BLUE}║    🏗️  Setup Lab Troubleshooting OVN - 4 VMs             ║${NC}"
echo -e "${BLUE}╚═══════════════════════════════════════════════════════════╝${NC}"
echo ""

# ============================================================================
# ÉTAPE 1 : Créer les VMs Multipass
# ============================================================================
echo -e "${YELLOW}📦 Étape 1/9 : Création des VMs Multipass...${NC}"

# Control node
if ! multipass list | grep -q "control.*Running"; then
    echo "Création de control..."
    multipass launch --name control --cpus 2 --memory 2G --disk 10G 22.04
else
    echo "✓ control existe déjà"
fi

# Compute nodes
for node in compute1 compute2; do
    if ! multipass list | grep -q "$node.*Running"; then
        echo "Création de $node..."
        multipass launch --name $node --cpus 2 --memory 2G --disk 10G 22.04
    else
        echo "✓ $node existe déjà"
    fi
done

echo -e "${GREEN}✅ VMs créées${NC}"
echo ""

# ============================================================================
# ÉTAPE 2 : Installation OVN sur toutes les VMs
# ============================================================================
echo -e "${YELLOW}📦 Étape 2/9 : Installation OVN/OVS...${NC}"

for node in control compute1 compute2; do
    echo "Installation sur $node..."
    multipass exec $node -- bash << 'EOF'
sudo apt-get update -qq
sudo apt-get install -y openvswitch-switch openvswitch-common ovn-central ovn-host > /dev/null 2>&1
sudo systemctl enable --now openvswitch-switch
sudo systemctl enable --now ovn-central || true
sudo systemctl enable --now ovn-controller || true
EOF
done

echo -e "${GREEN}✅ Installation terminée${NC}"
echo ""

# ============================================================================
# ÉTAPE 3 : Configuration du control node (NB/SB databases)
# ============================================================================
echo -e "${YELLOW}🗄️  Étape 3/9 : Configuration control node...${NC}"

CONTROL_IP=$(multipass info control | grep IPv4 | awk '{print $2}')
echo "IP control: $CONTROL_IP"

multipass exec control -- bash << EOF
# Configurer OVN central
sudo ovs-vsctl set open_vswitch . \
  external_ids:ovn-remote="unix:/var/run/ovn/ovnsb_db.sock" \
  external_ids:ovn-encap-type=geneve \
  external_ids:ovn-encap-ip=$CONTROL_IP

# Configurer les DB pour écouter sur toutes les interfaces
sudo ovn-sbctl set-connection ptcp:6642:0.0.0.0
sudo ovn-nbctl set-connection ptcp:6641:0.0.0.0

# Redémarrer les services
sudo systemctl restart ovn-central
sudo systemctl restart ovn-controller
EOF

sleep 2
echo -e "${GREEN}✅ Control node configuré${NC}"
echo ""

# ============================================================================
# ÉTAPE 4 : Configuration des compute nodes
# ============================================================================
echo -e "${YELLOW}🖥️  Étape 4/9 : Configuration compute nodes...${NC}"

for node in compute1 compute2; do
    NODE_IP=$(multipass info $node | grep IPv4 | awk '{print $2}')
    echo "Configuration $node (IP: $NODE_IP)..."
    
    multipass exec $node -- bash << EOF
# Configurer OVN
sudo ovs-vsctl set open_vswitch . \
  external_ids:ovn-remote="tcp:$CONTROL_IP:6642" \
  external_ids:ovn-encap-type=geneve \
  external_ids:ovn-encap-ip=$NODE_IP \
  external_ids:system-id="$node"

# Redémarrer ovn-controller
sudo systemctl restart ovn-controller
EOF
done

sleep 3
echo -e "${GREEN}✅ Compute nodes configurés${NC}"
echo ""

# ============================================================================
# ÉTAPE 5 : Créer la topologie OVN logique
# ============================================================================
echo -e "${YELLOW}🌐 Étape 5/9 : Création topologie OVN...${NC}"

multipass exec control -- bash << 'EOF'
# Créer les logical switches
sudo ovn-nbctl ls-add ls-A
sudo ovn-nbctl ls-add ls-B

# Créer le logical router
sudo ovn-nbctl lr-add lr-main

# Connecter ls-A au routeur
sudo ovn-nbctl lrp-add lr-main lrp-ls-A 00:00:00:00:01:01 10.0.1.1/24
sudo ovn-nbctl lsp-add ls-A ls-A-lrp
sudo ovn-nbctl lsp-set-type ls-A-lrp router
sudo ovn-nbctl lsp-set-addresses ls-A-lrp router
sudo ovn-nbctl lsp-set-options ls-A-lrp router-port=lrp-ls-A

# Connecter ls-B au routeur
sudo ovn-nbctl lrp-add lr-main lrp-ls-B 00:00:00:00:02:01 10.0.2.1/24
sudo ovn-nbctl lsp-add ls-B ls-B-lrp
sudo ovn-nbctl lsp-set-type ls-B-lrp router
sudo ovn-nbctl lsp-set-addresses ls-B-lrp router
sudo ovn-nbctl lsp-set-options ls-B-lrp router-port=lrp-ls-B

# Créer les ports logiques pour les VMs
# vmA1 et vmA2 sur ls-A
sudo ovn-nbctl lsp-add ls-A vmA1
sudo ovn-nbctl lsp-set-addresses vmA1 "00:00:00:00:0A:01 10.0.1.10"

sudo ovn-nbctl lsp-add ls-A vmA2
sudo ovn-nbctl lsp-set-addresses vmA2 "00:00:00:00:0A:02 10.0.1.20"

# vmB1 et vmB2 sur ls-B
sudo ovn-nbctl lsp-add ls-B vmB1
sudo ovn-nbctl lsp-set-addresses vmB1 "00:00:00:00:0B:01 10.0.2.10"

sudo ovn-nbctl lsp-add ls-B vmB2
sudo ovn-nbctl lsp-set-addresses vmB2 "00:00:00:00:0B:02 10.0.2.20"
EOF

echo -e "${GREEN}✅ Topologie OVN créée${NC}"
echo ""

# ============================================================================
# ÉTAPE 6 : Créer les namespaces réseau sur compute1
# ============================================================================
echo -e "${YELLOW}🔧 Étape 6/9 : Création namespaces sur compute1 (vmA1, vmA2)...${NC}"

multipass exec compute1 -- sudo bash << 'EOF'
# Créer vmA1
sudo ip netns add vmA1
sudo ip link add vmA1-veth type veth peer name vmA1-ovs
sudo ip link set vmA1-veth netns vmA1
sudo ip netns exec vmA1 ip link set vmA1-veth up
sudo ip netns exec vmA1 ip addr add 10.0.1.10/24 dev vmA1-veth
sudo ip netns exec vmA1 ip link set vmA1-veth address 00:00:00:00:0A:01
sudo ip netns exec vmA1 ip route add default via 10.0.1.1
sudo ovs-vsctl add-port br-int vmA1-ovs
sudo ovs-vsctl set interface vmA1-ovs external_ids:iface-id=vmA1
sudo ip link set vmA1-ovs up

# Configurer DNS pour vmA1
sudo mkdir -p /etc/netns/vmA1
sudo bash -c 'echo "nameserver 8.8.8.8" > /etc/netns/vmA1/resolv.conf'

# Créer vmA2
sudo ip netns add vmA2
sudo ip link add vmA2-veth type veth peer name vmA2-ovs
sudo ip link set vmA2-veth netns vmA2
sudo ip netns exec vmA2 ip link set vmA2-veth up
sudo ip netns exec vmA2 ip addr add 10.0.1.20/24 dev vmA2-veth
sudo ip netns exec vmA2 ip link set vmA2-veth address 00:00:00:00:0A:02
sudo ip netns exec vmA2 ip route add default via 10.0.1.1
sudo ovs-vsctl add-port br-int vmA2-ovs
sudo ovs-vsctl set interface vmA2-ovs external_ids:iface-id=vmA2
sudo ip link set vmA2-ovs up

# Configurer DNS pour vmA2
sudo mkdir -p /etc/netns/vmA2
sudo bash -c 'echo "nameserver 8.8.8.8" > /etc/netns/vmA2/resolv.conf'
EOF

echo -e "${GREEN}✅ vmA1 et vmA2 créés sur compute1${NC}"
echo ""

# ============================================================================
# ÉTAPE 7 : Créer les namespaces réseau sur compute2
# ============================================================================
echo -e "${YELLOW}🔧 Étape 7/9 : Création namespaces sur compute2 (vmB1, vmB2)...${NC}"

multipass exec compute2 -- sudo bash << 'EOF'
# Créer vmB1
sudo ip netns add vmB1
sudo ip link add vmB1-veth type veth peer name vmB1-ovs
sudo ip link set vmB1-veth netns vmB1
sudo ip netns exec vmB1 ip link set vmB1-veth up
sudo ip netns exec vmB1 ip addr add 10.0.2.10/24 dev vmB1-veth
sudo ip netns exec vmB1 ip link set vmB1-veth address 00:00:00:00:0B:01
sudo ip netns exec vmB1 ip route add default via 10.0.2.1
sudo ovs-vsctl add-port br-int vmB1-ovs
sudo ovs-vsctl set interface vmB1-ovs external_ids:iface-id=vmB1
sudo ip link set vmB1-ovs up

# Configurer DNS pour vmB1
sudo mkdir -p /etc/netns/vmB1
sudo bash -c 'echo "nameserver 8.8.8.8" > /etc/netns/vmB1/resolv.conf'

# Créer vmB2
sudo ip netns add vmB2
sudo ip link add vmB2-veth type veth peer name vmB2-ovs
sudo ip link set vmB2-veth netns vmB2
sudo ip netns exec vmB2 ip link set vmB2-veth up
sudo ip netns exec vmB2 ip addr add 10.0.2.20/24 dev vmB2-veth
sudo ip netns exec vmB2 ip link set vmB2-veth address 00:00:00:00:0B:02
sudo ip netns exec vmB2 ip route add default via 10.0.2.1
sudo ovs-vsctl add-port br-int vmB2-ovs
sudo ovs-vsctl set interface vmB2-ovs external_ids:iface-id=vmB2
sudo ip link set vmB2-ovs up

# Configurer DNS pour vmB2
sudo mkdir -p /etc/netns/vmB2
sudo bash -c 'echo "nameserver 8.8.8.8" > /etc/netns/vmB2/resolv.conf'
EOF

echo -e "${GREEN}✅ vmB1 et vmB2 créés sur compute2${NC}"
echo ""

echo -e "${GREEN}✅ vmB1 et vmB2 créés sur compute2${NC}"
echo ""

# AJOUTER CETTE SECTION :
echo -e "${YELLOW}⏳ Attente de la programmation des flows OVN (10 sec)...${NC}"
sleep 10
echo ""

# ============================================================================
# ÉTAPE 8 : Installer des outils de test (OPTIMISÉ)

# ============================================================================
# ÉTAPE 8 : Installer des outils de test (OPTIMISÉ)
# ============================================================================
echo -e "${YELLOW}🛠️  Étape 8/9 : Installation outils de test...${NC}"

echo "Installation outils sur compute1..."
multipass exec compute1 -- sudo apt-get install -y iputils-ping curl netcat-openbsd python3 -qq

echo "Installation outils sur compute2..."
multipass exec compute2 -- sudo apt-get install -y iputils-ping curl netcat-openbsd python3 -qq

echo -e "${GREEN}✅ Outils installés${NC}"
echo ""

# ============================================================================
# ÉTAPE 9 : Tests de connectivité
# ============================================================================
echo -e "${YELLOW}🧪 Étape 9/9 : Tests de connectivité...${NC}"
echo ""

echo "Test 1: vmA1 (10.0.1.10) → vmA2 (10.0.1.20) [même subnet]"
if multipass exec compute1 -- sudo ip netns exec vmA1 ping -c 2 -W 2 10.0.1.20 > /dev/null 2>&1; then
    echo -e "${GREEN}✅ vmA1 → vmA2 : OK${NC}"
else
    echo -e "${RED}❌ vmA1 → vmA2 : ÉCHEC${NC}"
fi

echo ""
echo "Test 2: vmA1 (10.0.1.10) → vmB1 (10.0.2.10) [inter-subnet]"
if multipass exec compute1 -- sudo ip netns exec vmA1 ping -c 2 -W 2 10.0.2.10 > /dev/null 2>&1; then
    echo -e "${GREEN}✅ vmA1 → vmB1 : OK${NC}"
else
    echo -e "${RED}❌ vmA1 → vmB1 : ÉCHEC${NC}"
fi

echo ""
echo "Test 3: vmA2 (10.0.1.20) → vmB2 (10.0.2.20) [inter-subnet]"
if multipass exec compute1 -- sudo ip netns exec vmA2 ping -c 2 -W 2 10.0.2.20 > /dev/null 2>&1; then
    echo -e "${GREEN}✅ vmA2 → vmB2 : OK${NC}"
else
    echo -e "${RED}❌ vmA2 → vmB2 : ÉCHEC${NC}"
fi

echo ""
echo "Test 4: vmB1 (10.0.2.10) → vmA1 (10.0.1.10) [inter-subnet retour]"
if multipass exec compute2 -- sudo ip netns exec vmB1 ping -c 2 -W 2 10.0.1.10 > /dev/null 2>&1; then
    echo -e "${GREEN}✅ vmB1 → vmA1 : OK${NC}"
else
    echo -e "${RED}❌ vmB1 → vmA1 : ÉCHEC${NC}"
fi

echo ""
echo -e "${BLUE}╔═══════════════════════════════════════════════════════════╗${NC}"
echo -e "${BLUE}║             🎉 LAB SETUP TERMINÉ !                       ║${NC}"
echo -e "${BLUE}╚═══════════════════════════════════════════════════════════╝${NC}"
echo ""
echo -e "${YELLOW}📋 Topologie :${NC}"
echo "  compute1: vmA1 (10.0.1.10), vmA2 (10.0.1.20) sur ls-A"
echo "  compute2: vmB1 (10.0.2.10), vmB2 (10.0.2.20) sur ls-B"
echo "  Routeur: lr-main connecte ls-A et ls-B"
echo ""
echo -e "${YELLOW}📝 Commandes utiles :${NC}"
echo "  # Voir la topologie"
echo "  multipass exec control -- sudo ovn-nbctl show"
echo ""
echo "  # Tester depuis vmA1"
echo "  multipass exec compute1 -- sudo ip netns exec vmA1 ping 10.0.1.20"
echo "  multipass exec compute1 -- sudo ip netns exec vmA1 ping 10.0.2.10"
echo ""
echo "  # Voir les ACLs"
echo "  multipass exec control -- sudo ovn-nbctl acl-list ls-A"
echo ""