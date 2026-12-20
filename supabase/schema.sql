-- Shidoi Bets: Supabase schema
-- Run this file in Supabase SQL Editor.
-- Points are arcade progression points only; no wagering or stake/loss mechanics.

create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  username text not null unique check (char_length(username) between 2 and 24),
  role text not null default 'player' check (role in ('player','admin')),
  points bigint not null default 0 check (points >= 0),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.point_transactions (
  id bigint generated always as identity primary key,
  user_id uuid not null references public.profiles(id) on delete cascade,
  actor_id uuid references auth.users(id) on delete set null,
  amount bigint not null check (amount <> 0),
  reason text not null check (char_length(reason) between 2 and 160),
  created_at timestamptz not null default now()
);

create index if not exists point_transactions_user_created_idx
  on public.point_transactions(user_id, created_at desc);

alter table public.profiles enable row level security;
alter table public.point_transactions enable row level security;

-- Table privileges are separate from RLS policies; authenticated users need SELECT grants.
grant usage on schema public to authenticated;
grant select on table public.profiles to authenticated;
grant select on table public.point_transactions to authenticated;

create or replace function public.current_user_is_admin()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.profiles
    where id = auth.uid() and role = 'admin'
  );
$$;

revoke all on function public.current_user_is_admin() from public;
grant execute on function public.current_user_is_admin() to authenticated;

drop policy if exists "Players read own profile and admins read all" on public.profiles;
create policy "Players read own profile and admins read all"
on public.profiles for select to authenticated
using (id = auth.uid() or public.current_user_is_admin());

drop policy if exists "Players read own point history and admins read all" on public.point_transactions;
create policy "Players read own point history and admins read all"
on public.point_transactions for select to authenticated
using (user_id = auth.uid() or exists (
  select 1 from public.profiles me where me.id = auth.uid() and me.role = 'admin'
));

-- No client-side insert/update policies are granted on profiles or transactions.
-- Profile creation is handled by a trusted trigger.
create or replace function public.create_profile_for_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  chosen_name text;
begin
  chosen_name := coalesce(
    nullif(trim(new.raw_user_meta_data ->> 'username'), ''),
    'Jogador-' || substr(new.id::text, 1, 8)
  );

  insert into public.profiles (id, username)
  values (new.id, chosen_name);

  return new;
end;
$$;

drop trigger if exists on_auth_user_created_profile on auth.users;
create trigger on_auth_user_created_profile
after insert on auth.users
for each row execute procedure public.create_profile_for_new_user();

-- Only admins can adjust another player's points.
create or replace function public.admin_adjust_points(
  target_user_id uuid,
  point_delta bigint,
  adjustment_reason text
)
returns bigint
language plpgsql
security definer
set search_path = ''
as $$
declare
  actor_role text;
  new_total bigint;
begin
  select role into actor_role
  from public.profiles
  where id = auth.uid();

  if actor_role is distinct from 'admin' then
    raise exception 'Apenas administradores podem ajustar pontos.';
  end if;

  if point_delta = 0 or char_length(trim(adjustment_reason)) < 2
     or char_length(adjustment_reason) > 160 then
    raise exception 'Ajuste ou justificativa inválida.';
  end if;

  update public.profiles
  set points = points + point_delta, updated_at = now()
  where id = target_user_id and points + point_delta >= 0
  returning points into new_total;

  if not found then
    raise exception 'Jogador não encontrado ou saldo insuficiente para este ajuste.';
  end if;

  insert into public.point_transactions(user_id, actor_id, amount, reason)
  values (target_user_id, auth.uid(), point_delta, trim(adjustment_reason));

  return new_total;
end;
$$;

revoke all on function public.admin_adjust_points(uuid, bigint, text) from public;
grant execute on function public.admin_adjust_points(uuid, bigint, text) to authenticated;

-- Arcade rewards are recorded through this server-side function.
-- Players can earn points from completed mini-games; they cannot debit or stake points.
create or replace function public.award_arcade_points(
  point_amount bigint,
  reward_reason text
)
returns bigint
language plpgsql
security definer
set search_path = ''
as $$
declare
  new_total bigint;
begin
  if auth.uid() is null then
    raise exception 'É necessário entrar na conta.';
  end if;
  if point_amount < 1 or point_amount > 100 or
     char_length(trim(reward_reason)) < 2 or char_length(reward_reason) > 160 then
    raise exception 'Recompensa inválida.';
  end if;

  update public.profiles
  set points = points + point_amount, updated_at = now()
  where id = auth.uid()
  returning points into new_total;

  if not found then
    raise exception 'Perfil não encontrado.';
  end if;

  insert into public.point_transactions(user_id, actor_id, amount, reason)
  values (auth.uid(), auth.uid(), point_amount, trim(reward_reason));

  return new_total;
end;
$$;

revoke all on function public.award_arcade_points(bigint, text) from public;
grant execute on function public.award_arcade_points(bigint, text) to authenticated;
