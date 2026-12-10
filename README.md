# Lokale AI-server: Ollama + Open WebUI + Whisper + Piper

Met deze setup draai je op je eigen server:

| Dienst | Wat doet het | Adres |
|---|---|---|
| **Ollama** | Draait de AI-modellen (LLM's) | `http://<server-ip>:11434` |
| **Open WebUI** | ChatGPT-achtige webinterface | `http://<server-ip>:3000` |
| **Whisper** | Spraak → tekst (Wyoming, voor Home Assistant) | poort `10300` |
| **Piper** | Tekst → spraak (Wyoming, voor Home Assistant) | poort `10200` |

---

## 1. Wat je nodig hebt

- Een Linux-server (bijv. Ubuntu 22.04/24.04 of Debian 12)
- **Docker** met de compose-plugin. Check met:
  ```bash
  docker --version
  docker compose version
  ```
  Nog niet geïnstalleerd? Dan:
  ```bash
  curl -fsSL https://get.docker.com | sudo sh
  sudo usermod -aG docker $USER   # daarna opnieuw inloggen
  ```
- Genoeg schijfruimte: reken op 10–50 GB, afhankelijk van welke modellen je downloadt.

---

## 2. GPU voorbereiden (kies wat bij jouw server past)

### NVIDIA
1. Installeer de NVIDIA-driver en check of het werkt: `nvidia-smi`
2. Installeer de **NVIDIA Container Toolkit**:
   ```bash
   curl -fsSL https://nvidia.github.io/libnvidia-container/gpgkey | sudo gpg --dearmor -o /usr/share/keyrings/nvidia-container-toolkit-keyring.gpg
   curl -s -L https://nvidia.github.io/libnvidia-container/stable/deb/nvidia-container-toolkit.list | \
     sed 's#deb https://#deb [signed-by=/usr/share/keyrings/nvidia-container-toolkit-keyring.gpg] https://#g' | \
     sudo tee /etc/apt/sources.list.d/nvidia-container-toolkit.list
   sudo apt update && sudo apt install -y nvidia-container-toolkit
   sudo nvidia-ctk runtime configure --runtime=docker
   sudo systemctl restart docker
   ```
3. Test: `docker run --rm --gpus all ubuntu nvidia-smi` → je moet je GPU zien.

### AMD
1. Gebruik een recente kernel (Ubuntu 24.04 of nieuwer is prima). De `amdgpu`-driver zit standaard in de kernel.
2. Check of deze twee bestaan: `ls /dev/kfd /dev/dri`
3. Zet je gebruiker in de juiste groepen: `sudo usermod -aG video,render $USER` (daarna opnieuw inloggen).
4. **Oudere of niet-officieel ondersteunde kaart?** Haal in `docker-compose.amd.yml` het `#` weg bij `HSA_OVERRIDE_GFX_VERSION`. Gebruik `11.0.0` voor RX 7000-kaarten, `10.3.0` voor RX 6000-kaarten.

### Geen GPU
Kan ook, maar dan draait alles op de CPU en is het een stuk trager. Gebruik dan kleine modellen (3–4B).

---

## 3. Installeren

1. Zet deze map op de server, bijvoorbeeld in `~/ai-server`, en ga erin:
   ```bash
   cd ~/ai-server
   ```
2. Open `.env` en **kies je GPU**: laat precies één `COMPOSE_FILE=`-regel aan staan (zonder `#`).
   ```bash
   nano .env
   ```
3. Starten:
   ```bash
   docker compose up -d
   ```
   De eerste keer duurt dit even, want de images worden gedownload.
4. Check of alles draait:
   ```bash
   docker compose ps
   ```

---

## 4. Eerste model downloaden

```bash
docker exec -it ollama ollama pull qwen3:4b
```

Andere ideeën:
- Klein en snel (goed voor Home Assistant): `qwen3:4b`
- Slimmer, ~16 GB VRAM nodig: grotere Qwen- of Gemma-modellen. Zie https://ollama.com/library

Testen of de GPU gebruikt wordt:
```bash
docker exec -it ollama ollama run qwen3:4b "zeg hoi"
docker exec -it ollama ollama ps     # kolom PROCESSOR moet "100% GPU" tonen
```

---

## 5. Open WebUI gebruiken

1. Ga naar `http://<server-ip>:3000`
2. **Het eerste account dat je aanmaakt wordt admin.** Doe dit dus meteen zelf.
3. Kies linksboven een model en begin met chatten.

Tip: wil je dat het model niet eerst lang "nadenkt"? Zet in de chat-instellingen of in het model "Think" / "Reasoning" uit, of gebruik een *instruct*-model.

---

## 6. Koppelen aan Home Assistant (optioneel)

In Home Assistant → *Instellingen → Apparaten & diensten → Integratie toevoegen*:

| Integratie | Host | Poort |
|---|---|---|
| **Wyoming Protocol** (Whisper) | `<server-ip>` | `10300` |
| **Wyoming Protocol** (Piper) | `<server-ip>` | `10200` |
| **Ollama** | `http://<server-ip>:11434` | – |

Daarna bij *Instellingen → Spraakassistenten* een assistent maken met Ollama als gespreksagent, Whisper als spraak-naar-tekst en Piper als tekst-naar-spraak.

---

## 7. Handige commando's

| Wat | Commando |
|---|---|
| Alles stoppen | `docker compose down` |
| Alles starten | `docker compose up -d` |
| Updaten naar nieuwste versies | `docker compose pull && docker compose up -d` |
| Logs bekijken | `docker compose logs -f ollama` (of `open-webui`, `whisper`, `piper`) |
| Welke modellen heb ik? | `docker exec -it ollama ollama list` |
| Model verwijderen | `docker exec -it ollama ollama rm <naam>` |

Je data (modellen, chats, accounts) blijft bewaard in Docker-volumes, ook na `down` of updaten.

---

## 8. Problemen oplossen

- **Ollama gebruikt de CPU in plaats van de GPU**
  - Check `docker compose logs ollama` op GPU-meldingen.
  - NVIDIA: werkt `docker run --rm --gpus all ubuntu nvidia-smi`?
  - AMD: probeer de `HSA_OVERRIDE_GFX_VERSION`-regel (zie stap 2).
  - Staat de juiste `COMPOSE_FILE` aan in `.env`?
- **Open WebUI ziet geen modellen** → eerst een model downloaden (stap 4).
- **Poort al in gebruik** → verander `WEBUI_PORT` in `.env`, of de poortnummers in `docker-compose.yml`.
- **Whisper verstaat je slecht** → zet `WHISPER_MODEL=medium-int8` in `.env` en voer `docker compose up -d` opnieuw uit.

---

## ⚠️ Veiligheid

Deze diensten hebben **geen of beperkte beveiliging** (vooral Ollama, Whisper en Piper).
**Zet deze poorten niet open in je router.** Wil je er van buitenaf bij, gebruik dan een VPN zoals Tailscale of WireGuard.
