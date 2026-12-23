# Fasa 1: Private SaaS Deployment Guide (Ollama + Open WebUI)

Dokumen ini menerangkan langkah penuh untuk menjalankan **Ollama** dan **Open WebUI** dalam dua container Docker berasingan yang dihubungkan melalui rangkaian Docker (`private_saas_net`).

## 1. Hidupkan Container Docker
Pastikan **Docker Desktop** telah dibuka dan sedang berjalan, kemudian buka terminal (PowerShell) di dalam folder ini dan jalankan:

```powershell
docker compose up -d
```

Semak status kedua-dua container:

```powershell
docker compose ps
```
Pastikan `itt632-ollama` dan `itt632-open-webui` berstatus **Up / Running**.

---

## 2. Muat Turun Model LLM ke Dalam Ollama
Kita menggunakan `qwen2.5:3b` kerana ia ringan, pantas pada CPU/GPU laptop, dan sangat patuh pada format output JSON untuk tugas *Redaction Review*.

```powershell
docker exec -it itt632-ollama ollama pull qwen2.5:3b
```

Untuk mengesahkan model telah berjaya dimuat turun:

```powershell
docker exec -it itt632-ollama ollama list
```

---

## 3. Daftar Akaun Lokal & Jana API Token di Open WebUI
1. Buka pelayar web dan layari: `http://localhost:3000`
2. Klik **Sign Up** / daftar akaun pertama (akaun pertama automatik menjadi **Admin** lokal di laptop anda).
3. Klik ikon profil anda (penjuru bawah kiri atau atas kanan) -> pilih **Settings** -> pilih **Account**.
4. Di bahagian **API Keys**, klik **Create new secret key** dan salin (*copy*) token tersebut (bermula dengan `sk-...`).
   > *(Jika bahagian API Keys tidak kelihatan, pergi ke **Admin Panel > Settings > General** dan pastikan **Enable API Keys** dihidupkan).*
5. **PENTING:** Simpan token ini di tempat selamat untuk dimasukkan semasa *runtime* dalam aplikasi Flutter nanti. Jangan simpan di dalam kod sumber atau *screenshot* laporan!

---

## 4. Uji Panggilan API (`POST /api/chat/completions`)
Gantikan `<API_TOKEN_ANDA>` dengan token yang anda salin tadi (jangan simpan token sebenar dalam fail):

```powershell
$headers = @{
    "Authorization" = "Bearer <API_TOKEN_ANDA>"
    "Content-Type"  = "application/json"
}

$body = @{
    model = "qwen2.5:3b"
    stream = $false
    messages = @(
        @{
            role = "system"
            content = 'You extract personal information spans from notices. Return ONLY valid JSON matching {"redactions": [{"exact_text": "...", "type": "name|email|phone"}]}.'
        },
        @{
            role = "user"
            content = '{"text": "Contact Aina Rahman at aina@example.com or 012-000 0000.", "mask_types": ["name", "email", "phone"]}'
        }
    )
} | ConvertTo-Json -Depth 6

Invoke-RestMethod -Uri "http://localhost:3000/api/chat/completions" -Method Post -Headers $headers -Body $body | ConvertTo-Json -Depth 10
```

---

## 5. Sambungan Rangkaian Peribadi (Tailscale)
1. Pasang aplikasi **Tailscale** pada Laptop Host dan Peranti Mobile (Android / Tablet / Emulator).
2. Log masuk menggunakan akaun Tailscale yang sama pada kedua-dua peranti dan pastikan status **Connected**.
3. Dapatkan alamat IPv4 Tailscale Laptop Host (`100.x.y.z`):
   ```powershell
   tailscale ip -4
   ```
4. Di dalam aplikasi Flutter (**Runtime Settings**), masukkan:
   * **Service URL:** `http://100.x.y.z:3000`
   * **API Token:** `<API_TOKEN_ANDA>`
   * **Model:** `qwen2.5:3b`

