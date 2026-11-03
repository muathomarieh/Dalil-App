# Deploying Dalil (and future apps) to your own server

This is a start-to-finish guide for putting the Dalil server online. It assumes you know Xcode and
have never run a Linux server. Each step says **what** to do, gives commands you can copy and paste,
and briefly says **why**.

Throughout, replace:

| Placeholder | Meaning | Example |
|---|---|---|
| `example.com` | the domain you buy | `myappsbrain.com` |
| `SERVER_IP` | your server's public IPv4 address | `203.0.113.10` |
| `ACCOUNT_ID` | your Cloudflare account id (R2 page) | `a1b2c3...` |

Commands starting with `mac$` run in Terminal on your Mac. Commands starting with `server$` run on the
server after `ssh deploy@SERVER_IP`.

---

## 1. How it fits together

```
 iPhone app ──HTTPS──► api.dalil.example.com ─┐
 Browser   ──HTTPS──► dalil.example.com ──────┤   one VPS (Ubuntu 24.04, Docker)
                                              ▼
                                       ┌─────────────┐
                                       │   Caddy     │  only public ports: 80, 443
                                       │ auto-HTTPS  │
                                       └──────┬──────┘
                       ┌──────────────────────┼─────────────────┐
                       ▼                      ▼                 ▼
                 dalil-api (Vapor)      (future app #2)   /srv/site (privacy, terms)
                       │                      │
                       └─────────┬────────────┘
                                 ▼
                     PostgreSQL 18 (one DB per app, private)
                                 │  nightly pg_dump, encrypted (restic)
                                 ▼
                 Cloudflare R2 bucket "dalil-backups" (off-server)

 iPhone app ──presigned PUT──► Cloudflare R2 bucket "dalil-media" ──► media.dalil.example.com
```

* **Caddy** gets and renews HTTPS certificates automatically and forwards requests to the right app.
* **Images never pass through your server.** The API hands the app a short-lived upload URL and the
  phone uploads directly to Cloudflare R2.
* **Backups leave the server every night.** If the server dies, you rent a new one and restore.
* The whole setup is described by files in this repo's `deploy/` folder, so it is repeatable.

Approximate running cost: server €5–25/month + domain ~$10–12/year + R2 (free up to 10 GB, then
~$0.015/GB-month, no download fees). Apple Developer Program: $99/year.

---

## 2. What you need (checklist)

Things to buy or sign up for. Details are in the sections below.

- [ ] Domain name (§3)
- [ ] Cloudflare account, free plan (§5) — DNS, R2 storage
- [ ] VPS (§4)
- [ ] GitHub repository with Actions enabled (you already have `muathomarieh/Dalil`)
- [ ] Apple Developer Program, App Store Connect app record, IAP products (§17)
- [ ] Google Cloud OAuth consent screen published (§17)
- [ ] Payment provider merchant account — **needed before launch, see §19** (§17)
- [ ] Uptime monitor (UptimeRobot or Better Stack, free) and healthchecks.io for backups (§13)
- [ ] A password manager (1Password, Bitwarden, Apple Passwords) for every secret below

---

## 3. Buy a domain

**One domain for several apps works well.** Each app gets its own subdomains
(`api.dalil.example.com`, `dalil.example.com`, later `api.otherapp.example.com`), and they all point at
the same server. The domain name itself does not need to say "Dalil".

Trade-offs to know before you choose:

* **The API hostname is compiled into the app.** If you change it later, old app versions stop
  working until people update. Pick the hostname you will keep.
* **Image URLs are stored in the database** as full URLs (`https://media.dalil.example.com/...`).
  Changing the media hostname later means keeping the old one working too.
* A domain named after your family brand is fine. If Dalil grows, you can buy `dalil.app` later and
  add it next to the old name (both can work at the same time).

Where to buy (prices for `.com`, first year / renewal — **check current pricing**):

| Registrar | `.com` approx. | Notes |
|---|---|---|
| **Cloudflare Registrar** | ~$10–11 / same at renewal | Sells at cost, free WHOIS privacy. Domain must use Cloudflare DNS, which we want anyway. **Recommended.** |
| Porkbun | ~$10–12 / ~$11 | Cheap, free WHOIS privacy, simple interface. |
| Namecheap | ~$7–11 first year / ~$15–17 renewal | Often cheap the first year, higher at renewal. |

Avoid:
* "Premium" domains (hundreds of dollars, sometimes with premium renewals too).
* Cheap first-year deals with expensive renewals: look at the **renewal** price.
* Paid add-ons (email hosting, "SSL certificates", site builders). Caddy gives you free HTTPS.

Turn on **auto-renew** and **registrar lock**. If the domain expires, the app stops working.

---

## 4. Rent a server (VPS)

**Recommended size:** 2 vCPU, 4 GB RAM, 40–80 GB SSD, Ubuntu 24.04, x86 (Intel/AMD).
That is plenty for Dalil plus one or two more small apps. You can resize later in a few minutes.

| Provider | Region (from Jordan) | 2 vCPU / 4 GB approx. per month | Notes |
|---|---|---|---|
| **Hetzner Cloud** | Germany (Falkenstein/Nuremberg) or Finland (Helsinki) | **€5–10** (CX/CPX shared plans; ARM "CAX" even cheaper) | Cheapest by far, very reliable. Latency to Jordan ~60–80 ms. Includes IPv4 + IPv6. Account verification may ask for ID. **Recommended for price.** |
| DigitalOcean | Frankfurt (FRA1) | ~$24 (Basic droplet, 80 GB) | Very beginner-friendly docs and console; optional managed Postgres later. ~50–70 ms. |
| Vultr | Frankfurt | ~$20 (Regular, 80 GB) | Similar to DigitalOcean. |
| AWS Lightsail | Frankfurt, or Mumbai | ~$24 bundle (2 vCPU, 4 GB, 80 GB, transfer included) | Simple AWS. **Check whether Lightsail offers Bahrain (me-south-1) when you sign up** — if not, the Bahrain/UAE regions are available on regular EC2 (more complex, more expensive). Middle-East regions give the lowest latency only if traffic is routed locally; much Jordanian traffic routes through Europe anyway. |

*All prices: check current pricing; they change.*

For a travel app, ~60–80 ms from Jordan to Germany is not noticeable. Start with Hetzner or
DigitalOcean; move later if you ever need to (backups make that easy).

When creating the server:
1. Image: **Ubuntu 24.04**.
2. Architecture: **x86** (Intel/AMD). ARM works too, but then choose `arm64` when running the Deploy
   workflow (§9).
3. Add your **SSH key** (create it first, §7.1). Do not use password login.
4. Enable the provider's **backups/snapshots** if cheap (Hetzner +20%) — a second safety net.
5. Name it e.g. `apps-1`. Write down the IPv4 (and IPv6) address.

---

## 5. Cloudflare DNS

DNS turns `api.dalil.example.com` into your server's IP address.

1. Create a free account at <https://dash.cloudflare.com>.
2. If you bought the domain at Cloudflare it is already there. Otherwise: **Add a domain**, choose
   the Free plan, and at your registrar replace the nameservers with the two Cloudflare gives you.
   (Can take up to a few hours.)
3. **DNS → Records → Add record** for each row:

| Type | Name | Content | Proxy status |
|---|---|---|---|
| A | `api.dalil` | `SERVER_IP` | **DNS only** (grey cloud) |
| AAAA | `api.dalil` | server IPv6 (if it has one) | DNS only |
| A | `dalil` | `SERVER_IP` | DNS only |
| AAAA | `dalil` | server IPv6 | DNS only |

`media.dalil` is created automatically in §6.

**Proxy on or off?** Keep the API on **DNS only (grey cloud)** to start:
* Caddy then gets its HTTPS certificate directly from Let's Encrypt with no extra settings.
* The server sees real client IP addresses (needed for rate limiting later).
* A mobile API gains little from Cloudflare's cache.

If you later turn the proxy on (orange cloud) for DDoS protection:
* Set **SSL/TLS → Overview → Full (strict)**. ("Flexible" sends traffic unencrypted to your server
  and causes redirect loops — never use it.)
* Add Cloudflare's IP ranges to `trusted_proxies` in `deploy/Caddyfile` (commented example there)
  so the real client IP is used.

Check DNS from your Mac (it should print your server IP):
```bash
mac$ dig +short api.dalil.example.com
```

---

## 6. Cloudflare R2 (images + backups)

R2 is Cloudflare's file storage. It works with the same API as Amazon S3, has no download fees, and
the first 10 GB are free.

### 6.1 Image bucket (public, read-only via your domain)

1. Cloudflare dashboard → **R2 Object Storage** → enable it (asks for a card; free tier stays free).
2. **Create bucket** → name `dalil-media`, location hint **Eastern Europe (EEUR)** (closest to Jordan).
3. Bucket → **Settings → Public access → Custom Domains → Connect Domain** →
   `media.dalil.example.com`. Cloudflare creates the DNS record and certificate for you.
   Leave the `r2.dev` development URL **disabled** (it is rate-limited and not for production).
4. Optional: **Settings → Object lifecycle rules** → "Abort incomplete multipart uploads after 1 day".
5. **R2 → Manage R2 API Tokens → Create API token**:
   * Permissions: **Object Read & Write**
   * Specify bucket: **only `dalil-media`**
   * Copy the **Access Key ID**, **Secret Access Key** (shown once!) and the S3 endpoint
     `https://ACCOUNT_ID.r2.cloudflarestorage.com`. These go into `dalil.env` (§8).

**Why no CORS setup?** CORS is a rule that *web browsers* enforce before a web page uploads to another
domain. The iOS app uploads with `URLSession`, which is not a browser and never asks for CORS
permission, so the presigned `PUT` works without it. You would only need a CORS rule if you later
build a web front end that uploads directly to R2.

### 6.2 Backup bucket (private)

1. **Create bucket** → `dalil-backups`. Do **not** connect a domain; it stays private.
2. Create a **second** API token, Object Read & Write, scoped **only to `dalil-backups`**.
   Separate tokens mean a leaked image token cannot delete your backups.
3. Do **not** add lifecycle/expiry rules to this bucket: restic manages retention itself and an
   external expiry rule would corrupt the backup repository.

---

## 7. Prepare the server

### 7.1 Create an SSH key on your Mac (once)

An SSH key is a pair of files: the private one stays on your Mac, the public one goes on servers.
It replaces passwords and cannot be guessed.

```bash
mac$ ls ~/.ssh/id_ed25519.pub || ssh-keygen -t ed25519 -C "muath-mac"
mac$ pbcopy < ~/.ssh/id_ed25519.pub      # copies the PUBLIC key; paste it into the VPS provider
```
Press Enter to accept the default file, and choose a passphrase (macOS Keychain remembers it).

### 7.2 Run the bootstrap script

From the root of this repo on your Mac:
```bash
mac$ scp deploy/scripts/bootstrap-server.sh root@SERVER_IP:/root/
mac$ ssh root@SERVER_IP 'bash /root/bootstrap-server.sh'
```
(AWS Lightsail logs in as `ubuntu`, not `root`: use
`scp deploy/scripts/bootstrap-server.sh ubuntu@SERVER_IP:` and
`ssh ubuntu@SERVER_IP 'sudo bash bootstrap-server.sh'`.) The first time, SSH asks "Are you sure you want to continue connecting?" — type `yes`.

What it does (safe to run again):
* installs updates, a firewall (only ports 22, 80, 443 open), fail2ban (blocks SSH password guessers),
  automatic security updates (with automatic reboot at 04:00 when needed);
* creates the user **`deploy`** with your SSH key, and **disables root login and passwords**;
* installs Docker + Docker Compose with log rotation, a 2 GB swap file, and `/srv/stack`.

**Before closing that terminal**, open a new one and check you can log in as `deploy`:
```bash
mac$ ssh deploy@SERVER_IP
server$ docker ps        # should print an empty table, no error
```

Optional convenience — add to `~/.ssh/config` on your Mac, then just type `ssh apps`:
```
Host apps
  HostName SERVER_IP
  User deploy
```

---

## 8. Copy the deploy kit and fill in the secrets

### 8.1 Copy `deploy/` to the server

From the repo root on your Mac (the trailing slashes matter):
```bash
mac$ rsync -av --exclude '*.env' --exclude '.env' deploy/ deploy@SERVER_IP:/srv/stack/
```
The Deploy workflow (§9) does this automatically afterwards.

### 8.2 Create the two secret files

There are two env files on the server, **never** in git:

| File on server | Template in repo | Contains | Seen by |
|---|---|---|---|
| `/srv/stack/.env` | `deploy/stack.env.example` | domain, Postgres superuser password, backup keys, image name | Caddy, Postgres, backup, Compose |
| `/srv/stack/dalil.env` | `deploy/.env.prod.example` | everything the Dalil API needs | only the Dalil containers |

Keeping them apart means the app never sees the backup keys or the database superuser password.

```bash
server$ cd /srv/stack
server$ cp stack.env.example .env && cp .env.prod.example dalil.env && chmod 600 .env dalil.env
server$ openssl rand -hex 32        # -> POSTGRES_PASSWORD
server$ openssl rand -base64 48     # -> RESTIC_PASSWORD   (run again for each secret)
server$ openssl rand -base64 48     # -> JWT_SECRET
server$ openssl rand -base64 48     # -> PAYMENT_WEBHOOK_SECRET
server$ nano .env
```
`nano` is a simple editor: arrow keys to move, paste with Cmd+V, **Ctrl+O then Enter** to save,
**Ctrl+X** to exit.

In **`.env`** set: `DOMAIN`, `ACME_EMAIL`, `POSTGRES_PASSWORD`, `RESTIC_REPOSITORY` (with your
`ACCOUNT_ID`), `RESTIC_PASSWORD`, `BACKUP_S3_ACCESS_KEY_ID` / `BACKUP_S3_SECRET_ACCESS_KEY` (the
**backup** token from §6.2). Leave `DALIL_IMAGE` as is.

In **`dalil.env`** (`nano dalil.env`) set: `JWT_SECRET`, `PUBLIC_BASE_URL`, `MEDIA_BASE_URL`,
`S3_ENDPOINT`, `S3_ACCESS_KEY_ID` / `S3_SECRET_ACCESS_KEY` (the **media** token from §6.1),
`PAYMENT_PROVIDER`, `PAYMENT_WEBHOOK_SECRET`, `APPLE_APP_APPLE_ID` (§17). Leave `DATABASE_URL`
for §10.

**Store `RESTIC_PASSWORD` and `POSTGRES_PASSWORD` in your password manager too.** Without
`RESTIC_PASSWORD` the backups cannot be decrypted — not even by you.

Every variable is explained by the comment above it. The server lists any missing or invalid
variable at boot (see `server/Sources/App/Core/Config/AppConfig.swift`).

---

## 9. Build the image with GitHub Actions

The server does not compile Swift (that would need lots of RAM and 20+ minutes). GitHub builds a
Docker image and stores it in GitHub Container Registry (GHCR); the server only downloads it.

### 9.1 A separate SSH key for GitHub

GitHub needs its own key to log into the server (so you can revoke it without touching yours):
```bash
mac$ ssh-keygen -t ed25519 -N "" -C "github-deploy" -f ~/.ssh/dalil_github_deploy
mac$ ssh-copy-id -i ~/.ssh/dalil_github_deploy.pub deploy@SERVER_IP
mac$ ssh-keyscan -t ed25519 SERVER_IP            # output -> DEPLOY_KNOWN_HOSTS
mac$ pbcopy < ~/.ssh/dalil_github_deploy          # PRIVATE key -> DEPLOY_SSH_KEY
```

### 9.2 Repository secrets

GitHub → repo → **Settings → Secrets and variables → Actions → New repository secret**:

| Secret | Value |
|---|---|
| `DEPLOY_HOST` | `SERVER_IP` |
| `DEPLOY_USER` | `deploy` |
| `DEPLOY_SSH_KEY` | contents of `~/.ssh/dalil_github_deploy` (the private key, including the BEGIN/END lines) |
| `DEPLOY_KNOWN_HOSTS` | the `ssh-keyscan` line(s) |
| `DEPLOY_PORT` | optional, only if SSH is not on 22 |

No app secrets go to GitHub. The image download uses the workflow's temporary `GITHUB_TOKEN`.

### 9.3 Workflows in `.github/workflows/`

| Workflow | Runs | Does |
|---|---|---|
| `server.yml` | automatically on PRs/pushes touching `server/` | `swift build` + `swift test` on Linux against Postgres 18; checks the Docker image builds |
| `ios.yml` | automatically on PRs/pushes touching the app | builds the app and runs `DalilTests` on an iPhone simulator (UI tests skipped). On a private repo macOS minutes count 10x toward the free quota. |
| `deploy.yml` | **manually**: Actions → Deploy → Run workflow | builds + pushes `ghcr.io/muathomarieh/dalil-server:sha-xxxxxxx` and `:latest`, copies `deploy/` to `/srv/stack`, runs `scripts/deploy.sh` on the server |

Optional: Settings → Environments → `production` → **Required reviewers** adds an approval click
before each deploy.

To deploy **from the server by hand** (without the workflow) you need to log in to GHCR once:
create a GitHub token at Settings → Developer settings → Personal access tokens (classic) with
only `read:packages`, then
```bash
server$ docker login ghcr.io -u muathomarieh      # paste the token as the password
```

---

## 10. First deploy

> **Payments:** keep `PAYMENT_PROVIDER=disabled` until a real provider is added (§17). The server boots
> normally, In-App Purchases work, and marketplace checkout shows "Checkout coming soon" in the app.

```bash
server$ cd /srv/stack

# 1. Start Caddy, Postgres and the backup job. Caddy requests HTTPS certificates now (DNS must be set).
server$ ./scripts/deploy.sh --infra-only

# 2. Create Dalil's own database + user. Paste the printed DATABASE_URL line into dalil.env.
server$ ./scripts/create-app-db.sh dalil
server$ nano dalil.env
```

3. **Deploy:** GitHub → Actions → **Deploy** → Run workflow (arch `amd64`, deploy ticked).
   Or on the server: `./scripts/deploy.sh ghcr.io/muathomarieh/dalil-server:latest`.

   `deploy.sh` runs a backup, runs database migrations, starts the new version, waits for
   `/health`, then switches traffic over. If the new version is not healthy it removes it and keeps
   the old one running.

4. **Load the reference data** (places, AR experiences, achievements, digital products) — **never
   demo users in production**:
```bash
server$ docker compose run --rm migrate seed --skip-demo-users --env production
```

5. **Check it works** (from your Mac):
```bash
mac$ curl https://api.dalil.example.com/health          # {"status":"ok"}
mac$ curl -s https://api.dalil.example.com/v1/places | head -c 300
mac$ open https://dalil.example.com/privacy/
```

6. **Check backups work:** `server$ ./scripts/backup-now.sh` then `./scripts/backup-now.sh --list`.

---

## 11. Point the iOS app at the server

`Dalil/Config/Release.xcconfig` is committed and holds no secrets. Set:
```
API_BASE_URL = https:/$()/api.dalil.example.com
```
(`//` starts a comment in xcconfig files, hence `https:/$()/`. No trailing `/v1`.)

Release builds (Archive, TestFlight, App Store) then use the live server. Debug builds keep using
`http://localhost:8080`. Check that `GOOGLE_CLIENT_ID` is set (in `Secrets.xcconfig` or the xcconfig)
and matches `GOOGLE_CLIENT_ID` in `dalil.env`.

Test with a TestFlight build: sign up, upload a profile photo (it should load from
`https://media.dalil.example.com/...`), and make a sandbox IAP purchase.

---

## 12. Backups and the restore drill

**What is backed up:** every database (and Postgres roles) every night at `BACKUP_TIME`
(03:30 Amman time by default), plus before each deploy. Backups are encrypted with `RESTIC_PASSWORD`,
deduplicated, and stored in R2 `dalil-backups`. Kept: 14 daily, 8 weekly, 6 monthly.

**Not backed up (on purpose):** images (already in R2, which is replicated by Cloudflare), HTTPS
certificates (re-issued automatically), the server itself (rebuilt from this repo). Keep copies of
`/srv/stack/.env` and `dalil.env` in your password manager.

```bash
server$ ./scripts/backup-now.sh                 # back up now
server$ ./scripts/backup-now.sh --list          # list snapshots
server$ ./scripts/restore.sh --list dalil       # snapshots of one database
```

**Restore drill — do it once now, then every few months.** A backup you never restored is a guess.
```bash
server$ ./scripts/restore.sh dalil              # restores the latest snapshot into dalil_restore_<time>
```
This **does not touch the live database**. It prints row counts per table so you can compare them with
what you expect. Then remove the copy with the `DROP DATABASE` command it prints.

**Real restore** (data was lost or broken):
```bash
server$ ./scripts/restore.sh dalil <snapshot-id> --swap
```
It restores into a scratch database, asks you to type `dalil` to confirm, stops the API for a few
seconds, swaps the databases, restarts the API and checks `/health`. The old data is kept as
`dalil_before_restore_<time>` until you drop it.

**Whole server lost?** New VPS → §7 → §8 (restore the env files from your password manager) →
`./scripts/deploy.sh --infra-only` → `./scripts/create-app-db.sh dalil` (paste the new URL) →
`./scripts/restore.sh dalil latest --swap` → deploy (§10 step 3) → update DNS if the IP changed.

---

## 13. Monitoring and logs

* **Uptime:** create a free monitor at [UptimeRobot](https://uptimerobot.com) or
  [Better Stack](https://betterstack.com/uptime): HTTP(S) keyword monitor on
  `https://api.dalil.example.com/health`, keyword `ok`, every 5 minutes, alerts to your email/phone.
  Add `https://dalil.example.com/` too.
* **Backups:** create a free check at [healthchecks.io](https://healthchecks.io) (period 1 day,
  grace 2 hours) and put its ping URL in `BACKUP_HEALTHCHECK_URL` in `.env`, then
  `./scripts/deploy.sh --infra-only`. You get an email if a nightly backup fails or does not run.
* **Certificates:** Caddy renews them; Let's Encrypt emails `ACME_EMAIL` if something is wrong.

Logs and status:
```bash
server$ ./scripts/logs.sh --status             # containers, health, memory, disk
server$ ./scripts/logs.sh dalil-api            # follow the API log (Ctrl+C to stop)
server$ ./scripts/logs.sh caddy --since 1h     # HTTP access log (JSON)
server$ ./scripts/logs.sh postgres             # slow queries (>500 ms) are logged here
```
Docker keeps up to 100 MB of logs per container and deletes older ones automatically.

---

## 14. Updating, rollbacks, rotating secrets

| Task | How |
|---|---|
| Deploy a new server version | GitHub → Actions → Deploy |
| Undo the last deploy | `./scripts/deploy.sh --rollback` (does not undo migrations; see below) |
| Apply an edited `dalil.env` | `./scripts/deploy.sh --restart` (zero downtime) |
| Apply an edited `.env` / `Caddyfile` | `./scripts/deploy.sh --infra-only` |
| Ubuntu security updates | automatic (reboots at 04:00 when required; containers restart by themselves) |
| Docker itself | monthly: `sudo apt update && sudo apt upgrade` |
| Caddy / Postgres minor updates | `docker compose pull caddy postgres && ./scripts/deploy.sh --infra-only` (Postgres restarts: a few seconds of errors) |
| Postgres major upgrade (18 → 19) | Plan it: back up, `restore.sh` into a new server/volume running 19, test, switch. Do not just change the image tag. |

**Migrations and rollbacks:** `--rollback` brings back the previous code but not the previous schema.
Write migrations so the previous version still works (add columns/tables; remove old ones one
release later). If a migration damages data, restore the automatic pre-deploy backup (§12).

**Rotating secrets** (do it if a secret may have leaked, or when someone with access leaves):

| Secret | Steps | Effect on users |
|---|---|---|
| `JWT_SECRET` | edit `dalil.env`, `./scripts/deploy.sh --restart` | none noticeable: access tokens (15 min) become invalid and the app refreshes them with its refresh token |
| Dalil DB password | `./scripts/create-app-db.sh dalil --reset-password`, paste into `dalil.env`, `./scripts/deploy.sh --restart` | a few seconds of errors between the two steps |
| R2 media keys | create a new token (§6.1), update `dalil.env`, `--restart`, delete the old token | none |
| R2 backup keys | new token (§6.2), update `.env`, `--infra-only`, delete the old one | none |
| `POSTGRES_PASSWORD` | `docker compose exec postgres psql -U postgres -c "ALTER ROLE postgres PASSWORD 'NEW'"`, then update `.env` and `--infra-only`. (Changing `.env` alone does nothing: Postgres only reads it on first start.) | none |
| `RESTIC_PASSWORD` | `docker compose exec backup restic key add` (enter new), update `.env`, `--infra-only`, then `restic key list` / `restic key remove <old-id>` | none |
| `PAYMENT_WEBHOOK_SECRET` | coordinate with the payment provider's dashboard | webhooks fail until both match |
| GitHub deploy key | new key pair (§9.1), update secrets, remove the old line from `~/.ssh/authorized_keys` on the server | none |

---

## 15. Adding a second app to the same server

Each app gets: its own subdomain(s), its own database and database user, its own env file, its own
container with a memory limit. They share Caddy, Postgres and the nightly backups.

1. **DNS:** add `A`/`AAAA` records for `api.otherapp` → `SERVER_IP` (§5).
2. **Database:** `server$ ./scripts/create-app-db.sh otherapp` → put the URL in
   `/srv/stack/otherapp.env` (`chmod 600`). That user can only connect to its own database.
3. **Compose:** in `deploy/docker-compose.prod.yml`, copy the commented `example-app` block, rename
   it `otherapp-api`, set `env_file: [./otherapp.env]`, `image: ${OTHERAPP_IMAGE:?...}` and a memory
   limit. Add `OTHERAPP_IMAGE=...` to `.env`. Its container must listen on port 8080 and have a
   `/health` endpoint (or adjust the healthcheck).
4. **Caddy:** copy the commented `api.example-app` block in `deploy/Caddyfile`, rename it, and point
   `dynamic a { name otherapp-api ... }` at the new service.
5. **Deploy it:**
```bash
server$ ./scripts/deploy.sh --infra-only     # picks up the Caddyfile
server$ APP_SERVICE=otherapp-api APP_ENV_FILE=otherapp.env APP_IMAGE_VAR=OTHERAPP_IMAGE \
        APP_DB=otherapp APP_MIGRATE_SERVICE= APP_HOST=api.otherapp ./scripts/deploy.sh
```
   (Set `APP_MIGRATE_SERVICE` to a migrate service name if the app has one, like Dalil's `migrate`.)
6. Backups include the new database automatically. Add an uptime monitor for its `/health`.

**Resource isolation:** the memory limits (`deploy.resources.limits.memory`) stop one app from using
all the RAM. On a 4 GB server, budget roughly: Postgres 1.5 GB, Dalil 768 MB, Caddy 256 MB,
backup 512 MB (only at night), leaving ~1 GB for another app and the OS. Go to 8 GB before a third app.

**Trade-offs of one shared server:**
* One server = **one point of failure**: if it goes down, every app is down (backups protect the data,
  not the uptime).
* **Shared maintenance windows:** Postgres or OS updates/restarts affect every app at once.
* A traffic spike or bug in one app can slow the others (limited, not prevented, by memory limits).
* A security problem in one app's container is closer to the others than on separate servers.
* In return: one bill, one thing to maintain, one backup system. For small apps this is the right call.

---

## 16. Scaling: when to change the setup

| Sign | Do this |
|---|---|
| CPU constantly > 70%, or RAM/swap full (`./scripts/logs.sh --status`) | Resize the VPS (Hetzner/DO: a few clicks, a minute of downtime). |
| Database > ~20 GB, you need point-in-time recovery, or uptime is now business-critical | Move Postgres to a managed service (DigitalOcean Managed PostgreSQL, AWS RDS, Neon, Crunchy Bridge) and change `DATABASE_URL` (with `?tlsmode=require`). Restore from a backup into it. |
| One app's traffic starts hurting the others, or different apps need different update schedules | Give that app its own VPS, using the same `deploy/` kit. |
| You need zero downtime even during server maintenance | Two app servers behind a load balancer + managed Postgres. Not needed for a while. |
| Lots of uploads | Nothing — images already bypass the server. |

---

## 17. App Store and external accounts (owner checklist)

### Apple
- [ ] **Apple Developer Program** ($99/year). Individual enrollment is fastest; an organization needs
      a D-U-N-S number and shows the company as seller.
- [ ] **App ID** `com.eightbitbiss.Dalil` with the **Sign in with Apple** capability (Xcode's
      automatic signing adds it when the capability is in the target).
- [ ] **Services ID / Sign in with Apple key: not needed for login.** The app signs in natively;
      the server only checks that the identity token's audience is the bundle id (`APPLE_BUNDLE_ID`).
      A Services ID is only for web or Android sign-in. A **key (.p8)** becomes necessary only if the
      server revokes Apple tokens when an account is deleted — Apple asks apps to do this
      (see §19).
- [ ] **App Store Connect → My Apps → New App.** Then App Information → **Apple ID** (a number) →
      `APPLE_APP_APPLE_ID` in `dalil.env`. Without it, only sandbox/TestFlight purchases are accepted.
- [ ] **Agreements, Tax, and Banking:** sign the **Paid Apps** agreement and add bank + tax details.
      In-app purchases do not work until this is done.
- [ ] **In-app purchases** — the product ids must match exactly (`server/Sources/App/Features/Store/StoreSeed.swift`,
      `Dalil/Resources/Dalil.storekit`):

| Product ID | Type | Note |
|---|---|---|
| `com.dalil.ar.petra.premium` | Non-consumable | Petra Premium AR Tour |
| `com.dalil.ar.jerash.premium` | Non-consumable | Jerash Time Travel AR |
| `com.dalil.guide.amman.food` | Non-consumable | Amman Food Guide |
| `com.dalil.guide.wadirum.nightsky` | Non-consumable | Wadi Rum Night Sky Guide |
| `com.dalil.cosmetic.frame.golden` | Non-consumable | Golden Profile Frame |
| `com.dalil.pro.monthly` | Auto-renewable subscription, 1 month, group "Dalil Pro" | Dalil Pro |

   The price charged is the one you set in App Store Connect; the server's price is for display only,
   so keep them close. Each product needs a display name, description, and a review screenshot.
- [ ] **App Store Server Notifications (V2)** — for later: URL
      `https://api.dalil.example.com/v1/webhooks/appstore` once the server supports it (§19). It
      tells the server about refunds and subscription renewals/cancellations as they happen.
- [ ] **Privacy policy URL:** `https://dalil.example.com/privacy/` · **Support URL:**
      `https://dalil.example.com/` · fill in **App Privacy** answers to match the policy.
- [ ] The pages in `deploy/site/dalil/` are **templates**. Replace every `[BRACKETED]` value and the
      example email, have a lawyer review them, remove the yellow "TEMPLATE" box and the `noindex`
      tag, then copy them to the server (§8.1 or the Deploy workflow).

### Google
- [ ] Google Cloud Console → **APIs & Services → Credentials**: the iOS OAuth client already exists
      (its id is `GOOGLE_CLIENT_ID` in `dalil.env` and the xcconfig).
- [ ] **OAuth consent screen:** app name, support email, logo, privacy policy URL, authorized domain
      `example.com`, then **Publish app** ("In production"). In "Testing" mode only listed test users
      can sign in.

### Payments for the marketplace (physical goods and experiences)
Apple's rules: digital items must use in-app purchase; physical goods and real-world experiences
must **not**. So the marketplace needs a card payment provider. Stripe does not onboard Jordanian
businesses. Options that serve Jordan:

| Provider | Notes |
|---|---|
| **HyperPay** | Founded in Amman; cards, Apple Pay, local schemes; common with Jordanian banks. |
| **Tap Payments** | Strong in GCC, supports Jordan; modern API, hosted checkout, Apple Pay. |
| **PayTabs** | MENA-wide, supports Jordan; hosted payment pages. |

What you need: a registered business (commercial registration), a Jordanian business bank account,
KYC documents, a website with terms + refund/delivery policy (the `dalil.example.com` pages), and
the provider's API keys.
What the code needs: one new file implementing the `PaymentProvider` protocol
(`server/Sources/App/Features/Store/Payments/`), one line in `PaymentProviders.make`, its API keys as
new env variables, and its webhook pointed at `https://api.dalil.example.com/v1/webhooks/payments/<provider>`.

---

## 18. Security checklist

- [ ] Secrets only in `/srv/stack/.env` and `/srv/stack/dalil.env` (mode 600) and your password
      manager. Never in git, Slack, email or screenshots. `deploy/.gitignore` blocks `*.env`.
- [ ] `JWT_SECRET` and `PAYMENT_WEBHOOK_SECRET`: 48 random bytes (`openssl rand -base64 48`); the
      server refuses anything under 32 bytes.
- [ ] `PAYMENT_PROVIDER` is `disabled` or a real provider (never `mock`) and `APPLE_ALLOW_XCODE_TRANSACTIONS` is off (the server enforces both).
- [ ] Postgres has no `ports:` and lives on an internal Docker network. Never add `ports:` to
      postgres or apps — Docker's published ports bypass the ufw firewall.
- [ ] SSH: keys only, root login disabled, fail2ban on (bootstrap script). Protect your Mac's key
      with a passphrase. Remove keys you no longer use from `~/.ssh/authorized_keys`.
- [ ] Automatic security updates on; `sudo apt upgrade` monthly for Docker.
- [ ] Backups encrypted (restic, `RESTIC_PASSWORD`), stored off-server, separate R2 token, restore
      drill done.
- [ ] Each app has its own database user that cannot read other apps' databases.
- [ ] Containers run as non-root (`vapor` user), with `no-new-privileges` and dropped capabilities.
- [ ] HTTPS everywhere with HSTS (Caddy). If the Cloudflare proxy is on: SSL mode **Full (strict)**.
- [ ] Cloudflare account and registrar account protected with 2FA; GitHub account with 2FA.
- [ ] **TODO — rate limiting:** `RateLimitMiddleware` is a no-op today. Add real limits (especially
      on `/v1/auth/*`) before a public launch (§19).
- [ ] **TODO — upload size:** a presigned R2 `PUT` cannot enforce the 10 MB limit (§19).

---

## 19. Server changes needed before launch

These are code changes in `server/`, not deployment steps:

1. ~~Production cannot boot without a real payment provider.~~ Done: `PAYMENT_PROVIDER=disabled`
   boots normally and answers marketplace checkout with 503 (IAP-only launch). A real provider is
   still needed before marketplace checkout can go live (§17).
2. **Rate limiting:** implement `RateLimitMiddleware` (per IP for auth endpoints, per user for writes).
   Behind Caddy the client IP is in `X-Forwarded-For`.
3. **Upload size on R2:** switch to a presigned POST policy with `content-length-range`, or verify
   object size after upload (`HEAD`) before accepting the URL.
4. **Sign in with Apple token revocation on account deletion** (Apple guideline 5.1.1(v)): store the
   authorization code / refresh token at sign-in and call Apple's `/auth/revoke` on `DELETE /v1/me`.
   Needs a Sign in with Apple key (.p8), Key ID and Team ID as new env variables.
5. **App Store Server Notifications V2** endpoint (refunds, renewals, expirations), verified with the
   same `SignedDataVerifier`.

---

## 20. Troubleshooting

| Symptom | Check |
|---|---|
| `deploy.sh` says "dalil-api is not healthy" | The log printed above it. Usually a missing/invalid variable in `dalil.env` (the server lists them). |
| Browser/app: certificate error | `./scripts/logs.sh caddy`. DNS must point at the server and ports 80/443 must be open. With the Cloudflare proxy on, SSL mode must be Full (strict). |
| `curl: Could not resolve host` | DNS record missing or not yet propagated: `dig +short api.dalil.example.com`. |
| `permission denied ... docker.sock` | Log out and in again after bootstrap (group membership). |
| Image uploads fail | `S3_*` and `MEDIA_BASE_URL` in `dalil.env`; R2 token scoped to `dalil-media` with Read & Write. |
| Google sign-in rejected | `GOOGLE_CLIENT_ID` must be the **iOS** client id, same as in the app. Consent screen published. |
| Apple purchases rejected in production | `APPLE_APP_APPLE_ID` set; product ids match §17; Paid Apps agreement active. |
| Disk full | `./scripts/logs.sh --status`; `docker system prune` removes unused images. |
| Locked out of SSH | Use the provider's web console (Hetzner/DO/Vultr/Lightsail all have one). |
