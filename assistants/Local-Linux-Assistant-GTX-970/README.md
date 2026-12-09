# 🤖 Local AI Assistant Stack (GTX 970) — Lab Guide


## *Working!!!*
***This is a work in progress! Not all steps have been double-tested yet...***


---
A fully local, open-source AI assistant running on Linux with zero telemetry, containerized isolation, and fail-secure defaults.

**Target:** Debian Sid, GNOME, Wayland, GTX 970 (4 GB VRAM)  
**Containers:** Rootless Podman (no Docker)  
**Security model:** AppArmor + namespaces + cgroups + rootless containers  
**Follow steps in order. Verify each step before proceeding.**

> **Before you begin:**
> - Ensure a headset or microphone is connected and working.
> - Ensure you are in a Bash shell:
> ```bash
> bash
> ```
> - All processing is local. Nothing leaves the machine.

---

## Stack Summary

| Component | Tool | License | Purpose |
|---|---|---|---|
| Voice dictation | Vocalinux | AGPL-3.0 | Push-to-talk dictation, local whisper.cpp transcription |
| LLM backend | Ollama | MIT | Runs and serves local language models |
| Language models | Ministral 3, Qwen3 | Apache 2.0 | Local models with OSI-approved licenses |
| Web UI | LibreChat | MIT | ChatGPT-style browser interface to Ollama |
| Web UI database | FerretDB + PostgreSQL (DocumentDB) | Apache 2.0 / PostgreSQL | MongoDB-compatible storage for LibreChat (no MongoDB/SSPL) |
| IDE agent | Continue.dev | Apache 2.0 | AI coding assistant inside VSCodium |
| Terminal agent | Aider | Apache 2.0 | AI coding assistant in the terminal |
| Text-to-speech | Piper | GPL-3.0 | Local TTS so the assistant speaks back |
| Container runtime | Podman (rootless) | Apache 2.0 | Isolated, rootless containers — no Docker daemon |

---

## Security Defaults

All containers run rootless (no root daemon). Fail-secure principles applied throughout:

- Containers drop all Linux capabilities (`--cap-drop=ALL`)
- No new privileges (`--security-opt no-new-privileges=true`)
- Bind-mounts scoped to working directory only
- Services bound to `127.0.0.1` — no network exposure
- AppArmor profiles enforced where available
- Telemetry disabled in every tool that has it
- Zero external API calls — all inference is local

> 📋 Full hardening requirements for the KVM build: `kvm-security-checklist.md`

---

## Step 1 — Install Vocalinux (Voice Dictation)

Install Python dependencies first:

```bash
sudo apt install python3 python3-pip python3-dev python3-venv libportaudio2
```

Download and inspect the installer, then run it:

```bash
curl -fsSL https://raw.githubusercontent.com/VocaHQ/vocalinux/main/install.sh -o /tmp/vocalinux-install.sh
cat /tmp/vocalinux-install.sh
bash /tmp/vocalinux-install.sh
```

The installer asks three questions:

1. **Engine** — choose **whisper.cpp** (recommended)
2. **Backend** — choose **GPU** (Vulkan; faster than CPU)
3. **Download models now** — choose **1** (yes)

Compile time: ~3–4 minutes. When complete:

```
Engine:   Whisper.cpp
Backend:  GPU Accelerated
Location: ~/.local/share/vocalinux-install
Config:   ~/.config/vocalinux
```

> **Note:** The installer handles `ydotool` installation and `/dev/uinput` permissions automatically on Wayland. Log out and back in after install to apply group changes.

Launch Vocalinux:

```bash
vocalinux
```

A panel icon 🎤 appears. Hold **Right Alt**, speak, release — text appears in the focused window within 1–2 seconds.

> **Sidebar — GNOME AppIndicator Extension**
>
> On GNOME, Vocalinux requires the AppIndicator extension for the panel icon. If it doesn't appear:
>
> ```bash
> sudo apt install gnome-shell-extension-appindicator
> ```
>
> Reboot, then enable:
> ```bash
> gnome-extensions enable ubuntu-appindicators@ubuntu.com
> ```
> Or use the **Extensions** app → **Ubuntu AppIndicators** → toggle on.

### Upgrade Whisper Model (Optional)

**Settings → Speech Model** options (as of October 2026):

| Model | Size | Notes |
|---|---|---|
| Tiny | 74 MB | Fastest, least accurate |
| Base | 141 MB | Likely default |
| Small | 465 MB | Recommended for 32GB RAM |
| Medium | 1.5 GB | Higher accuracy, slower |
| Large v3 | 3.0 GB | Highest accuracy |

> **Note:** For 32GB RAM systems, click **Use it** next to Small EN, then click the download button.

### Verify Dictation

1. Click the 🎤 panel icon → **Dictation Pad**
2. Click the checkbox for **"Dictate into this window..."**
3. Click in the white work area so a cursor appears
4. Hold Right Alt → speak → release

Expected: text appears within 1–2 seconds.

### Voice Commands (Optional)

Enable at **Settings → Dictation → Voice Commands**:

`new line` · `period` · `comma` · `question mark` · `exclamation point` · `semicolon` · `colon` · `delete that` · `capitalize` · `all caps`

---

## Step 2 — Install Podman

```bash
sudo apt install podman
```

Verify rootless operation:

```bash
podman info | grep -i rootless
```

Expected: `rootless: true`

Check that your user has subuid/subgid ranges (Debian normally assigns these when the user is created):

```bash
grep $USER /etc/subuid /etc/subgid
```

If nothing is returned, add them:

```bash
sudo usermod --add-subuids 100000-165535 --add-subgids 100000-165535 $USER
```

Log out and back in, then verify:

```bash
podman run --rm quay.io/podman/hello
```

---

## Step 3 — Install Ollama

Ollama runs the local LLM. Installed natively (not containerized) for direct GPU access. The installer creates a system service that runs as a dedicated `ollama` user and listens on `127.0.0.1:11434`.

```bash
curl -fsSL https://ollama.com/install.sh -o /tmp/ollama-install.sh
cat /tmp/ollama-install.sh
bash /tmp/ollama-install.sh
```

Verify the service:

```bash
systemctl status ollama
```

Verify it is bound to localhost only:

```bash
ss -tlnp | grep 11434
```

Expected: `127.0.0.1:11434`

Pull the test models:

```bash
ollama pull ministral-3:3b
ollama pull qwen3:4b
```

Test inference:

```bash
ollama run ministral-3:3b "Say hello in one sentence."
ollama run qwen3:4b "Say hello in one sentence."
```

Check whether the model is running on the GPU or the CPU:

```bash
ollama ps
```

> **Note:** GPU support for the GTX 970 is untested. The `PROCESSOR` column in `ollama ps` shows how much of the model is on the GPU.

> 📋 See [Appendix A — Ollama Models Reference](#appendix-a--ollama-models-reference) for model options and sizes.

---

## Step 4 — Deploy LibreChat + FerretDB (Rootless Podman)

LibreChat provides a ChatGPT-style browser interface to Ollama. FerretDB replaces MongoDB as its database.

Components (all in one rootless Podman pod, bound to `127.0.0.1`):

| Container | Image | Role |
|---|---|---|
| PostgreSQL + DocumentDB | `ghcr.io/ferretdb/postgres-documentdb` | Storage backend |
| FerretDB | `ghcr.io/ferretdb/ferretdb` | MongoDB-compatible API |
| LibreChat | TBD | Web UI |

```bash
# TBD — pod, containers, and LibreChat config to be built and tested
```

Planned settings:

- All images pinned by full tag or digest
- Pod published on `127.0.0.1:3080` only
- Database credentials stored as Podman secrets, not environment variables in scripts
- LibreChat registration disabled after the first user is created
- LibreChat pointed at Ollama as a custom endpoint

Open in browser: `http://127.0.0.1:3080`

---

## Step 5 — Install Continue.dev in VSCodium

> **Note:** VSCodium is a telemetry-free build of VS Code (MIT license). Install it from [vscodium.com](https://vscodium.com) or via the official apt repository at [vscodium.com/#install](https://vscodium.com/#install).

Install the Continue.dev extension:

```bash
codium --install-extension Continue.continue
```

Configure Continue.dev to use local Ollama. Edit `~/.continue/config.yaml`:

```yaml
name: Local Assistant
version: 1.0.0
schema: v1
models:
  - name: Ministral 3 3B (Local)
    provider: ollama
    model: ministral-3:3b
    apiBase: http://127.0.0.1:11434
    roles:
      - chat
      - edit
```

Disable telemetry: in Continue's settings, turn off **Allow Anonymous Telemetry**.

> **Scoped access:** Open VSCodium within a specific project directory only:
> ```bash
> codium /path/to/project
> ```

---

## Step 6 — Deploy Aider (Rootless Podman)

Aider is the terminal AI coding agent. Runs in a rootless container with only the working directory mounted.

Create a wrapper script:

```bash
mkdir -p ~/.local/bin
cat > ~/.local/bin/aider << 'EOF'
#!/bin/bash
podman run --rm -it \
  --cap-drop=ALL \
  --security-opt no-new-privileges=true \
  --userns=keep-id \
  -v "$(pwd)":/workspace:z \
  -w /workspace \
  -e OLLAMA_API_BASE=http://host.containers.internal:11434 \
  docker.io/paulgauthier/aider \
  --model ollama_chat/ministral-3:3b \
  --analytics-disable "$@"
EOF
chmod +x ~/.local/bin/aider
```

Test from a project directory:

```bash
cd /path/to/project
aider
```

> **Note:** Only the current directory is mounted. No access to files outside it.

> **Note:** Ollama listens on `127.0.0.1`, so the container may not be able to reach it through `host.containers.internal`. To be tested.

---

## Step 7 — Install Piper (TTS)

Piper is now developed by the Open Home Foundation at `OHF-Voice/piper1-gpl`.

```bash
# TBD — to be built and tested
```

---

## Step 8 — Run the Stack as a Service

The whole stack starts and stops as one unit: `clide.target` (working name — rename as needed).

| Unit | Type | Scope |
|---|---|---|
| `ollama.service` | System service (from the Ollama installer) | System |
| LibreChat pod | Quadlet units in `~/.config/containers/systemd/` | User |
| `clide.target` | Groups the user-level units | User |

Create the target:

```bash
mkdir -p ~/.config/systemd/user
cat > ~/.config/systemd/user/clide.target << 'EOF'
[Unit]
Description=CLIde — Local AI Assistant Stack

[Install]
WantedBy=default.target
EOF
```

Each Quadlet unit joins the target by adding this to its file:

```ini
[Install]
WantedBy=clide.target
```

Control the stack:

```bash
systemctl --user daemon-reload
systemctl --user start clide.target
systemctl --user stop clide.target
systemctl --user status clide.target
```

> **Note:** A user target can't control the system-level `ollama.service`. Start and stop it separately, or run Ollama as a user service instead. To be decided.

> **Note:** By default, user services stop when you log out. `loginctl enable-linger $USER` keeps them running, but they also keep running when nobody is logged in.

---

## 🏁 That's the end of the lab. Great work!

---

## Verification Checklist

- [ ] Vocalinux push-to-talk works (Right Alt → speak → text appears)
- [ ] `podman info | grep rootless` returns `rootless: true`
- [ ] `systemctl status ollama` shows `active (running)`
- [ ] Ollama listens on `127.0.0.1:11434` only
- [ ] `ministral-3:3b` and `qwen3:4b` respond to a test prompt
- [ ] LibreChat loads at `http://127.0.0.1:3080`
- [ ] Continue.dev responds in VSCodium, telemetry off
- [ ] `aider` runs from a project directory (container only sees that directory)
- [ ] Piper speaks a test sentence
- [ ] `clide.target` starts and stops the stack

---

## Links

- [Vocalinux](https://vocalinux.com) · [GitHub](https://github.com/VocaHQ/vocalinux)
- [whisper.cpp GitHub](https://github.com/ggml-org/whisper.cpp)
- [Ollama](https://ollama.com) · [GitHub](https://github.com/ollama/ollama)
- [Ministral 3 (Ollama)](https://ollama.com/library/ministral-3) · [Qwen3 (Ollama)](https://ollama.com/library/qwen3)
- [LibreChat](https://www.librechat.ai) · [GitHub](https://github.com/danny-avila/LibreChat)
- [FerretDB](https://www.ferretdb.com) · [GitHub](https://github.com/FerretDB/FerretDB)
- [VSCodium](https://vscodium.com)
- [Continue.dev](https://continue.dev)
- [Aider](https://aider.chat)
- [Piper GitHub](https://github.com/OHF-Voice/piper1-gpl)
- [Podman](https://podman.io)

---

## Notes

- All services bound to `127.0.0.1` — nothing exposed to the network.
- Rootless Podman: the container daemon never runs as root.
- Ollama runs natively (not containerized) for direct GPU access.
- Vocalinux works over RustDesk without additional configuration.
- **Vocalinux start on login:** **Settings → Application → Start on Login**
- **Vocalinux unload model when idle:** **Settings → Performance**

---

## Appendix A — Ollama Models Reference

Download sizes from the Ollama library (as of November 2026, q4 quantization). GPU fit is untested.

| Tag | Size | Context | GTX 970 (4 GB) | RTX 3060 (12 GB) |
|---|---|---|---|---|
| `qwen3:4b` | 2.5 GB | 256K | Best fit | ✅ |
| `ministral-3:3b` | 3.0 GB | 256K | Tight, may partly spill to RAM | ✅ |
| `qwen3:8b` | 5.2 GB | 40K | Spills to RAM | ✅ |
| `ministral-3:8b` | 6.0 GB | 256K | Spills to RAM | ✅ |
| `ministral-3:14b` | 9.1 GB | 256K | ❌ | Likely, but tight |
| `qwen3:14b` | 9.3 GB | 40K | ❌ | Likely, but tight |

> **Note:** Plain `ministral-3` pulls the 8B, and plain `qwen3` pulls the 8B. Always specify the size tag.

> **Note:** Ministral 3 accepts text and image input. Qwen3 is text-only.

> **Licensing:** Ministral 3 and Qwen3 are Apache 2.0. Avoid Llama (Llama Community License) and Qwen2.5 3B/72B (Qwen license).

---

## Appendix B — Full Uninstall / Revert

### Remove the CLIde service

```bash
systemctl --user stop clide.target
systemctl --user disable clide.target
rm -f ~/.config/systemd/user/clide.target
systemctl --user daemon-reload
loginctl disable-linger $USER
```

### Remove Piper

*To be documented after Piper setup is tested.*

### Remove Aider wrapper

```bash
rm -f ~/.local/bin/aider
podman rmi docker.io/paulgauthier/aider
```

### Remove Continue.dev

```bash
codium --uninstall-extension Continue.continue
rm -rf ~/.continue
```

### Remove LibreChat + FerretDB

*To be documented after Step 4 is built and tested.*

### Remove Ollama

```bash
sudo systemctl stop ollama
sudo systemctl disable ollama
sudo rm /etc/systemd/system/ollama.service
sudo rm $(which ollama)
sudo rm -rf /usr/local/lib/ollama
sudo rm -rf /usr/share/ollama
sudo userdel ollama
sudo groupdel ollama
```

### Remove Podman

> ⚠️ **WARNING** ⚠️ Only remove Podman if nothing else on this system depends on it.

```bash
podman system reset
sudo apt remove --purge podman
sudo apt autoremove
```

### Remove Vocalinux

```bash
cd ~/.local/share/vocalinux-install
bash uninstall.sh
rm -rf ~/.config/vocalinux ~/.local/share/vocalinux ~/.local/share/vocalinux-install
rm -f ~/.local/bin/activate-vocalinux.sh
```

### Remove Python dependencies (optional)

> ⚠️ **WARNING** ⚠️ These packages may be used by other applications. Only remove if certain nothing else depends on them.

```bash
sudo apt remove python3-pip python3-dev python3-venv libportaudio2
sudo apt autoremove
```