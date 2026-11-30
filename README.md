# 🛡️ Homeserver Infrastructure & Zero-Trust GitOps Portfolio

> Deklarative, hochsichere Hybrid-DMZ-Architektur auf Proxmox VE Basis mit Dual-Stack-Segmentierung, verschlüsseltem GitOps Secret-Management via Mozilla SOPS/age, automatisiertem 3-2-1 Disaster Recovery und Out-of-Band Push-Monitoring.

![Architecture Status](https://img.shields.io/badge/Architecture-Phase%201%20Production-success?style=flat-square)
![Hypervisor](https://img.shields.io/badge/Proxmox%20VE-9.2-E57000?style=flat-square&logo=proxmox)
![OS](https://img.shields.io/badge/Debian-12%20Bookworm-A81D33?style=flat-square&logo=debian)
![Edge](https://img.shields.io/badge/Cloudflare%20Tunnel-Zero%20Trust-F38020?style=flat-square&logo=cloudflare)
![Proxy](https://img.shields.io/badge/Caddy-Reverse%20Proxy-1F88C0?style=flat-square&logo=caddy)
![Security](https://img.shields.io/badge/Secrets-SOPS%20%2B%20age-informational?style=flat-square)
![Backup](https://img.shields.io/badge/Backup-3--2--1%20Restic%20%2B%20Rclone-blue?style=flat-square)
![Monitoring](https://img.shields.io/badge/Monitoring-Uptime%20Kuma%20%2B%20ntfy-green?style=flat-square)

---

## 1. Leitbild & Architekturüberblick

Dieses Repository bildet die vollständige Konfiguration und Dokumentation meines Bare-Metal-Homeservers ab. Das Design folgt modernen Enterprise-Paradigmen:

* **Strikte Trennung von Control-Plane & Public Ingress:**
  * **Control-Plane (Rein privat):** Der administrative Zugriff auf Proxmox VE (Port 8006), SSH-Konsolen und interne Managementschnittstellen erfolgt ausschließlich über einen verschlüsselten WireGuard-Tunnel (FRITZ!Box). **Kein einziger Administrationsport ist im Internet exponiert.**
  * **Public Ingress (Öffentlich):** Externe Webdienste werden über ausgehende **Cloudflare Tunnels (`cloudflared`)** bereitgestellt. Die private Telekom-Dual-Stack-IP (IPv4 und IPv6-Präfix) bleibt im weltweiten DNS unsichtbar und ist gegen DDoS geschützt. An der heimischen FRITZ!Box existieren **0 offene Portweiterleitungen**. Nicht-öffentliche Web-Endpunkte (z. B. `gate.weber-infra.de`) werden zusätzlich durch **Cloudflare Access** (Zero-Trust Edge-Login via Einmal-PIN) abgesichert, bevor eine Anfrage die DMZ-VM erreicht.
* **Kompensation fehlender Router-VLANs auf Hypervisor-Ebene:**
  * Da Standard-Consumer-Router (FRITZ!Box) keine echten 802.1Q-VLANs im LAN unterstützen, kapselt eine dedizierte **Debian-12-DMZ-VM** alle öffentlichen Dienste.
  * Eine strikte **Proxmox Dual-Stack-Firewall** auf der virtuellen Netzwerkschnittstelle unterbindet jegliches *Lateral Movement* in das private Heimnetzwerk sowohl für IPv4 (lokales LAN-Subnetz) als auch für IPv6 (Heimnetz-Präfix & Link-Local `fe80::/10`). Für die öffentliche Statusseite existiert ausschließlich eine granulare Least-Privilege-Ausnahme auf den Uptime-Kuma-Port (`CT101:3001/tcp`).
* **Automatisierte 3-2-1 Disaster Recovery Strategie:**
  * Hypervisor-Level Snapshots via Proxmox `vzdump` (ZSTD) auf der dedizierten Backup-Festplatte (`HDD_2TB`).
  * Anwendungs- & Daten-Level Backups via `restic` (AES-256) in einem separaten 300-GB-Volume auf `HDD_2TB`, täglich automatisiert per systemd Timer.
  * Offsite-Replikation des verschlüsselten Restic-Repositories in die Cloud (Google Drive) via `rclone`.
* **Out-of-Band Monitoring & Observability:**
  * Autarker **Uptime Kuma** Dienst in einem isolierten, unprivilegierten Debian-12-LXC-Container (`CT101`).
  * Überwacht externe Endpunkte und SSL-Zertifikate von außen über die Cloudflare Edge und alarmiert bei Latenz-Spikes oder Ausfällen in Echtzeit via **ntfy Push-Nachrichten** auf das Smartphone. Eine gehärtete öffentliche Statusseite ist unter `https://status.weber-infra.de` abrufbar, während Admin-Routen auf Reverse-Proxy-Ebene (`403 Forbidden`) gesperrt bleiben.
* **Deklaratives GitOps & Secret-Hygiene:**
  * Keine GUI-Proxy-Klickwerkzeuge (wie Nginx Proxy Manager). Routing-Regeln werden als versionskontrolliertes `Caddyfile` gepflegt.
  * Alle Konfigurations-Secrets (API-Tokens, Passwörter) werden mit **Mozilla SOPS** und **age (X25519 / AES-256-GCM)** verschlüsselt direkt im Git-Repository versioniert.

---

## 2. Netzwerk- & Sicherheitsarchitektur

```mermaid
%%{init: {
  "themeVariables": {
    "fontSize": "13px"
  },
  "flowchart": {
    "useMaxWidth": false
  }
}}%%
flowchart TD
    subgraph WAN [Externes Netz]
        client[Web-Besucher]
        admin[Admin Smartphone & Laptop]
    end

    subgraph Perimeter [Perimeter & Edge Security]
        cf_edge["Cloudflare Edge<br>DDoS, Anycast TLS & Access"]
        fb_wg[FRITZ!Box<br>WireGuard VPN]
    end

    subgraph Offsite [Offsite Cloud Storage]
        gdrive[Google Drive<br>Verschlüsseltes Restic-Mirror]
    end

    subgraph Hypervisor [Proxmox VE Host - Bare Metal]
        pve_gui[Proxmox Web-UI<br>Port 8006 & SSH]
        pve_fw["Proxmox Firewall<br>Drop: LAN & IPv6<br>Allow: Gateway & CT101:3001"]
        vzdump_disk[HDD_2TB Storage<br>VZDump VM-Snapshots 02:00]
        restic_disk[HDD_2TB Storage<br>Dedicated 300GB Backup Mount]
    end

    subgraph DMZ [DMZ-VM 100 - Isolierte Workloads]
        c_tunnel[cloudflared Daemon<br>Ausgehender Tunnel]
        caddy["Caddy Reverse Proxy<br>Security-Header & L7-Filter<br>Statuspage & 403 auf /dashboard"]
        apps[Docker Web Services<br>read-only, unprivileged]
        backup_agent[Restic & Rclone Agent<br>Daily Systemd Timer 03:30]
    end

    subgraph Monitoring [Monitoring LXC 101 - Out-of-Band]
        kuma["Uptime Kuma<br>Checks & Public Statuspage"]
        ntfy[ntfy Push Gateway<br>Sofortalarmierung]
    end

    subgraph LAN [Privates Heimnetz]
        lan_clients[Heimnetz-Clients<br>Privates LAN]
    end

    %% Datenflüsse
    client -->|HTTPS| cf_edge
    cf_edge <==>|Tunnel| c_tunnel
    c_tunnel --> caddy
    caddy --> apps
    caddy -->|status.weber-infra.de| pve_fw
    pve_fw -->|Whitelist TCP 3001| kuma

    admin ==>|WireGuard| fb_wg
    fb_wg -->|Web-UI & SSH| pve_gui
    fb_wg -->|SSH Key-Only| DMZ
    fb_wg -->|Admin /dashboard| kuma

    pve_fw -.->|Blockiert Lateral Movement| lan_clients

    %% Backup-Pfade
    DMZ -.->|Snapshot-Job 02:00| vzdump_disk
    backup_agent -->|Verschlüsseltes Backup| restic_disk
    backup_agent ==>|Rclone Sync 3-2-1| gdrive

    %% Monitoring-Pfade
    kuma -->|HTTP Ingress Check| cf_edge
    kuma -.->|Alert bei Ausfall| ntfy
    ntfy ==>|Push-Notification| admin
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
├── scripts/              # Automatisierungsskripte (Restic 3-2-1 Backup & Cloud Sync)
│   └── backup-homeserver.sh
├── secrets/              # Verschlüsselte Secret-Dateien (*.enc.yaml, *.enc.env)
└── systemd/              # Reproduzierbare Systemd Service- & Timer-Units
    ├── homeserver-backup.service
    └── homeserver-backup.timer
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
- **IPv4 Sperre:** Ausgehende Pakete in das private LAN-Subnetz werden verworfen (`DROP`), mit Ausnahme von DNS-/DHCP-Traffic zur FRITZ!Box sowie einer expliziten Whitelist-Regel auf Port `3001/tcp` zum Monitoring-LXC (`CT101`).
- **IPv6 Sperre:** Ausgehende Pakete in das lokale IPv6-Präfix sowie in das Link-Local-Subnetz `fe80::/10` (und `fc00::/7`) werden geblockt.
- **Ergebnis:** Selbst bei einer vollständigen Kompromittierung eines Containers in der DMZ kann ein Angreifer nicht auf andere Geräte im privaten Heimnetz überspringen.

### 4.3 Container-Sicherheit & Least Privilege
Container innerhalb des `dmz-stack` werden nach Best Practices betrieben:
- Explizite User-Zuweisung (`user: "1000:1000"`), kein Container läuft als `root`.
- Drop von Linux-Capabilities: `cap_drop: [ALL]`.
- Schreibgeschützte Root-Dateisysteme: `read_only: true` mit gezielten `tmpfs`-Mounts für ephemere Verzeichnisse (`/tmp`, `/run`).
- Verhinderung von Privilege Escalation: `security_opt: [no-new-privileges:true]`.

### 4.4 L7-Reverse-Proxy-Härtung (Public Status Page)
Für die Bereitstellung der öffentlichen Statusseite (`https://status.weber-infra.de`) trennt Caddy öffentliche Statusdaten strikt von administrativen Funktionen:
- **Startseiten-Redirect:** Anfragen an `/` werden per `302` direkt auf `/status/default` umgeleitet.
- **Admin-Pfad-Sperre:** Zugriffe auf `/dashboard*`, `/manage-status-page*`, `/settings*`, `/add*` und `/edit*` werden am Reverse Proxy mit `403 Forbidden` abgelehnt.
- **Interner Admin-Zugriff:** Die Konfiguration von Monitoren erfolgt ausschließlich über das private WireGuard-VPN.

### 4.5 Cloudflare Access (Zero-Trust Edge-Authentifizierung)
Für geschützte Endpunkte (z. B. `https://gate.weber-infra.de`) prüft Cloudflare Access bereits an der Edge-Schicht die Identität, bevor Traffic in den Tunnel gelangt:
- **Default-Deny-Prinzip:** Unauthentifizierte Anfragen werden per `302 Redirect` auf die Cloudflare-Access-Loginseite umgeleitet.
- **Identitäts-Policy (`Allow Admin Only`):** Freigabe ausschließlich für autorisierte E-Mail-Adressen mittels Einmal-PIN (One-time PIN).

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

## 6. Disaster Recovery & 3-2-1 Backup-Strategie

Die Datensicherung folgt der branchenüblichen **3-2-1 Regel** (3 Kopien der Daten, 2 verschiedene Speichermedien, 1 Kopie extern/offsite):

```text
               ┌─────────────────────────┐
               │  Produktionsdaten (DMZ) │ (Kopie 1: Live NVMe)
               └────────────┬────────────┘
                            │
              ┌─────────────┴─────────────┐
              ▼                           ▼
   [Proxmox VZDump 02:00]      [Restic Snapshot 03:30]
              │                           │
              ▼                           ▼
     ┌─────────────────┐         ┌─────────────────┐
     │ Storage: HDD_2TB│         │ Storage: HDD_2TB│ (Kopie 2: Lokale Disks)
     │  (VM-Snapshot)  │         │  (Restic Repo)  │
     └─────────────────┘         └────────┬────────┘
                                          │
                                     [Rclone Sync]
                                          │
                                          ▼
                                 ┌─────────────────┐
                                 │  Google Drive   │ (Kopie 3: Offsite Cloud)
                                 │  (AES-256 enc)  │
                                 └─────────────────┘
```

1. **Hypervisor-Ebene (Disaster Recovery):**
   - Tägliche VZDump-Sicherung der gesamten VM (Disk & RAM-Zustand) komprimiert mit ZSTD auf `HDD_2TB`.
   - **Aufbewahrungsrichtlinie (Retention):** `keep-last=7` rollierend.
   - **Recovery Time Objective (RTO):** Vollständiger Boot einer neuen VM in **< 2 Minuten**.
2. **Applikations- & Datei-Ebene (Granulares Restore):**
   - Tägliche Deduplizierung und AES-256-Verschlüsselung der Docker-Volumes (`/opt`, Docker Compose Stacks, Datenbanken) via `restic` auf ein dediziertes 300-GB-Mount auf `HDD_2TB`.
   - Automatisches Pruning mit Retention: 7 tägliche, 4 wöchentliche und 6 monatliche Snapshots.
3. **Offsite-Cloud-Spiegelung (Ransomware- & Brandschutz):**
   - Das verschlüsselte Restic-Repository wird via `rclone` (Least-Privilege API-Scope `drive.file`) vollständig nach Google Drive synchronisiert.
   - Selbst bei Totalverlust der Hardware oder Beschlagnahmung/Brand sind alle Applikationszustände extern mathematisch sicher wiederherstellbar.

---

## 7. Monitoring & Observability (Out-of-Band)

Die Überwachung erfolgt strikt entkoppelt von der Produktions-VM in einem separaten Proxmox LXC-Container (`CT101`):

* **Uptime Kuma:** Überwacht HTTP(S)-Heartbeats, Latenzen und SSL-Zertifikatslaufzeiten über den echten externen Pfad (`https://test.weber-infra.de`). Dadurch werden auch Probleme im Cloudflare-Routing sofort detektiert.
* **Öffentliche Statusseite (`https://status.weber-infra.de`):** Über Cloudflare Tunnel und Caddy (`L7-Filter` + Proxmox Firewall Whitelist `CT101:3001/tcp`) für Besucher einsehbar, während das Admin-Dashboard von außen gesperrt bleibt.
* **Push-Alarmierung (ntfy):** Sofortige Benachrichtigung auf mobile Endgeräte via `ntfy` mit Priorität 5 bei Ausfällen.
* **Autarkes Design:** Stürzt die DMZ-VM ab oder gerät in eine Kernel-Panic, bleibt das Monitoring unbeeinflusst und alarmiert zuverlässig.

---

## 8. Architecture Decision Records (ADRs)

Kurzbegründungen für getroffene Schlüsselentscheidungen (Details siehe [`docs/ADR.md`](docs/ADR.md)):

* **ADR-001 (Cloudflare Tunnel statt Portweiterleitung):** Verhindert Scans und DDoS auf die private Heim-IP; erfordert keine Dynamic-DNS-Skripte oder offene Router-Ports.
* **ADR-002 (Hypervisor-Firewall statt Hardware-VLAN-Switch):** Ermöglicht kompromisslose DMZ-Isolierung hinter bestehender Consumer-Router-Hardware ohne zusätzliche Hardwarekosten.
* **ADR-003 (Caddyfile statt GUI-Reverse-Proxy):** Deklarative Textkonfiguration ermöglicht GitOps, Code-Reviews und Versionskontrolle für alle Routing-Regeln.
* **ADR-004 (SOPS + age statt lokaler .env-Dateien):** Erlaubt die vollständige Versionierung des Stacks in öffentlichen Repositories bei 100 % mathematischer Geheimhaltung sensibler Daten.
* **ADR-005 (3-2-1 Hybrid-Backup via Restic & Rclone):** Kombiniert Disaster-Recovery des gesamten Hypervisors mit granulatem, dateibasiertem Restore und verschlüsselter Cloud-Replikation.
* **ADR-006 (Out-of-Band Monitoring via LXC & ntfy):** Entkoppelte Überwachung außerhalb der DMZ verhindert blinde Flecken bei Serverabstürzen.
* **ADR-007 (Granulare DMZ-Whitelist & L7-Härtung für Public Status Page):** Ermöglicht die öffentliche Bereitstellung von `status.weber-infra.de` über eine strikt auf `CT101:3001/tcp` begrenzte Firewall-Ausnahme bei gleichzeitiger `403`-Sperre aller Admin-Pfade im Reverse Proxy.
* **ADR-008 (Cloudflare Access als Zero-Trust Edge-Authentifizierung):** Sichert geschützte Web-Endpunkte (`gate.weber-infra.de`) bereits vor dem Tunnel-Eingang per Einmal-PIN-Authentifizierung ab.
