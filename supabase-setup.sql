-- CEO Focus OS - Supabase setup
-- Run this in Supabase SQL Editor on the NEW project.
-- Before running, replace YOUR_PROJECT_REF below with your project ref.
-- This script creates tables, RLS policies, Vault secrets, and a 1-minute Cron job.

create extension if not exists pg_cron;
create extension if not exists pg_net;
create extension if not exists supabase_vault;

create table if not exists public.tasks (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  title text not null check (char_length(title) between 1 and 300),
  priority text not null default 'mid' check (priority in ('important','mid','low')),
  scheduled_at timestamptz not null,
  notes text not null default '',
  notify boolean not null default true,
  done boolean not null default false,
  completed_at timestamptz,
  notified_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists tasks_due_idx on public.tasks (scheduled_at) where done=false and notify=true and notified_at is null;
create index if not exists tasks_user_idx on public.tasks (user_id, scheduled_at);

create table if not exists public.weekly_plans (
  user_id uuid not null references auth.users(id) on delete cascade,
  week_start date not null,
  theme text not null default '',
  why text not null default '',
  anchors jsonb not null default '{}'::jsonb,
  anchor_status jsonb not null default '{}'::jsonb,
  updated_at timestamptz not null default now(),
  primary key (user_id, week_start)
);

create table if not exists public.captures (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  text text not null check (char_length(text) between 1 and 1000),
  type text not null default 'Idea',
  created_at timestamptz not null default now()
);

create table if not exists public.focus_sessions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  started_on date not null,
  minutes integer not null check (minutes between 1 and 1440),
  task text not null default 'Deep work',
  created_at timestamptz not null default now()
);

create table if not exists public.push_subscriptions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  endpoint text not null,
  p256dh text not null,
  auth text not null,
  user_agent text not null default '',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique(user_id, endpoint)
);
create index if not exists push_subscriptions_user_idx on public.push_subscriptions(user_id);

alter table public.tasks enable row level security;
alter table public.weekly_plans enable row level security;
alter table public.captures enable row level security;
alter table public.focus_sessions enable row level security;
alter table public.push_subscriptions enable row level security;

-- Recreate policies safely.
drop policy if exists "tasks_owner_all" on public.tasks;
create policy "tasks_owner_all" on public.tasks for all to authenticated
using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);

drop policy if exists "weekly_owner_all" on public.weekly_plans;
create policy "weekly_owner_all" on public.weekly_plans for all to authenticated
using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);

drop policy if exists "captures_owner_all" on public.captures;
create policy "captures_owner_all" on public.captures for all to authenticated
using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);

drop policy if exists "focus_owner_all" on public.focus_sessions;
create policy "focus_owner_all" on public.focus_sessions for all to authenticated
using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);

drop policy if exists "push_owner_all" on public.push_subscriptions;
create policy "push_owner_all" on public.push_subscriptions for all to authenticated
using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);

-- Keep updated_at accurate.
create or replace function public.set_updated_at()
returns trigger language plpgsql set search_path = '' as $$
begin new.updated_at = now(); return new; end;
$$;
drop trigger if exists tasks_set_updated_at on public.tasks;
create trigger tasks_set_updated_at before update on public.tasks for each row execute function public.set_updated_at();
drop trigger if exists push_set_updated_at on public.push_subscriptions;
create trigger push_set_updated_at before update on public.push_subscriptions for each row execute function public.set_updated_at();
drop trigger if exists weekly_set_updated_at on public.weekly_plans;
create trigger weekly_set_updated_at before update on public.weekly_plans for each row execute function public.set_updated_at();

-- Secrets used only by Postgres Cron -> Edge Function.
-- Safe to rerun only once on a fresh project; if names already exist, delete/replace them in Vault.
select vault.create_secret('https://YOUR_PROJECT_REF.supabase.co', 'ceo_focus_project_url');
select vault.create_secret('Y8EtW1nG5ypE40IXsG89Q7bww2bC2mbDSaDdTkSSauU', 'ceo_focus_cron_secret');

-- Run the reminder Edge Function every minute.
select cron.unschedule(jobid) from cron.job where jobname='ceo-focus-send-reminders';
select cron.schedule(
  'ceo-focus-send-reminders',
  '* * * * *',
  $cron$
  select net.http_post(
    url := (select decrypted_secret from vault.decrypted_secrets where name='ceo_focus_project_url') || '/functions/v1/send-task-reminders',
    headers := jsonb_build_object(
      'Content-Type','application/json',
      'X-Cron-Secret',(select decrypted_secret from vault.decrypted_secrets where name='ceo_focus_cron_secret')
    ),
    body := '{"source":"supabase-cron"}'::jsonb
  );
  $cron$
);
