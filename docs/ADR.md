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
Die Segmentierung wird auf Hypervisor-Ebene via Proxmox VE Firewall realisiert. Auf der virtuellen Netzwerkschnittstelle der DMZ-VM wird ausgehender Verkehr (`OUT`) in das lokale Subnetz `192.168.178.0/24`, in das dynamische Telekom-IPv6-Präfix sowie in das Link-Local-Netz `fe80::/10` strikt geblockt (`DROP`).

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
