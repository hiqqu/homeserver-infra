# 🛡️ Homeserver Infrastructure & Zero-Trust GitOps Portfolio

> Deklarative, hochsichere Hybrid-DMZ-Architektur auf Proxmox VE Basis mit Dual-Stack-Segmentierung, verschlüsseltem GitOps Secret-Management via Mozilla SOPS/age und Zero-Port-Forwarding Ingress.

![Architecture Status](https://img.shields.io/badge/Architecture-Phase%201%20Production-success?style=flat-square)
![Hypervisor](https://img.shields.io/badge/Proxmox%20VE-9.2-E57000?style=flat-square&logo=proxmox)
![OS](https://img.shields.io/badge/Debian-12%20Bookworm-A81D33?style=flat-square&logo=debian)
![Edge](https://img.shields.io/badge/Cloudflare%20Tunnel-Zero%20Trust-F38020?style=flat-square&logo=cloudflare)
![Proxy](https://img.shields.io/badge/Caddy-Reverse%20Proxy-1F88C0?style=flat-square&logo=caddy)
![Security](https://img.shields.io/badge/Secrets-SOPS%20%2B%20age-informational?style=flat-square)

---

## 1. Leitbild & Architekturüberblick

Dieses Repository bildet die vollständige Konfiguration und Dokumentation meines Bare-Metal-Homeservers ab. Das Design folgt modernen Enterprise-Paradigmen:

* **Strikte Trennung von Control-Plane & Public Ingress:**
  * **Control-Plane (Rein privat):** Der administrative Zugriff auf Proxmox VE (Port 8006), SSH-Konsolen und interne Managementschnittstellen erfolgt ausschließlich über einen verschlüsselten WireGuard-Tunnel (FRITZ!Box). **Kein einziger Administrationsport ist im Internet exponiert.**
  * **Public Ingress (Öffentlich):** Externe Webdienste werden über ausgehende **Cloudflare Tunnels (`cloudflared`)** bereitgestellt. Die private Telekom-Dual-Stack-IP (IPv4 und IPv6-Präfix) bleibt im weltweiten DNS unsichtbar und ist gegen DDoS geschützt. An der heimischen FRITZ!Box existieren **0 offene Portweiterleitungen**.
* **Kompensation fehlender Router-VLANs auf Hypervisor-Ebene:**
  * Da Standard-Consumer-Router (FRITZ!Box) keine echten 802.1Q-VLANs im LAN unterstützen, kapselt eine dedizierte **Debian-12-DMZ-VM** alle öffentlichen Dienste.
  * Eine strikte **Proxmox Dual-Stack-Firewall** auf der virtuellen Netzwerkschnittstelle unterbindet jegliches *Lateral Movement* in das private Heimnetzwerk sowohl für IPv4 (`192.168.178.0/24`) als auch für IPv6 (Telekom-Präfix & Link-Local `fe80::/10`).
* **Deklaratives GitOps & Secret-Hygiene:**
  * Keine GUI-Proxy-Klickwerkzeuge (wie Nginx Proxy Manager). Routing-Regeln werden als versionskontrolliertes `Caddyfile` gepflegt.
  * Alle Konfigurations-Secrets (API-Tokens, Passwörter) werden mit **Mozilla SOPS** und **age (X25519 / AES-256-GCM)** verschlüsselt direkt im Git-Repository versioniert.

---

## 2. Netzwerk- & Sicherheitsarchitektur

```mermaid
flowchart TD
    subgraph WAN ["Externes Netz"]
        client["&nbsp;&nbsp;&nbsp;Web-Besucher&nbsp;&nbsp;&nbsp;"]
        admin["&nbsp;&nbsp;&nbsp;Admin (Mobil)&nbsp;&nbsp;&nbsp;"]
    end

    subgraph Perimeter ["Perimeter Security"]
        cf_edge["&nbsp;&nbsp;&nbsp;Cloudflare Edge&nbsp;&nbsp;&nbsp;<br/>&nbsp;&nbsp;&nbsp;DDoS & Anycast TLS&nbsp;&nbsp;&nbsp;"]
        fb_wg["&nbsp;&nbsp;&nbsp;FRITZ!Box&nbsp;&nbsp;&nbsp;<br/>&nbsp;&nbsp;&nbsp;WireGuard VPN&nbsp;&nbsp;&nbsp;"]
    end

    subgraph Hypervisor ["Proxmox VE Host (192.168.178.222)"]
        pve_gui["&nbsp;&nbsp;&nbsp;Proxmox Web-UI&nbsp;&nbsp;&nbsp;<br/>&nbsp;&nbsp;&nbsp;Port 8006 & SSH&nbsp;&nbsp;&nbsp;"]
        pve_fw["&nbsp;&nbsp;&nbsp;Proxmox Firewall&nbsp;&nbsp;&nbsp;<br/>&nbsp;&nbsp;&nbsp;Drop: LAN-Subnetz&nbsp;&nbsp;&nbsp;<br/>&nbsp;&nbsp;&nbsp;Allow: WAN Gateway&nbsp;&nbsp;&nbsp;"]
        backup["&nbsp;&nbsp;&nbsp;VZDump Snapshots&nbsp;&nbsp;&nbsp;<br/>&nbsp;&nbsp;&nbsp;2 TB HDD (tägl. 02:00)&nbsp;&nbsp;&nbsp;"]
    end

    subgraph DMZ ["Isolierte DMZ-VM (192.168.178.68)"]
        c_tunnel["&nbsp;&nbsp;&nbsp;cloudflared Daemon&nbsp;&nbsp;&nbsp;<br/>&nbsp;&nbsp;&nbsp;(Ausgehender Tunnel)&nbsp;&nbsp;&nbsp;"]
        caddy["&nbsp;&nbsp;&nbsp;Caddy Reverse Proxy&nbsp;&nbsp;&nbsp;<br/>&nbsp;&nbsp;&nbsp;(Security-Header)&nbsp;&nbsp;&nbsp;"]
        apps["&nbsp;&nbsp;&nbsp;Docker Web Services&nbsp;&nbsp;&nbsp;<br/>&nbsp;&nbsp;&nbsp;(read-only, unprivileged)&nbsp;&nbsp;&nbsp;"]
    end

    subgraph LAN ["Privates Heimnetz"]
        lan_clients["&nbsp;&nbsp;&nbsp;Heimnetz-Clients&nbsp;&nbsp;&nbsp;<br/>&nbsp;&nbsp;&nbsp;192.168.178.0/24&nbsp;&nbsp;&nbsp;"]
    end

    %% Verbindungen
    client -->|HTTPS| cf_edge
    cf_edge <==>|Tunnel| c_tunnel
    c_tunnel --> caddy
    caddy --> apps

    admin ==>|WireGuard| fb_wg
    fb_wg -->|Web-UI & SSH| pve_gui
    fb_wg -->|SSH Key-Only| DMZ

    pve_fw -.->|Blockiert Lateral Movement| lan_clients
    DMZ -.->|Snapshot-Job| backup
```

---

## 3. Repository-Struktur

```text
├── .github/              # CI/CD Workflows & Renovate / Dependabot
├── .gitignore            # Strikte Ausschlussregeln für private Keys (*.key, *.pem) & .env
├── .sops.yaml            # SOPS-Verschlüsselungsregeln mit age Public-Key
├── ansible/              # Playbooks für reproduzierbares OS- & Host-Hardening
├── dmz-stack/            # Deklarative Compose- & Proxy-Konfigurationen
│   ├── Caddyfile         # Versionskontrolliertes Routing für den Reverse Proxy
│   ├── docker-compose.yml# Gehärteter Ingress- & Service-Stack
│   └── .env.example      # Vorlage für Umgebungsvariablen (Dummy-Werte)
├── docs/                 # Vertiefende Dokumentation & Architecture Decision Records
│   └── ADR.md            # Dokumentierte Architekturentscheidungen
├── scripts/              # Hilfsskripte für Backup-Verifikation & Deployment
└── secrets/              # Verschlüsselte Secret-Dateien (*.enc.yaml, *.enc.env)
```

---

## 4. Sicherheits- & Härtungsmaßnahmen

### 4.1 System- & SSH-Härtung (CIS Benchmark orientiert)
- **SSH Key-Only:** Authentifizierung ausschließlich über moderne `ed25519`-Schlüsselpaare.
- **Passwörter netzwerkweit deaktiviert:** `PasswordAuthentication no` und `KbdInteractiveAuthentication no` verhindern Brute-Force-Angriffe vollständig.
- **Root-Login gesperrt:** `PermitRootLogin no`. Administrativer Zugriff erfolgt per Least-Privilege-Prinzip über unprivilegierte Benutzer mit `sudo`.
- **Automatische Sicherheitsupdates:** `unattended-upgrades` installiert täglich kritische OS- und Kernel-Sicherheitspatches im Hintergrund.

### 4.2 Proxmox Dual-Stack-Firewall (Anti-Lateral-Movement)
Da am Internetanschluss echter Telekom-Dual-Stack (IPv4 & dynamisches IPv6-/56-Präfix) anliegt, muss eine DMZ zwingend protokollübergreifend isoliert werden:
- **IPv4 Sperre:** Ausgehende Pakete in das Subnetz `192.168.178.0/24` werden verworfen (`DROP`), mit Ausnahme von DNS- und Gateway-Traffic zur FRITZ!Box.
- **IPv6 Sperre:** Ausgehende Pakete in das lokale IPv6-Präfix sowie in das Link-Local-Subnetz `fe80::/10` werden geblockt.
- **Ergebnis:** Selbst bei einer vollständigen Kompromittierung eines Containers in der DMZ kann ein Angreifer nicht auf andere Geräte im privaten Heimnetz überspringen.

### 4.3 Container-Sicherheit & Least Privilege
Container innerhalb des `dmz-stack` werden nach Best Practices betrieben:
- Explizite User-Zuweisung (`user: "1000:1000"`), kein Container läuft als `root`.
- Drop von Linux-Capabilities: `cap_drop: [ALL]`.
- Schreibgeschützte Root-Dateisysteme: `read_only: true` mit gezielten `tmpfs`-Mounts für ephemere Verzeichnisse (`/tmp`, `/run`).
- Verhinderung von Privilege Escalation: `security_opt: [no-new-privileges:true]`.

---

## 5. Secret-Management mit Mozilla SOPS & age

Sämtliche Passwörter, Tokens und Zertifikate werden vor dem Git-Commit clientseitig verschlüsselt:

```bash
# Neues Secret verschlüsselt anlegen/bearbeiten:
sops secrets/cloudflare.enc.env

# Entschlüsseln für den lokalen Test:
sops -d secrets/cloudflare.enc.env
```

* **Verschlüsselungsstandard:** AES-256-GCM.
* **Public Key:** In `.sops.yaml` hinterlegt; darf gefahrlos öffentlich in Git stehen.
* **Private Key:** Liegt ausschließlich auf autorisierten Admin-Systemen und sicher gesichert im Passwort-Manager.

---

## 6. Disaster Recovery & Backup-Strategie

* **Vollständige Hypervisor-Snapshots:** Tägliche, unterbrechungsfreie Sicherung der gesamten DMZ-VM (`vzdump`) via ZSTD-Kompression auf die 2-TB-Backup-Festplatte (`HDD1`).
* **Aufbewahrungsrichtlinie (Retention):** `keep-last=7` stellt rollierend die letzten 7 Tage bereit und verhindert das Volllaufen des Speichers.
* **Recovery Time Objective (RTO):** Vollständiger Restore der virtuellen Maschine und aller Container innerhalb von **< 2 Minuten**.

---

## 7. Architecture Decision Records (ADRs)

Kurzbegründungen für getroffene Schlüsselentscheidungen (Details siehe [`docs/ADR.md`](docs/ADR.md)):

* **ADR-001 (Cloudflare Tunnel statt Portweiterleitung):** Verhindert Scans und DDoS auf die private Heim-IP; erfordert keine Dynamic-DNS-Skripte oder offene Router-Ports.
* **ADR-002 (Hypervisor-Firewall statt Hardware-VLAN-Switch):** Ermöglicht kompromisslose DMZ-Isolierung hinter bestehender Consumer-Router-Hardware ohne zusätzliche Hardwarekosten.
* **ADR-003 (Caddyfile statt GUI-Reverse-Proxy):** Deklarative Textkonfiguration ermöglicht GitOps, Code-Reviews und Versionskontrolle für alle Routing-Regeln.
* **ADR-004 (SOPS + age statt lokaler .env-Dateien):** Erlaubt die vollständige Versionierung des Stacks in öffentlichen Repositories bei 100 % mathematischer Geheimhaltung sensibler Daten.
