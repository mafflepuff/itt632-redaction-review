# Notice Redaction Review App (ITT632 Group Project — Option 4)

A task-specific Flutter client application that connects over a private network (Tailscale) to a self-hosted Private SaaS running **Open WebUI** and **Ollama** in separate Docker containers.

## 1. Prerequisites
- Flutter SDK (`>=3.11.0`)
- Private SaaS containers running on the host laptop (`docker compose up -d` from root folder)
- Model pulled in Ollama (`docker exec -it itt632-ollama ollama pull qwen2.5:3b`)
- Open WebUI API Bearer token generated under **Settings > Profile > API keys**
- Tailscale connected on both host laptop and mobile device / emulator

## 2. Build & Run Instructions

Fetch dependencies:
```powershell
cd redaction_review_app
flutter pub get
```

Run on connected Android phone/tablet or emulator:
```powershell
flutter run
```

Or build an installable 64-bit Android APK for your separate mobile device:
```powershell
flutter build apk --release --target-platform android-arm64
```
The compiled APK will be saved at:
`build/app/outputs/flutter-apk/app-release.apk`

## 3. Runtime Configuration (No Hard-Coded Secrets)
1. Open the app and tap **Configure** (top-right).
2. Enter:
   - **Open WebUI Service URL:** `http://<HOST_TAILSCALE_IP>:3000` (e.g. `http://100.x.y.z:3000`)
   - **API Bearer Token:** `<YOUR_DESIGNATED_API_TOKEN>` (kept masked in memory only)
   - **Ollama Model ID:** `qwen2.5:3b`
3. Tap **Apply Runtime Configuration**.

## 4. Input & Expected Structured Output Contract (Option 4)

### Sample Input Sent to `POST /api/chat/completions`
```json
{
  "text": "Contact Aina Rahman at aina@example.com or 012-000 0000.",
  "mask_types": ["name", "email", "phone"]
}
```

### Expected Structured Output in `choices[0].message.content`
```json
{
  "redactions": [
    {"exact_text": "Aina Rahman", "type": "name"},
    {"exact_text": "aina@example.com", "type": "email"},
    {"exact_text": "012-000 0000", "type": "phone"}
  ]
}
```

### Expected Masked Preview After User Confirmation
```text
Contact [NAME] at [EMAIL] or [PHONE].
```
