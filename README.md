# Everkeep — Time Capsule Website

Responsive time-capsule app with public, user, and admin pages.

## Run locally

1. Install dependencies: `npm install`
2. Copy the provided Supabase settings: `Copy-Item supabase.env.example .env.local` (PowerShell) or `cp supabase.env.example .env.local` (macOS/Linux).
3. Start the local website: `npm run dev`
4. Open **http://localhost:5173**.

The connected Supabase project already has the database schema, row-level security, and private `capsule-media` storage bucket. Do not rerun the legacy initial SQL migration against that project.

### Use Everkeep without an email

On the login or registration screen, choose **Continue without email**. This creates an anonymous Supabase account and saves capsules to the connected database.

Before using guest access, enable it once in Supabase:
1. Open Supabase Dashboard → Authentication → Sign In / Providers.
2. Enable **Allow anonymous sign-ins** (Anonymous Sign-Ins).
3. Save the setting, then reload Everkeep at localhost.

Guest accounts are tied to the current browser. If browser storage is cleared or you use another device, you may lose access to that guest account and its capsules. To keep an account across devices, use normal email/password registration instead.

## Create an admin

1. Register an email/password account and verify it if confirmation is enabled.
2. Run this in Supabase SQL Editor after replacing the email:
   `update public.profiles p set role='admin' from auth.users u where p.id=u.id and u.email='YOUR_ADMIN_EMAIL';`
3. Admin role is read from protected `profiles.role`; client users cannot change their own role.

## Deploy

- Build command: `npm run build`; output directory: `dist`.
- Set `VITE_SUPABASE_URL`, `VITE_SUPABASE_ANON_KEY`, and `VITE_TURNSTILE_SITE_KEY` as host environment variables.
- Configure SPA fallback to `/index.html`.
- Set the Supabase Auth Site URL to `https://everkeep-time-capsule.vercel.app` and add that URL to the allowed redirect URLs.
- Add the hostname `everkeep-time-capsule.vercel.app` (without protocol or path) to the Cloudflare Turnstile widget's allowed hostnames.
- In Supabase Auth → Security and Protection, enable leaked-password protection before accepting public email/password registrations.

## Security and scope

- RLS protects profiles, capsules, and capsule contents.
- Profile role changes are not allowed through browser-side updates.
- Capsules and their contents are saved together through a transactional database function, not localStorage.
- Unlock date and time are entered in the member's local timezone and stored as UTC; due capsules are marked unlocked on load and refreshed while the app is active.
- Photo uploads use the private `capsule-media` bucket with per-user storage policies.
- Scheduled unlock notifications, SMTP configuration, and moderation/report workflows are not yet implemented.
