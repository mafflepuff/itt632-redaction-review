# ITT632 Group Project — Option 4: Redaction Review for Sample Notices

Mobile Cloud Computing solution combining a self-hosted **Private SaaS** (**Open WebUI** + **Ollama** running in separate connected Docker containers) with a task-specific **Flutter** mobile client communicating over a **Tailscale** private network.

## Repository Structure

- [`docker-compose.yml`](docker-compose.yml) — Reproducible Docker Compose setup running `itt632-ollama` and `itt632-open-webui` on an isolated bridge network (`private_saas_net`).
- [`DEPLOYMENT_GUIDE.md`](DEPLOYMENT_GUIDE.md) — Step-by-step Private SaaS deployment, model loading (`qwen2.5:3b`), API key generation, and Tailscale setup guide.
- [`redaction_review_app/`](redaction_review_app/) — Flutter mobile application source code, runtime configuration UI, JSON schema validator, failure handling, and unit/widget tests.

---

## 1. Deploy Private SaaS (Host Laptop)

1. Start **Docker Desktop**, then run from the repository root:
   ```powershell
   docker compose up -d
   docker compose ps
   ```
2. Pull the local LLM inside the Ollama container:
   ```powershell
   docker exec -it itt632-ollama ollama pull qwen2.5:3b
   ```
3. Open `http://localhost:3000`, create a local Open WebUI account, and generate an **API Bearer Token** under **Settings > Account > API Keys**.
4. Connect both the host laptop and mobile device (e.g. Android tablet/phone) to the same **Tailscale** private network and note the host's Tailscale IPv4 (`tailscale ip -4`).

---

## 2. Build, Configure & Run the Flutter App

```powershell
cd redaction_review_app
flutter pub get
flutter run
```

To build a 64-bit release APK for a separate Android phone or tablet:
```powershell
cd redaction_review_app
flutter build apk --release --target-platform android-arm64
```

### Runtime Configuration (No Hard-Coded Tokens)
1. Launch the app and tap **Configure / Edit** in the top-right banner.
2. Enter at runtime:
   - **Open WebUI Service URL:** `http://<HOST_TAILSCALE_IP>:3000`
   - **API Bearer Token:** `<YOUR_DESIGNATED_API_TOKEN>` *(kept masked in memory only)*
   - **Ollama Model ID:** `qwen2.5:3b`
3. Tap **Apply Runtime Configuration**.

---

## 3. Sample Input & Expected Structured Output (Option 4)

### Authenticated API Endpoint
- **Route:** `POST /api/chat/completions`
- **Header:** `Authorization: Bearer <designated API token>`

### Sample Structured Input
```json
{
  "text": "Contact Aina Rahman at aina@example.com or 012-000 0000.",
  "mask_types": ["name", "email", "phone"]
}
```

### Expected Structured Output (`choices[0].message.content`)
```json
{
  "redactions": [
    {"exact_text": "Aina Rahman", "type": "name"},
    {"exact_text": "aina@example.com", "type": "email"},
    {"exact_text": "012-000 0000", "type": "phone"}
  ]
}
```

### Revised Notice Preview After User Confirmation
```text
Contact [NAME] at [EMAIL] or [PHONE].
```
