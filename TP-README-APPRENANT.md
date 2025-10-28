# 🎓 TP Troubleshooting OVN - Lab Complet

Lab pratique de troubleshooting OVN avec 4 VMs, 3 cas de pannes réalistes et leurs solutions détaillées.

---

## 📦 Contenu du TP

| Fichier | Description |
|---------|-------------|
| **lab-troubleshooting-setup.sh** | Script de setup complet du lab (10-15 min) |
| **inject-problems.sh** | Script d'injection des 3 problèmes + reset |
| **TP-Troubleshooting-Guide.md** | Guide complet avec diagnostic et solutions |

---

## 🏗️ Topologie

```
                    CONTROL NODE
                   (ovn-nb, ovn-sb)
                         │
         ┌───────────────┴───────────────┐
         │                               │
    COMPUTE1                        COMPUTE2
    │                               │
    ├─ vmA1 (10.0.1.10) ◄───────────┼─ vmB1 (10.0.2.10)
    │  ls-A                         │  ls-B
    │                               │
    └─ vmA2 (10.0.1.20) ◄───────────┴─ vmB2 (10.0.2.20)
       ls-A                            ls-B
       
    Interconnexion via lr-main
```

**Connectivité attendue** :
- ✅ vmA1 ↔ vmA2 (intra-subnet)
- ✅ vmA1 ↔ vmB1 (inter-subnet, inter-compute)
- ✅ vmA2 ↔ vmB2 (inter-subnet, inter-compute)

---

## 🚀 Démarrage rapide

### 1. Setup du lab

```bash
chmod +x lab-troubleshooting-setup.sh
./lab-troubleshooting-setup.sh
```

**Durée** : 10-15 minutes  
**Résultat** : 3 VMs multipass + 4 namespaces + topologie OVN complète

---

### 2. Vérifier que tout fonctionne

```bash
# Test vmA1 → vmA2
multipass exec compute1 -- sudo ip netns exec vmA1 ping -c 2 10.0.1.20

# Test vmA1 → vmB1
multipass exec compute1 -- sudo ip netns exec vmA1 ping -c 2 10.0.2.10

# Voir la topologie
multipass exec control -- sudo ovn-nbctl show
```

Tous les tests doivent être ✅

---

### 3. Injecter un problème

```bash
chmod +x inject-problems.sh
./inject-problems.sh
```
---

## 📚 Commandes essentielles

### Topologie et état

```bash
# Vue logique
multipass exec control -- sudo ovn-nbctl show

# Vue physique
multipass exec control -- sudo ovn-sbctl show

# Liste des chassis
multipass exec control -- sudo ovn-sbctl chassis-list
```

### ACLs et routage

```bash
# Voir les ACLs
multipass exec control -- sudo ovn-nbctl acl-list ls-A

# Voir les routeurs
multipass exec control -- sudo ovn-nbctl lr-list

# Voir les routes
multipass exec control -- sudo ovn-nbctl lr-route-list lr-main
```

### Simulation

```bash
# Simuler un ping avec ovn-trace
multipass exec control -- sudo ovn-trace --summary ls-A \
  'inport == "vmA1" && ip4.src == 10.0.1.10 && ip4.dst == 10.0.2.10 && icmp4'
```

### Flows OpenFlow

```bash
# Tous les flows
multipass exec compute1 -- sudo ovs-ofctl dump-flows br-int

# Flows ACL (table 44)
multipass exec compute1 -- sudo ovs-ofctl dump-flows br-int table=44
```

### ovn-controller

```bash
# État du service
multipass exec compute1 -- sudo systemctl status ovn-controller

# Configuration
multipass exec compute1 -- sudo ovs-vsctl get open_vswitch . external_ids:ovn-remote

# Logs
multipass exec compute1 -- sudo journalctl -u ovn-controller -n 50
```

