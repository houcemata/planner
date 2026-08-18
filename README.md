# CEO Focus OS — Supabase Push Edition

## Before GitHub/Vercel

1. In Supabase Dashboard → Authentication → Sign In / Providers (or Auth settings), turn **Allow anonymous sign-ins ON**.
2. Open `supabase-setup.sql`, replace `YOUR_PROJECT_REF` with your actual project ref, and run the whole script in SQL Editor.
3. In `config.js`, replace:
   - `SUPABASE_URL`
   - `SUPABASE_PUBLISHABLE_KEY`
   The VAPID public key is already filled in and is safe to commit.
4. Deploy the Edge Function in `supabase/functions/send-task-reminders/index.ts`.
   - Mobile-friendly option: Supabase Dashboard → Edge Functions → create `send-task-reminders` → paste `index.ts`.
   - Make sure JWT verification is OFF for this function; it authenticates the Cron request using `X-Cron-Secret`.
5. In Supabase Dashboard → Edge Functions → Secrets, add the four values from the separate `SUPABASE_PRIVATE_SETUP.txt` file.
6. Deploy the frontend to Vercel.
7. On iPhone: open the Vercel URL in Safari → Share → Add to Home Screen → open the installed app → Settings → Enable push notifications.

## Important
Do NOT commit `SUPABASE_PRIVATE_SETUP.txt`. It is intentionally outside this repository ZIP.

## Why anonymous auth?
It gives this personal app a real `auth.uid()` without making you enter email/password. Every table uses RLS so the current user can only access their own rows.

If you clear Safari/site data or sign out, an anonymous account cannot be recovered. If you later want cross-device sync, convert to email/Google auth.
