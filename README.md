# Cloudflare Bulk IP Update

An interactive PowerShell tool that bulk-replaces an IP address across **all** `A` records in your Cloudflare account. Useful when an ephemeral VM (Google Cloud, AWS, Azure, Hetzner, DigitalOcean, …) is restarted and gets a new public IP, and you don't want to click through the Cloudflare dashboard for every single zone.

- [English](#english)
- [Türkçe](#türkçe)

---

## English

### Highlights

- Guided **interactive wizard** (language → token → IPs → confirm) with a clean, colorful CLI
- **Live token validation** before anything else happens
- **IPv4 format checking** with retry-on-error prompts
- **Confirmation step** that lists every record about to change before you commit
- Per-record progress, then a final summary
- Preserves each record's existing **TTL** and **proxied** flag
- Optional **non-interactive mode** for CI/automation (params or env vars)
- **Dry-run** for a safe preview
- Timestamped **CSV log** of every change
- Works with both user-scoped (`cfut_*`) and account-scoped (`cfat_*`) tokens
- Single file, no external modules; runs on Windows PowerShell 5.1 and PowerShell 7+

### Requirements

- Windows PowerShell 5.1 or PowerShell 7+ (cross-platform)
- A Cloudflare API token with the following permissions:
  - `Zone` → `Zone` → **Read**
  - `Zone` → `DNS` → **Edit**
  - Zone Resources: `Include → All zones from an account` (or `All zones`)

Create one at: **Cloudflare dashboard → My Profile → API Tokens → Create Token → Custom token**.

### Interactive usage (recommended)

Just run the script with no arguments:

```powershell
.\Update-CloudflareIP.ps1
```

You will be guided through:

1. **Language** — English or Türkçe
2. **API Token** — input is masked; the token is verified against the Cloudflare API immediately. On failure, you are re-prompted.
3. **Old IP** — must be a valid IPv4. The script then scans every accessible zone and reports how many records match.
4. **New IP** — must be a valid IPv4 different from the old one.
5. **Confirmation** — every record about to change is listed, then you type `y` to apply.

### Non-interactive usage (CI / scripts)

Provide all required values as parameters or environment variables:

```powershell
$env:CLOUDFLARE_API_TOKEN = 'cfut_...'

.\Update-CloudflareIP.ps1 `
    -OldIp 203.0.113.10 `
    -NewIp 198.51.100.20 `
    -NonInteractive
```

Add `-DryRun` to preview without writing.

### Parameters

| Parameter         | Required             | Description                                                                          |
|-------------------|----------------------|--------------------------------------------------------------------------------------|
| `-ApiToken`       | Yes\*                | Cloudflare API token. Falls back to `$env:CLOUDFLARE_API_TOKEN`.                     |
| `-OldIp`          | Yes\* (IPv4)         | The IPv4 address to search for. Prompted in interactive mode.                        |
| `-NewIp`          | Yes\* (IPv4)         | The IPv4 address that replaces `OldIp`. Prompted in interactive mode.                |
| `-AccountId`      | No                   | Only for account-scoped (`cfat_*`) tokens. Falls back to `$env:CLOUDFLARE_ACCOUNT_ID`. |
| `-Lang`           | No (`en` / `tr`)     | UI language. Prompted on start if omitted.                                           |
| `-DryRun`         | No                   | Preview matches without writing.                                                     |
| `-NonInteractive` | No                   | Disable all prompts. Aborts if a required value is missing.                          |

\* In interactive mode you'll be prompted; in non-interactive mode the value must come from a parameter or environment variable.

### Example output

```
============================================================
  Cloudflare Bulk IP Update
============================================================
  Replace an IP across all A records in your Cloudflare account.

--- Step 1 of 4 - API Token ---
  > Required permissions: Zone:Read + DNS:Edit. Input is hidden as you type.
Paste your Cloudflare API token: ****************************
  > Verifying token...
  + Token is valid.
  > Loading zones accessible to this token...
  + Token has access to 12 zone(s).

--- Step 2 of 4 - IP addresses ---
  Old IP (the one to search and replace): 203.0.113.10
  > Scanning 12 zone(s) for "203.0.113.10"...
  + Found 4 matching A record(s) across 3 zone(s).
  New IP (the value to write): 198.51.100.20

--- Step 3 of 4 - Confirmation ---
  The following A records will be updated:
    [proxied ] api.example.com                            203.0.113.10 -> 198.51.100.20
    [proxied ] app.example.com                            203.0.113.10 -> 198.51.100.20
    [dns-only] vpn.example.org                            203.0.113.10 -> 198.51.100.20
    [proxied ] www.example.net                            203.0.113.10 -> 198.51.100.20

  Apply these changes? (y/N): y

--- Step 4 of 4 - Applying changes ---
  [  1/4  ] api.example.com                              OK
  [  2/4  ] app.example.com                              OK
  [  3/4  ] vpn.example.org                              OK
  [  4/4  ] www.example.net                              OK

============================================================
  Summary
============================================================
  Matched : 4
  Updated : 4
  Failed  : 0

  Log file: .\cf-update-20250509-143012.csv

  + Done.
```

### Safety notes

- Always run with `-DryRun` first if you are unsure.
- Token input is masked and never logged.
- The CSV log only contains zone name, record name, and status.
- The script updates one record at a time and continues on per-record errors so a single bad record doesn't abort the whole run.

---

## Türkçe

Cloudflare hesabınızdaki **tüm zone'ları** tarayan ve içeriği `OldIp` ile eşleşen her `A` kaydını `NewIp` ile değiştiren etkileşimli bir PowerShell aracı. Sunucu IP'si değiştiğinde onlarca domain'i Cloudflare panelinde tek tek güncellemek zorunda kalmazsınız.

### Öne çıkan özellikler

- Renkli, adım adım **etkileşimli sihirbaz** (dil → token → IP'ler → onay)
- Token girişi sırasında **canlı doğrulama** (geçersizse tekrar sorar)
- **IPv4 format kontrolü** ve hatalı girişlerde tekrar sorma
- Onay adımında **etkilenecek tüm kayıtların listesi** önce gösterilir
- Kayıt başına ilerleme + final özet
- Her kaydın mevcut **TTL** ve **proxied** ayarı korunur
- Otomasyon için isteğe bağlı **non-interactive** mod (parametre veya env var)
- Güvenli önizleme için **dry-run** modu
- Zaman damgalı **CSV log** dosyası
- Hem user-scoped (`cfut_*`) hem account-scoped (`cfat_*`) token desteği
- Tek dosya, harici modül yok; Windows PowerShell 5.1 ve PowerShell 7+ üzerinde çalışır

### Gereksinimler

- Windows PowerShell 5.1 veya PowerShell 7+ (cross-platform)
- Aşağıdaki izinlere sahip bir Cloudflare API Token:
  - `Zone` → `Zone` → **Read**
  - `Zone` → `DNS` → **Edit**
  - Zone Resources: `Include → All zones from an account` (veya `All zones`)

Token oluşturmak için: **Cloudflare panel → My Profile → API Tokens → Create Token → Custom token**.

### Etkileşimli kullanım (önerilen)

Script'i parametresiz çalıştırın:

```powershell
.\Update-CloudflareIP.ps1
```

Sihirbaz sizi şu adımlardan geçirir:

1. **Dil seçimi** — English veya Türkçe
2. **API Token** — giriş ekranda görünmez; token Cloudflare API'sinde anında doğrulanır. Geçersizse tekrar istenir.
3. **Eski IP** — geçerli bir IPv4 olmak zorunda. Script erişilebilir tüm zone'ları tarar ve kaç kayıt eşleştiğini gösterir.
4. **Yeni IP** — geçerli bir IPv4, eski IP ile aynı olamaz.
5. **Onay** — değişecek tüm kayıtlar listelenir; uygulamak için `e` (evet) yazın.

### Otomasyon kullanımı (non-interactive)

Tüm değerleri parametre veya ortam değişkeni olarak verin:

```powershell
$env:CLOUDFLARE_API_TOKEN = 'cfut_...'

.\Update-CloudflareIP.ps1 `
    -OldIp 203.0.113.10 `
    -NewIp 198.51.100.20 `
    -NonInteractive
```

Yazma yapmadan önizleme için `-DryRun` ekleyin.

### Parametreler

| Parametre         | Zorunlu              | Açıklama                                                                              |
|-------------------|----------------------|---------------------------------------------------------------------------------------|
| `-ApiToken`       | Evet\*               | Cloudflare API token. `$env:CLOUDFLARE_API_TOKEN` değişkenine düşer.                  |
| `-OldIp`          | Evet\* (IPv4)        | Aranacak IPv4 adresi. Etkileşimli modda sorulur.                                      |
| `-NewIp`          | Evet\* (IPv4)        | `OldIp` yerine yazılacak yeni IPv4. Etkileşimli modda sorulur.                        |
| `-AccountId`      | Hayır                | Yalnızca account-scoped (`cfat_*`) tokenlar için. `$env:CLOUDFLARE_ACCOUNT_ID`'e düşer. |
| `-Lang`           | Hayır (`en` / `tr`)  | Arayüz dili. Verilmezse başlangıçta sorulur.                                          |
| `-DryRun`         | Hayır                | Değişiklik yapmadan önizleme.                                                         |
| `-NonInteractive` | Hayır                | Tüm soruları kapatır. Eksik veri varsa script biter.                                  |

\* Etkileşimli modda sorulur; non-interactive modda parametre veya env var ile sağlanmalı.

### Güvenlik notları

- Emin değilseniz önce `-DryRun` ile çalıştırın.
- Token girişi maskelenir ve hiçbir yere loglanmaz.
- CSV log yalnızca zone adı, kayıt adı ve durum bilgisini içerir.
- Script kayıtları tek tek günceller; bir kayıtta hata alırsa diğerlerine devam eder.

### PowerShell execution policy

Yerel script çalıştırmaya izin verilmiyorsa bir kez şunu çalıştırın:

```powershell
Set-ExecutionPolicy -Scope CurrentUser -ExecutionPolicy RemoteSigned
```

Ya da her çağrıda:

```powershell
powershell -ExecutionPolicy Bypass -File .\Update-CloudflareIP.ps1
```

---

## License

[MIT](./LICENSE)
