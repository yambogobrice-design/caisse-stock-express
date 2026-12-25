-- =============================================================================
-- Caisse & Stock Express — schéma Supabase / PostgreSQL
-- Migration 0001 : tables, contraintes, index et profil automatique.
--
-- À exécuter AVANT 0002_rls_and_rpc.sql.
-- Compatible avec l'éditeur SQL Supabase et la CLI (`supabase db push`).
--
-- Conventions :
--   * identifiants UUID générés côté client (idempotence de la synchronisation) ;
--   * horodatages `timestamptz` en UTC (dernière écriture gagnante sur updated_at) ;
--   * montants entiers en FCFA (bigint) ;
--   * suppression logique via `deleted_at` (jamais de suppression physique
--     depuis l'application, afin que la suppression se propage aux autres appareils).
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 1. Profils, boutiques et membres
-- -----------------------------------------------------------------------------

create table if not exists public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  full_name text not null,
  phone text,
  email text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.shops (
  id uuid primary key,
  owner_id uuid not null references auth.users (id) on delete cascade,
  name text not null,
  address text,
  phone text,
  currency text not null default 'FCFA',
  allow_negative_stock boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz
);

create index if not exists shops_owner_idx on public.shops (owner_id);

create table if not exists public.shop_members (
  id uuid primary key,
  shop_id uuid not null references public.shops (id) on delete cascade,
  user_id uuid not null references auth.users (id) on delete cascade,
  role text not null default 'owner',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists shop_members_shop_idx on public.shop_members (shop_id);
create index if not exists shop_members_user_idx on public.shop_members (user_id);

-- -----------------------------------------------------------------------------
-- 2. Catalogue et stock
-- -----------------------------------------------------------------------------

create table if not exists public.categories (
  id uuid primary key,
  shop_id uuid not null references public.shops (id) on delete cascade,
  name text not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz
);

create table if not exists public.products (
  id uuid primary key,
  shop_id uuid not null references public.shops (id) on delete cascade,
  category_id uuid references public.categories (id) on delete set null,
  name text not null,
  reference text,
  description text,
  image_path text,
  purchase_price bigint not null default 0,
  sale_price bigint not null default 0,
  stock_qty bigint not null default 0,
  alert_threshold bigint not null default 5,
  archived boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz
);

create table if not exists public.stock_movements (
  id uuid primary key,
  shop_id uuid not null references public.shops (id) on delete cascade,
  product_id uuid not null references public.products (id) on delete cascade,
  type text not null,
  quantity_change bigint not null,
  reference_type text,
  reference_id text,
  note text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- -----------------------------------------------------------------------------
-- 3. Clients, ventes, paiements et crédits
-- -----------------------------------------------------------------------------

create table if not exists public.customers (
  id uuid primary key,
  shop_id uuid not null references public.shops (id) on delete cascade,
  name text not null,
  phone text,
  address text,
  note text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz
);

create table if not exists public.sales (
  id uuid primary key,
  shop_id uuid not null references public.shops (id) on delete cascade,
  receipt_number text not null,
  customer_id uuid references public.customers (id) on delete set null,
  user_id uuid references auth.users (id) on delete set null,
  subtotal bigint not null default 0,
  discount bigint not null default 0,
  total bigint not null default 0,
  amount_paid bigint not null default 0,
  change_given bigint not null default 0,
  payment_method text not null,
  status text not null default 'completed',
  note text,
  sale_date timestamptz not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz
);

create table if not exists public.sale_items (
  id uuid primary key,
  shop_id uuid not null references public.shops (id) on delete cascade,
  sale_id uuid not null references public.sales (id) on delete cascade,
  product_id uuid not null references public.products (id),
  product_name text not null,
  quantity bigint not null,
  unit_price bigint not null,
  purchase_price bigint not null default 0,
  discount bigint not null default 0,
  line_total bigint not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.payments (
  id uuid primary key,
  shop_id uuid not null references public.shops (id) on delete cascade,
  sale_id uuid not null references public.sales (id) on delete cascade,
  method text not null,
  amount bigint not null,
  reference text,
  paid_at timestamptz not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.debts (
  id uuid primary key,
  shop_id uuid not null references public.shops (id) on delete cascade,
  customer_id uuid not null references public.customers (id) on delete cascade,
  sale_id uuid references public.sales (id) on delete set null,
  principal bigint not null,
  remaining bigint not null,
  status text not null default 'open',
  note text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz
);

create table if not exists public.debt_payments (
  id uuid primary key,
  shop_id uuid not null references public.shops (id) on delete cascade,
  debt_id uuid not null references public.debts (id) on delete cascade,
  amount bigint not null,
  method text not null,
  note text,
  paid_at timestamptz not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- -----------------------------------------------------------------------------
-- 4. Dépenses, recettes diverses et budgets
-- -----------------------------------------------------------------------------

create table if not exists public.expense_categories (
  id uuid primary key,
  shop_id uuid not null references public.shops (id) on delete cascade,
  name text not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz
);

create table if not exists public.expenses (
  id uuid primary key,
  shop_id uuid not null references public.shops (id) on delete cascade,
  category_id uuid references public.expense_categories (id) on delete set null,
  label text not null,
  amount bigint not null,
  method text not null,
  spent_at timestamptz not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz
);

create table if not exists public.income_transactions (
  id uuid primary key,
  shop_id uuid not null references public.shops (id) on delete cascade,
  source text not null,
  category text,
  amount bigint not null,
  method text not null,
  note text,
  received_at timestamptz not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz
);

create table if not exists public.budgets (
  id uuid primary key,
  shop_id uuid not null references public.shops (id) on delete cascade,
  category_id uuid references public.expense_categories (id) on delete set null,
  amount bigint not null,
  period text not null default 'monthly',
  start_date timestamptz not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz
);

-- -----------------------------------------------------------------------------
-- 5. Tontines
-- -----------------------------------------------------------------------------

create table if not exists public.tontines (
  id uuid primary key,
  shop_id uuid not null references public.shops (id) on delete cascade,
  name text not null,
  description text,
  contribution_amount bigint not null,
  frequency text not null,
  start_date timestamptz not null,
  end_date timestamptz,
  status text not null default 'active',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz
);

create table if not exists public.tontine_members (
  id uuid primary key,
  shop_id uuid not null references public.shops (id) on delete cascade,
  tontine_id uuid not null references public.tontines (id) on delete cascade,
  name text not null,
  phone text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz
);

create table if not exists public.contributions (
  id uuid primary key,
  shop_id uuid not null references public.shops (id) on delete cascade,
  tontine_id uuid not null references public.tontines (id) on delete cascade,
  member_id uuid not null references public.tontine_members (id) on delete cascade,
  amount bigint not null,
  paid_at timestamptz not null,
  note text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz
);

create table if not exists public.tontine_distributions (
  id uuid primary key,
  shop_id uuid not null references public.shops (id) on delete cascade,
  tontine_id uuid not null references public.tontines (id) on delete cascade,
  member_id uuid not null references public.tontine_members (id) on delete cascade,
  amount bigint not null,
  note text,
  distributed_at timestamptz not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz
);

-- -----------------------------------------------------------------------------
-- 6. Sessions de caisse
-- -----------------------------------------------------------------------------

create table if not exists public.cash_sessions (
  id uuid primary key,
  shop_id uuid not null references public.shops (id) on delete cascade,
  opened_by uuid references auth.users (id) on delete set null,
  opening_amount bigint not null default 0,
  counted_amount bigint,
  expected_amount bigint,
  difference_amount bigint,
  status text not null default 'open',
  opened_at timestamptz not null,
  closed_at timestamptz,
  note text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz
);

-- -----------------------------------------------------------------------------
-- 7. Index de synchronisation (pull incrémental par boutique et updated_at)
-- -----------------------------------------------------------------------------

create index if not exists categories_shop_updated_idx
  on public.categories (shop_id, updated_at);
create index if not exists products_shop_updated_idx
  on public.products (shop_id, updated_at);
create index if not exists stock_movements_shop_updated_idx
  on public.stock_movements (shop_id, updated_at);
create index if not exists stock_movements_product_idx
  on public.stock_movements (product_id);
create index if not exists customers_shop_updated_idx
  on public.customers (shop_id, updated_at);
create index if not exists sales_shop_updated_idx
  on public.sales (shop_id, updated_at);
create index if not exists sales_shop_date_idx
  on public.sales (shop_id, sale_date);
create index if not exists sale_items_shop_updated_idx
  on public.sale_items (shop_id, updated_at);
create index if not exists sale_items_sale_idx
  on public.sale_items (sale_id);
create index if not exists payments_shop_updated_idx
  on public.payments (shop_id, updated_at);
create index if not exists payments_sale_idx
  on public.payments (sale_id);
create index if not exists debts_shop_updated_idx
  on public.debts (shop_id, updated_at);
create index if not exists debts_customer_idx
  on public.debts (customer_id);
create index if not exists debt_payments_shop_updated_idx
  on public.debt_payments (shop_id, updated_at);
create index if not exists debt_payments_debt_idx
  on public.debt_payments (debt_id);
create index if not exists expense_categories_shop_updated_idx
  on public.expense_categories (shop_id, updated_at);
create index if not exists expenses_shop_updated_idx
  on public.expenses (shop_id, updated_at);
create index if not exists income_transactions_shop_updated_idx
  on public.income_transactions (shop_id, updated_at);
create index if not exists budgets_shop_updated_idx
  on public.budgets (shop_id, updated_at);
create index if not exists tontines_shop_updated_idx
  on public.tontines (shop_id, updated_at);
create index if not exists tontine_members_shop_updated_idx
  on public.tontine_members (shop_id, updated_at);
create index if not exists tontine_members_tontine_idx
  on public.tontine_members (tontine_id);
create index if not exists contributions_shop_updated_idx
  on public.contributions (shop_id, updated_at);
create index if not exists contributions_tontine_idx
  on public.contributions (tontine_id);
create index if not exists contributions_member_idx
  on public.contributions (member_id);
create index if not exists tontine_distributions_shop_updated_idx
  on public.tontine_distributions (shop_id, updated_at);
create index if not exists tontine_distributions_tontine_idx
  on public.tontine_distributions (tontine_id);
create index if not exists tontine_distributions_member_idx
  on public.tontine_distributions (member_id);
create index if not exists cash_sessions_shop_updated_idx
  on public.cash_sessions (shop_id, updated_at);

-- -----------------------------------------------------------------------------
-- 8. Profil créé automatiquement à l'inscription (auth.users -> profiles)
-- -----------------------------------------------------------------------------

create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  insert into public.profiles (id, full_name, phone, email, created_at, updated_at)
  values (
    new.id,
    coalesce(
      nullif(btrim(new.raw_user_meta_data ->> 'full_name'), ''),
      nullif(split_part(coalesce(new.email, ''), '@', 1), ''),
      'Utilisateur'
    ),
    nullif(btrim(new.raw_user_meta_data ->> 'phone'), ''),
    new.email,
    coalesce(new.created_at, now()),
    coalesce(new.updated_at, now())
  )
  on conflict (id) do nothing;
  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

create or replace function public.handle_user_updated()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  update public.profiles
  set full_name = coalesce(
        nullif(btrim(new.raw_user_meta_data ->> 'full_name'), ''),
        full_name
      ),
      phone = nullif(btrim(new.raw_user_meta_data ->> 'phone'), ''),
      email = new.email,
      updated_at = coalesce(new.updated_at, now())
  where id = new.id;
  return new;
end;
$$;

drop trigger if exists on_auth_user_updated on auth.users;
create trigger on_auth_user_updated
  after update of email, raw_user_meta_data on auth.users
  for each row execute function public.handle_user_updated();

-- Les fonctions de trigger ne doivent pas être appelables directement en RPC.
revoke all on function public.handle_new_user() from public, anon, authenticated;
revoke all on function public.handle_user_updated() from public, anon, authenticated;
