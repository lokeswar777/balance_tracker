create table if not exists public.accounts (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  name text not null check (char_length(btrim(name)) between 1 and 60),
  created_at timestamptz not null default now()
);

create unique index if not exists accounts_user_name_idx
  on public.accounts (user_id, lower(btrim(name)));

alter table public.accounts enable row level security;

drop policy if exists "Users can view their own accounts" on public.accounts;
create policy "Users can view their own accounts"
  on public.accounts for select
  to authenticated
  using ((select auth.uid()) = user_id);

drop policy if exists "Users can add their own accounts" on public.accounts;
create policy "Users can add their own accounts"
  on public.accounts for insert
  to authenticated
  with check ((select auth.uid()) = user_id);

drop policy if exists "Users can rename their own accounts" on public.accounts;
create policy "Users can rename their own accounts"
  on public.accounts for update
  to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

drop policy if exists "Users can remove their own accounts" on public.accounts;
create policy "Users can remove their own accounts"
  on public.accounts for delete
  to authenticated
  using ((select auth.uid()) = user_id);

grant select, insert, update, delete on public.accounts to authenticated;

create table if not exists public.balance_history (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  account_id uuid references public.accounts (id) on delete cascade,
  amount numeric(15, 2) not null,
  note text check (char_length(note) <= 240),
  recorded_at timestamptz not null default now(),
  created_at timestamptz not null default now()
);

-- Balances may be negative (e.g. overdrawn accounts). Drop the old
-- non-negative check on databases created before this was allowed.
alter table public.balance_history
  drop constraint if exists balance_history_amount_check;

-- Databases created before accounts existed need the new column.
alter table public.balance_history
  add column if not exists account_id uuid references public.accounts (id) on delete cascade;

-- Deleting an account also deletes its balance history. Databases created
-- earlier used "on delete restrict", so recreate the foreign key.
alter table public.balance_history
  drop constraint if exists balance_history_account_id_fkey;
alter table public.balance_history
  add constraint balance_history_account_id_fkey
  foreign key (account_id) references public.accounts (id) on delete cascade;

create index if not exists balance_history_user_recorded_idx
  on public.balance_history (user_id, recorded_at desc, created_at desc, id);

alter table public.balance_history enable row level security;

drop policy if exists "Users can view their own balance history" on public.balance_history;
create policy "Users can view their own balance history"
  on public.balance_history for select
  to authenticated
  using ((select auth.uid()) = user_id);

drop policy if exists "Users can add to their own balance history" on public.balance_history;
create policy "Users can add to their own balance history"
  on public.balance_history for insert
  to authenticated
  with check (
    (select auth.uid()) = user_id
    and (account_id is null or exists (
      select 1 from public.accounts a
      where a.id = account_id and a.user_id = (select auth.uid())
    ))
  );

drop policy if exists "Users can edit their own balance history" on public.balance_history;
create policy "Users can edit their own balance history"
  on public.balance_history for update
  to authenticated
  using ((select auth.uid()) = user_id)
  with check (
    (select auth.uid()) = user_id
    and (account_id is null or exists (
      select 1 from public.accounts a
      where a.id = account_id and a.user_id = (select auth.uid())
    ))
  );

drop policy if exists "Users can remove their own balance history" on public.balance_history;
create policy "Users can remove their own balance history"
  on public.balance_history for delete
  to authenticated
  using ((select auth.uid()) = user_id);

grant select, insert, update, delete on public.balance_history to authenticated;
