# Renta UG: deploy checklist + keys

The code lives on GitHub (`shofascompany/Renta-UG`, branch `main`). Netlify builds the live site
(`https://rentaug.store`) from it. **Keys never go to GitHub**: they live in Netlify's environment variables.

| File (on your computer) | Goes to GitHub? | What it holds |
|---|---|---|
| `.env` | No (`.gitignore`) | Secret keys for `npm run server` on your computer |
| `.env.netlify` | No (`.gitignore`) | Every key Netlify needs, ready to import |
| `.env.production` | Yes, on purpose | Only PUBLIC values (Supabase address, anon key, public notification key), already built into the website |
| `.env.example` | Yes | Empty template |

`PERMANENT_ACCOUNT_PASSWORD` stays in `.env` only (used by `npm run permanent-account` on your computer). Don't put it in `.env.netlify`.

---

## Launch checklist (in this order)

### 1. Update the database first
Supabase → **SQL Editor** → open `database/update_existing.sql` → paste all → **Run**.
Safe to run again; keeps all data. The new app needs it (payments, mobile money numbers, rent months,
error reports, health checks, adding tenants by email or phone, subscriptions, the permanent account).

Then, on your computer, in this project folder: **`npm run permanent-account`**. It sets the fixed password of the
permanent landlord account (ngumisiriza@gmail.com) from `PERMANENT_ACCOUNT_PASSWORD` in your private `.env`, then
test-signs in and prints `sign-in test: OK`. Run it again whenever you want to repair that account. The password is
never in the code or on Netlify.

### 2. Upload the code to GitHub
GitHub Desktop → this repository → write a summary (e.g. "Mobile money, health checks, legal pages") →
**Commit to main** → **Push origin**. Netlify starts building by itself.

### 3. Keys in Netlify (once, and whenever a key changes)
Netlify → your site → **Site configuration → Environment variables → Add a variable → Import from a .env file**.
Open `.env.netlify`, copy everything, paste, keep **All scopes**, import.
Delete any old variables that are no longer used: `RELWORX_API_KEY`, `RELWORX_ACCOUNT_NO`, `PAYMENTS_TEST_MODE`,
`PAYMENT_EMAIL_FALLBACK`, `FLW_SECRET_KEY`, `FLW_WEBHOOK_HASH`, `SSENTEZO_*`, `PAYMENT_PROVIDER`.
The text-message keys (`AT_USERNAME`, `AT_API_KEY`, `AT_SENDER_ID`) are optional: without them SMS is simply off.

### 4. Deploy
Netlify → **Deploys → Trigger deploy → Deploy site** (needed after changing keys: `VITE_…` keys are built into the app).

### 5. Check it is working
1. Supabase → **Authentication → URL Configuration** → Site URL `https://rentaug.store`.
2. Open `https://rentaug.store/admin2026` → **Health & settings** → **Run checks now** → all green.
3. Sign up a test tenant, add them as a landlord with their email, connect with the code, send a test payment and confirm it.

---

## The keys

| Variable | What it is | Where to get it | Secret? |
|---|---|---|---|
| `VITE_SUPABASE_URL` | Supabase project address | Supabase → Project Settings → API | No |
| `VITE_SUPABASE_ANON_KEY` | Public key used in the browser | Supabase → API keys → `anon` | No (protected by database rules) |
| `SUPABASE_SERVICE_ROLE_KEY` | Full-power key for server functions | Supabase → API keys → `service_role` | **YES** |
| `VITE_VAPID_PUBLIC_KEY` | Phone notifications (public half) | `npx web-push generate-vapid-keys` | No |
| `VAPID_PRIVATE_KEY` | Phone notifications (private half) | Same command | **YES** |
| `VAPID_SUBJECT` | Contact for phone notifications | `mailto:` + your support email | No |
| `CLIENT_URL` | Live address | `https://rentaug.store` | No |
| `SMTP_USER` | Gmail that sends sign-up codes | Your Renta UG Gmail | No |
| `SMTP_PASS` | That Gmail's **App password** | Google Account → Security → 2-Step Verification → App passwords | **YES** |
| `MAIL_FROM` | Sender name on emails | `Renta UG <the same Gmail>`, or with Resend `Renta UG <no-reply@your-domain>` | No |
| `RESEND_API_KEY` | Sends emails through Resend instead of Gmail (better inbox delivery). When set with `MAIL_FROM`, Resend is used | Resend → **API Keys** → Create API key (Sending access) | **YES** |
| `MAIL_REPLY_TO` | Optional, Resend only: where replies go | Your support email | No |
| `VITE_SUPPORT_EMAIL` | Contact on Privacy / Terms / Delete-account pages | An email you read | No |
| `VITE_GOOGLE_CLIENT_ID` | Continue with Google: the Client ID of the **Web application** OAuth client (ends in `.apps.googleusercontent.com`). Empty = no Google button | Google Cloud → project RentAug → Google Auth Platform → Clients | No (public by design) |
| `GOOGLE_CLIENT_ID` | The **same** Client ID, for the server check (`google-auth` function). Must equal `VITE_GOOGLE_CLIENT_ID` | Same place | No |
| `GOOGLE_ALLOWED_ORIGINS` | (optional) Extra website addresses allowed to use Google sign-in, comma separated. `https://rentaug.store`, `https://www.rentaug.store`, `http://localhost:5173` are always allowed | — | No |
| `SITE_URL` | (optional) The address put in password-reset emails. Netlify's own `URL` is used when this is empty | `https://rentaug.store` | No |
| `AT_USERNAME` | SMS to tenants (Africa's Talking, MTN + Airtel). `sandbox` for testing (no real SMS) | africastalking.com → your app → its username | No |
| `AT_API_KEY` | SMS: the API key of that app | Africa's Talking → Settings → API Key | **YES** |
| `AT_SENDER_ID` | (optional) SMS sender name, e.g. `RENTAUG`, once Africa's Talking approves it | Africa's Talking → SMS → Sender IDs | No |
| `SMS_TYPES` | (optional) Which notices are texted. Default `payment,reminder,rent_due,status` (not landlord messages, to save money) | — | No |

**Mobile money** needs no keys: each landlord adds their MTN / Airtel number in the app
(**Payments → Mobile money numbers**). Tenants send money from their own phone; the landlord confirms it.

---

## What runs on Netlify

| Netlify function | Job |
|---|---|
| `push-sweep` | Every minute: tenancy-agreement reminders, then phone notifications, then SMS (each notice texted once) |
| `health-check` | Every 20 minutes: database, sign-in, email, notifications, waiting payments, app errors |
| `signup` | Creates a tenant account from an email and a password (no emailed code) |
| `google-auth` | Continue with Google: checks Google's token, signs in / creates the account, links or unlinks Google (never merges an existing account without its password) |
| `admin` | Main admin: landlords, delete an account, delete all users (with archive), run checks now |
| `first-login`, `phone-sign-in`, `tenant-account` | First sign-in, sign-in by phone, app access for tenants |
| `invite` | Opens the one-time links landlords send on WhatsApp (made in `tenant-account`) |
| `inbox` | Landlords and the main admin: delete a message from their own inbox |
| `room` | Room stickers: opens a scanned QR code or typed 8-digit room code and says which room it is |
| `password` | "Forgot password": emails the reset link (never for the permanent account, whose password is fixed) |

## If a key leaks
Make a new one straight away (Supabase, Gmail app password, or `npx web-push generate-vapid-keys`),
update it in Netlify and in `.env` / `.env.netlify`, then redeploy. The old key stops working once replaced.
