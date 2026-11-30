# Architecture Decision Records (ADR)

Dieses Dokument erfasst die maßgeblichen Architektur- und Sicherheitsentscheidungen für die Homeserver-Infrastruktur.

---

## ADR-001: Cloudflare Tunnel statt direkter Portweiterleitung am Heimrouter

* **Status:** Akzeptiert & Implementiert
* **Datum:** November 2026

### Kontext
Der Homeserver soll Webdienste unter einer eigenen Domain (`weber-infra.de`) im Internet bereitstellen. Der Standard-Ansatz im Heimbereich (Portweiterleitung der Ports 80 und 443 an der FRITZ!Box) erfordert die permanente Veröffentlichung der privaten Telekom-IP-Adresse im weltweiten DNS sowie offene Ports am Router.

### Entscheidung
Es wird ein ausgehender Cloudflare Tunnel (`cloudflared`) auf der DMZ-VM betrieben.

### Konsequenzen
* **Positiv:** 
  * Keine offenen Ports an der FRITZ!Box (Angriffsfläche am Router sinkt auf 0).
  * Die echte öffentliche IP-Adresse des Heimanschlusses bleibt vollständig verborgen.
  * Integrierter DDoS-Schutz und Anycast-Routing über das Cloudflare-Netzwerk.
  * Funktioniert transparent auch bei dynamischen IP-Wechseln und Dual-Stack / DS-Lite.
* **Negativ / Trade-off:**
  * Abhängigkeit von der Cloudflare-Infrastruktur in Phase 1 (wird in Phase 2 durch ein eigenes VPS-Gateway abgelöst).

---

## ADR-002: Proxmox Dual-Stack-Firewall zur DMZ-Segmentierung

* **Status:** Akzeptiert & Implementiert
* **Datum:** November 2026

### Kontext
Die vorhandene FRITZ!Box unterstützt im internen Heimnetzwerk keine 802.1Q-VLANs zur Trennung von privaten Endgeräten und öffentlichen Serverdiensten. Sollte ein öffentlich erreichbarer Dienst in der DMZ kompromittiert werden, droht *Lateral Movement* (Angriffe auf PCs, Handys, NAS im Heimnetz).

### Entscheidung
Die Segmentierung wird auf Hypervisor-Ebene via Proxmox VE Firewall realisiert. Auf der virtuellen Netzwerkschnittstelle der DMZ-VM wird ausgehender Verkehr (`OUT`) in das lokale LAN-Subnetz, in das dynamische IPv6-Präfix sowie in das Link-Local-Netz `fe80::/10` strikt geblockt (`DROP`).

### Konsequenzen
* **Positiv:**
  * Vollwertige DMZ-Sicherheit ohne Anschaffung teurer Managed Switches oder zusätzlicher Router-Hardware.
  * Echter Dual-Stack-Schutz (verhindert Umgehung der IPv4-Sperren über IPv6).
* **Negativ / Trade-off:**
  * DNS- und Gateway-Pfade zur FRITZ!Box müssen in den Firewall-Regeln explizit per Whitelist freigegeben werden.

---

## ADR-003: Caddy Reverse Proxy & Deklaratives Caddyfile

* **Status:** Akzeptiert & Implementiert
* **Datum:** November 2026

### Kontext
Für das interne Routing der eingehenden HTTP-Anfragen auf die jeweiligen Container wird ein Reverse Proxy benötigt. Gängige GUI-Werkzeuge (z. B. Nginx Proxy Manager) speichern Routen und SSL-Zustände in lokalen SQLite/MySQL-Datenbanken, was automatisierte Versionskontrolle und Code-Reviews erschwert.

### Entscheidung
Es wird **Caddy** als leichtgewichtiger, gehärteter Reverse Proxy mit einem textbasierten `Caddyfile` eingesetzt.

### Konsequenzen
* **Positiv:**
  * Jede Route und jeder Proxy-Header ist versionierter Code im Git-Repository (GitOps).
  * Exzellente Performance bei minimalem Speicherverbrauch (~30 MB RAM).
  * Native Unterstützung für automatisches HTTPS und modernes TLS 1.3.
* **Negativ / Trade-off:**
  * Konfigurationsänderungen erfordern Text-Editing und ein Reload des Caddy-Containers anstelle von Klicks in einer Weboberfläche.

---

## ADR-004: Mozilla SOPS & age für Secret-Management

* **Status:** Akzeptiert & Implementiert
* **Datum:** November 2026

### Kontext
Infrastruktur-Repositories sollen deklarativ in Git gepflegt und öffentlich für Portfolio-Zwecke vorgezeigt werden können. Gleichzeitig dürfen vertrauliche Daten (Cloudflare-Tokens, Datenbankpasswörter) unter keinen Umständen im Klartext committet werden.

### Entscheidung
Alle vertraulichen Konfigurationsdateien (`*.enc.env`, `*.enc.yaml`) werden mit **Mozilla SOPS** und **age** verschlüsselt.

### Konsequenzen
* **Positiv:**
  * Die verschlüsselten Dateien können gefahrlos in öffentliche Repositories gepusht werden.
  * Git-Diffs bleiben lesbar, da SOPS Schlüsselnamen im Klartext belässt und nur Werte verschlüsselt.
  * Vollständiges Disaster-Recovery: Bei Hardwareausfall reicht das Git-Repo und der in Bitwarden gesicherte private Schlüssel.
* **Negativ / Trade-off:**
  * Das Deployment erfordert die Bereitstellung des privaten Schlüssels auf der Ziel-VM.

---

## ADR-005: 3-2-1 Hybrid-Backup mit Restic und Rclone

* **Status:** Akzeptiert & Implementiert
* **Datum:** November 2026

### Kontext
Ein reines Hypervisor-Snapshot-Backup (Proxmox VZDump) schützt zwar vor einem Ausfall des gesamten Systems, ist jedoch speicherintensiv und ungeeignet für das schnelle Wiederherstellen einzelner Konfigurationsdateien oder Datenbank-Dumps. Zudem schützt eine lokale Festplatte nicht vor Einbruch, Brand oder Hardware-Defekt des gesamten Host-Systems.

### Entscheidung
Implementierung einer zweistufigen 3-2-1 Backup-Strategie:
1. **Hypervisor-Ebene:** Tägliche VZDump-Sicherung (ZSTD) der kompletten VM auf die primäre Backup-Festplatte (`HDD_2TB`).
2. **Applikations-Ebene:** Tägliche, inkrementelle, deduplizierte und AES-256-verschlüsselte Sicherung aller persistenten Anwendungsdaten (`/opt`) via `restic` auf eine dedizierte 300-GB-Partition auf `HDD_2TB`.
3. **Offsite-Cloud-Spiegelung:** Automatische Replikation des verschlüsselten Restic-Repositorys nach Google Drive mittels `rclone` (unter Verwendung des eingeschränkten API-Scopes `drive.file`).

### Konsequenzen
* **Positiv:**
  * 3 Kopien auf 2 unterschiedlichen lokalen Medien und 1 externer Cloud-Instanz (3-2-1 Regel erfüllt).
  * Restic dedupliziert Blöcke effizient, wodurch das Backup-Fenster extrem kurz bleibt (< 30 Sekunden).
  * Zero-Knowledge in der Cloud: Google Drive sieht ausschließlich bereits clientseitig stark verschlüsselte Restic-Chunks.
* **Negativ / Trade-off:**
  * Cloud-Synchronisation benötigt ausgehende Upload-Bandbreite (durch Deduplizierung jedoch minimal).

---

## ADR-006: Out-of-Band Observability mit Uptime Kuma (LXC) & ntfy

* **Status:** Akzeptiert & Implementiert
* **Datum:** November 2026

### Kontext
Wird ein Monitoring-Dienst innerhalb derselben VM betrieben, die er überwachen soll, führt ein Ausfall des Hosts oder der VM dazu, dass auch das Monitoring stirbt („Blinder Fleck“). E-Mail- oder Discord-Benachrichtigungen werden im Alltag oft übersehen oder verzögert zugestellt.

### Entscheidung
1. **Out-of-Band Trennung:** Uptime Kuma läuft in einem eigenständigen, unprivilegierten Debian-12-LXC-Container (`CT101`) direkt auf dem Proxmox-Hypervisor, isoliert von der DMZ-VM.
2. **End-to-End Monitoring:** Überwacht wird der vollständige externe Zugriffspfad (`https://test.weber-infra.de`) über das Cloudflare Edge-Netzwerk.
3. **Echtzeit-Alarmierung:** Anbindung an ein `ntfy`-Topic für direkte Push-Benachrichtigungen auf mobile Endgeräte (High-Priority Alarm bei Down-Events).

### Konsequenzen
* **Positiv:**
  * Vollständige Unabhängigkeit vom Zustand der DMZ-VM oder von Docker.
  * Erkennt auch DNS-, SSL- oder Cloudflare-Tunnel-Störungen, die ein interner Ping-Check nicht erfassen würde.
  * Sofortige Push-Zustellung aufs Smartphone ohne Notwendigkeit, Drittanbieter-Apps wie Discord ständig aktiv zu prüfen.
* **Negativ / Trade-off:**
  * Benötigt einen zusätzlichen leichtgewichtigen LXC-Container (~150 MB RAM-Bedarf).

---

## ADR-007: Granulare DMZ-Whitelist & L7-Härtung für Public Status Page

* **Status:** Akzeptiert & Implementiert
* **Datum:** November 2026

### Kontext
Uptime Kuma läuft zur Out-of-Band-Entkopplung im unprivilegierten internen LXC-Container (`CT101`). Für externe Besucher soll unter `status.weber-infra.de` eine öffentliche System-Statusseite bereitgestellt werden, ohne dass die DMZ-Isolation aufgeweicht oder administrative Funktionen exponiert werden.

### Entscheidung
Kombination aus striktem Least-Privilege-Firewalling auf Hypervisor-Ebene und L7-Pfadfilterung im Reverse Proxy:
1. **Perimeter-Schutz:** An der FRITZ!Box bleiben weiterhin alle Ports geschlossen; der externe Zugriff erfolgt über den ausgehenden Cloudflare Tunnel.
2. **Hypervisor-Firewall (L3/L4):** Die Proxmox Dual-Stack-Firewall blockiert weiterhin ausgehenden Traffic der DMZ-VM in das gesamte private LAN-Subnetz (`DROP`). Es wird ausschließlich eine granulare Whitelist-Regel auf die Ziel-IP von `CT101` und TCP-Port `3001` gestattet.
3. **Reverse Proxy (L7-Härtung):** Caddy leitet `/` per `302 Redirect` auf `/status/default` und blockiert sämtliche Admin- und Konfigurationspfade (`/dashboard*`, `/manage-status-page*`, `/settings*`, `/add*`, `/edit*`) mit `403 Forbidden`.

### Konsequenzen
* **Positiv:**
  * Öffentliche Statusseite mit gültigem TLS ohne Öffnung von Router-Ports oder Betrieb einer zweiten Status-Instanz.
  * Selbst bei Kompromittierung der DMZ-VM bleibt der Rest des Heimnetzes (inkl. Proxmox-Host) vollständig unerreichbar.
  * Administration des Monitorings bleibt ausschließlich auf das private WireGuard-VPN beschränkt.
* **Negativ / Trade-off:**
  * Minimale, explizit definierte Einzelport-Ausnahme in der DMZ-Firewallregelwerk-Datei.

---

## ADR-008: Cloudflare Access als Zero-Trust Edge-Authentifizierung

* **Status:** Akzeptiert & Implementiert
* **Datum:** November 2026

### Kontext
Interne oder noch in Entwicklung befindliche Web-Anwendungen sollen nicht ohne Authentifizierung über das öffentliche Internet aufrufbar sein, zugleich aber bei Bedarf ohne VPN-Client über den Browser erreichbar bleiben.

### Entscheidung
Einsatz von **Cloudflare Access** (Zero Trust) vor definierten Subdomains (validiert über `gate.weber-infra.de`) mit einer expliziten Whitelist-Policy auf autorisierte E-Mail-Adressen per Einmal-PIN (One-time PIN).

### Konsequenzen
* **Positiv:**
  * Unauthentifizierte Anfragen erreichen den Homeserver und den Caddy-Proxy gar nicht erst (Edge-Filterung).
  * Keine eigene Authentifizierungs-Datenbank oder Passwortverwaltung auf dem Homeserver in Phase 1 nötig.
* **Negativ / Trade-off:**
  * Für den öffentlichen Healthcheck (`test.weber-infra.de`) wird Cloudflare Access bewusst nicht aktiviert, damit Out-of-Band-Monitoring (`CT101`) weiterhin direkt die DMZ-VM prüfen kann.
