-- =============================================================================
-- Caisse & Stock Express — sécurité et synchronisation serveur
-- Migration 0002 : helpers, Row Level Security, privilèges et RPC d'upsert.
--
-- À exécuter APRÈS 0001_schema.sql.
--
-- Modèle de sécurité :
--   * chaque utilisateur ne voit que son profil, ses appartenances de boutiques
--     et les données des boutiques dont il est membre (`shop_members`) ;
--   * la clé `anon` n'a aucun accès aux données métier ;
--   * `sync_push_record` s'exécute en SECURITY INVOKER : les politiques RLS
--     s'appliquent avec le JWT de l'utilisateur connecté ;
--   * résolution des conflits : dernière écriture gagnante (LWW) sur
--     `updated_at` (horodatage UTC fourni par le client).
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 1. Fonctions utilitaires d'appartenance
--    SECURITY DEFINER + search_path verrouillé pour éviter toute récursion RLS.
-- -----------------------------------------------------------------------------

create or replace function public.is_shop_member(p_shop_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select exists (
    select 1
    from public.shop_members m
    where m.shop_id = p_shop_id
      and m.user_id = auth.uid()
  );
$$;

create or replace function public.is_shop_owner(p_shop_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select exists (
    select 1
    from public.shops s
    where s.id = p_shop_id
      and s.owner_id = auth.uid()
  );
$$;

revoke all on function public.is_shop_member(uuid) from public, anon;
revoke all on function public.is_shop_owner(uuid) from public, anon;
grant execute on function public.is_shop_member(uuid) to authenticated;
grant execute on function public.is_shop_owner(uuid) to authenticated;

-- -----------------------------------------------------------------------------
-- 2. Activation de la RLS sur toutes les tables métier
-- -----------------------------------------------------------------------------

alter table public.profiles enable row level security;
alter table public.shops enable row level security;
alter table public.shop_members enable row level security;
alter table public.categories enable row level security;
alter table public.products enable row level security;
alter table public.stock_movements enable row level security;
alter table public.customers enable row level security;
alter table public.sales enable row level security;
alter table public.sale_items enable row level security;
alter table public.payments enable row level security;
alter table public.debts enable row level security;
alter table public.debt_payments enable row level security;
alter table public.expense_categories enable row level security;
alter table public.expenses enable row level security;
alter table public.income_transactions enable row level security;
alter table public.budgets enable row level security;
alter table public.tontines enable row level security;
alter table public.tontine_members enable row level security;
alter table public.contributions enable row level security;
alter table public.tontine_distributions enable row level security;
alter table public.cash_sessions enable row level security;

-- -----------------------------------------------------------------------------
-- 3. Politiques : profil (accès strictement personnel)
-- -----------------------------------------------------------------------------

drop policy if exists "profiles_select_own" on public.profiles;
create policy "profiles_select_own" on public.profiles
  for select to authenticated
  using (id = auth.uid());

drop policy if exists "profiles_insert_own" on public.profiles;
create policy "profiles_insert_own" on public.profiles
  for insert to authenticated
  with check (id = auth.uid());

drop policy if exists "profiles_update_own" on public.profiles;
create policy "profiles_update_own" on public.profiles
  for update to authenticated
  using (id = auth.uid())
  with check (id = auth.uid());

drop policy if exists "profiles_delete_own" on public.profiles;
create policy "profiles_delete_own" on public.profiles
  for delete to authenticated
  using (id = auth.uid());

-- -----------------------------------------------------------------------------
-- 4. Politiques : boutiques et membres
-- -----------------------------------------------------------------------------

drop policy if exists "shops_select_member" on public.shops;
create policy "shops_select_member" on public.shops
  for select to authenticated
  using (owner_id = auth.uid() or public.is_shop_member(id));

drop policy if exists "shops_insert_owner" on public.shops;
create policy "shops_insert_owner" on public.shops
  for insert to authenticated
  with check (owner_id = auth.uid());

-- Seul le propriétaire peut modifier ou supprimer sa boutique (les membres y
-- ont uniquement un accès en lecture via la politique SELECT).
drop policy if exists "shops_update_owner" on public.shops;
create policy "shops_update_owner" on public.shops
  for update to authenticated
  using (owner_id = auth.uid())
  with check (owner_id = auth.uid());

drop policy if exists "shops_delete_owner" on public.shops;
create policy "shops_delete_owner" on public.shops
  for delete to authenticated
  using (owner_id = auth.uid());

-- Seul le propriétaire de la boutique peut gérer les membres (y compris sa
-- propre ligne `owner` créée juste après la boutique). Un utilisateur ne peut
-- donc jamais s'ajouter lui-même à la boutique d'un autre.
drop policy if exists "shop_members_select_member" on public.shop_members;
create policy "shop_members_select_member" on public.shop_members
  for select to authenticated
  using (user_id = auth.uid() or public.is_shop_member(shop_id));

drop policy if exists "shop_members_insert_owner" on public.shop_members;
create policy "shop_members_insert_owner" on public.shop_members
  for insert to authenticated
  with check (public.is_shop_owner(shop_id));

drop policy if exists "shop_members_update_owner" on public.shop_members;
create policy "shop_members_update_owner" on public.shop_members
  for update to authenticated
  using (public.is_shop_owner(shop_id))
  with check (public.is_shop_owner(shop_id));

drop policy if exists "shop_members_delete_owner" on public.shop_members;
create policy "shop_members_delete_owner" on public.shop_members
  for delete to authenticated
  using (public.is_shop_owner(shop_id));

-- -----------------------------------------------------------------------------
-- 5. Politiques : tables rattachées à une boutique (isolation par shop_id)
-- -----------------------------------------------------------------------------

do $$
declare
  t text;
  shop_tables text[] := array[
    'categories',
    'products',
    'stock_movements',
    'customers',
    'sales',
    'sale_items',
    'payments',
    'debts',
    'debt_payments',
    'expense_categories',
    'expenses',
    'income_transactions',
    'budgets',
    'tontines',
    'tontine_members',
    'contributions',
    'tontine_distributions',
    'cash_sessions'
  ];
begin
  foreach t in array shop_tables loop
    execute format('drop policy if exists "%s_select_member" on public.%I', t, t);
    execute format(
      'create policy "%s_select_member" on public.%I for select to authenticated using (public.is_shop_member(shop_id))',
      t, t
    );

    execute format('drop policy if exists "%s_insert_member" on public.%I', t, t);
    execute format(
      'create policy "%s_insert_member" on public.%I for insert to authenticated with check (public.is_shop_member(shop_id))',
      t, t
    );

    execute format('drop policy if exists "%s_update_member" on public.%I', t, t);
    execute format(
      'create policy "%s_update_member" on public.%I for update to authenticated using (public.is_shop_member(shop_id)) with check (public.is_shop_member(shop_id))',
      t, t
    );

    execute format('drop policy if exists "%s_delete_member" on public.%I', t, t);
    execute format(
      'create policy "%s_delete_member" on public.%I for delete to authenticated using (public.is_shop_member(shop_id))',
      t, t
    );

    -- Aucun accès pour le rôle anonyme (en plus de l'absence de politique).
    execute format('revoke all on table public.%I from public, anon', t);
    execute format('grant select, insert, update, delete on table public.%I to authenticated', t);
  end loop;
end;
$$;

-- Profils, boutiques et membres : privilèges explicites.
revoke all on table public.profiles from public, anon;
grant select, insert, update, delete on table public.profiles to authenticated;

revoke all on table public.shops from public, anon;
grant select, insert, update, delete on table public.shops to authenticated;

revoke all on table public.shop_members from public, anon;
grant select, insert, update, delete on table public.shop_members to authenticated;

grant usage on schema public to authenticated;

-- -----------------------------------------------------------------------------
-- 6. Fonction RPC d'envoi idempotent avec résolution de conflits (LWW)
--
--    Appelée par l'application : client.rpc('sync_push_record', {
--      p_table: 'products', p_shop_id: '<uuid boutique>', p_record: { ... }
--    })
--
--    Retour :
--      { "status": "applied",  "record": { ...ligne enregistrée... } }
--      { "status": "conflict", "record": { ...version serveur plus récente... } }
--
--    - SECURITY INVOKER : la RLS s'applique avec le JWT de l'appelant.
--    - La table est choisie dans une liste blanche stricte (aucune injection
--      possible) ; `p_record` est converti via jsonb_populate_record, les clés
--      inconnues sont ignorées.
--    - Idempotent : rejouer le même enregistrement (même updated_at) réécrit
--      les mêmes valeurs et renvoie `applied`.
--    - Si la ligne serveur est strictement plus récente, elle n'est pas
--      modifiée et est renvoyée pour résolution côté client (`server_wins`).
-- -----------------------------------------------------------------------------

create or replace function public.sync_push_record(
  p_table text,
  p_shop_id uuid,
  p_record jsonb
)
returns jsonb
language plpgsql
security invoker
set search_path = public, pg_temp
as $$
declare
  v_columns text[];
  v_id uuid;
  v_incoming timestamptz;
  v_existing jsonb;
  v_existing_updated timestamptz;
  v_saved jsonb;
  v_record_shop uuid;
  v_owner uuid;
begin
  if auth.uid() is null then
    raise exception 'Authentification requise pour synchroniser.'
      using errcode = '42501';
  end if;

  if p_record is null or jsonb_typeof(p_record) <> 'object' then
    raise exception 'Enregistrement de synchronisation invalide.'
      using errcode = '23514';
  end if;

  -- Liste blanche des colonnes modifiables (hors `id`), identique à
  -- `syncTableColumns` dans lib/core/database/sync_writer.dart.
  v_columns := case p_table
    when 'profiles' then
      array['full_name', 'phone', 'email', 'created_at', 'updated_at']
    when 'shops' then
      array['owner_id', 'name', 'address', 'phone', 'currency',
            'allow_negative_stock', 'created_at', 'updated_at', 'deleted_at']
    when 'shop_members' then
      array['shop_id', 'user_id', 'role', 'created_at', 'updated_at']
    when 'categories' then
      array['shop_id', 'name', 'created_at', 'updated_at', 'deleted_at']
    when 'products' then
      array['shop_id', 'category_id', 'name', 'reference', 'description',
            'image_path', 'purchase_price', 'sale_price', 'stock_qty',
            'alert_threshold', 'archived', 'created_at', 'updated_at', 'deleted_at']
    when 'stock_movements' then
      array['shop_id', 'product_id', 'type', 'quantity_change',
            'reference_type', 'reference_id', 'note', 'created_at', 'updated_at']
    when 'sales' then
      array['shop_id', 'receipt_number', 'customer_id', 'user_id', 'subtotal',
            'discount', 'total', 'amount_paid', 'change_given', 'payment_method',
            'status', 'note', 'sale_date', 'created_at', 'updated_at', 'deleted_at']
    when 'sale_items' then
      array['shop_id', 'sale_id', 'product_id', 'product_name', 'quantity',
            'unit_price', 'purchase_price', 'discount', 'line_total',
            'created_at', 'updated_at']
    when 'payments' then
      array['shop_id', 'sale_id', 'method', 'amount', 'reference', 'paid_at',
            'created_at', 'updated_at']
    when 'customers' then
      array['shop_id', 'name', 'phone', 'address', 'note', 'created_at',
            'updated_at', 'deleted_at']
    when 'debts' then
      array['shop_id', 'customer_id', 'sale_id', 'principal', 'remaining',
            'status', 'note', 'created_at', 'updated_at', 'deleted_at']
    when 'debt_payments' then
      array['shop_id', 'debt_id', 'amount', 'method', 'note', 'paid_at',
            'created_at', 'updated_at']
    when 'expense_categories' then
      array['shop_id', 'name', 'created_at', 'updated_at', 'deleted_at']
    when 'expenses' then
      array['shop_id', 'category_id', 'label', 'amount', 'method', 'spent_at',
            'created_at', 'updated_at', 'deleted_at']
    when 'income_transactions' then
      array['shop_id', 'source', 'category', 'amount', 'method', 'note',
            'received_at', 'created_at', 'updated_at', 'deleted_at']
    when 'budgets' then
      array['shop_id', 'category_id', 'amount', 'period', 'start_date',
            'created_at', 'updated_at', 'deleted_at']
    when 'tontines' then
      array['shop_id', 'name', 'description', 'contribution_amount', 'frequency',
            'start_date', 'end_date', 'status', 'created_at', 'updated_at', 'deleted_at']
    when 'tontine_members' then
      array['shop_id', 'tontine_id', 'name', 'phone', 'created_at', 'updated_at',
            'deleted_at']
    when 'contributions' then
      array['shop_id', 'tontine_id', 'member_id', 'amount', 'paid_at', 'note',
            'created_at', 'updated_at', 'deleted_at']
    when 'tontine_distributions' then
      array['shop_id', 'tontine_id', 'member_id', 'amount', 'note',
            'distributed_at', 'created_at', 'updated_at', 'deleted_at']
    when 'cash_sessions' then
      array['shop_id', 'opened_by', 'opening_amount', 'counted_amount',
            'expected_amount', 'difference_amount', 'status', 'opened_at',
            'closed_at', 'note', 'created_at', 'updated_at', 'deleted_at']
    else null
  end;

  if v_columns is null then
    raise exception 'Table de synchronisation non autorisée : %', p_table
      using errcode = '42501';
  end if;

  begin
    v_id := (p_record ->> 'id')::uuid;
    v_incoming := (p_record ->> 'updated_at')::timestamptz;
  exception
    when others then
      raise exception 'Identifiant ou date de mise à jour invalide.'
        using errcode = '23514';
  end;

  if v_id is null or v_incoming is null then
    raise exception 'Identifiant et date de mise à jour obligatoires.'
      using errcode = '23514';
  end if;

  -- Contrôles d'appartenance explicites (les politiques RLS restent le
  -- rempart principal ; ils permettent des erreurs 42501 claires).
  if p_table = 'profiles' then
    if v_id <> auth.uid() then
      raise exception 'Accès refusé : profil d’un autre utilisateur.'
        using errcode = '42501';
    end if;

  elsif p_table = 'shops' then
    if p_shop_id is not null and p_shop_id <> v_id then
      raise exception 'Boutique incohérente avec l’enregistrement.'
        using errcode = '23514';
    end if;
    if exists (select 1 from public.shops s where s.id = v_id) then
      if not exists (
        select 1 from public.shops s
        where s.id = v_id
          and s.owner_id = auth.uid()
      ) then
        raise exception 'Accès refusé à cette boutique.'
          using errcode = '42501';
      end if;
    else
      begin
        v_owner := (p_record ->> 'owner_id')::uuid;
      exception
        when others then
          v_owner := null;
      end;
      if v_owner is null or v_owner <> auth.uid() then
        raise exception 'Accès refusé : création de boutique pour un autre utilisateur.'
          using errcode = '42501';
      end if;
    end if;

  elsif p_table = 'shop_members' then
    begin
      v_record_shop := (p_record ->> 'shop_id')::uuid;
    exception
      when others then
        raise exception 'Membre de boutique invalide.' using errcode = '23514';
    end;
    if v_record_shop is null then
      raise exception 'Membre de boutique invalide.' using errcode = '23514';
    end if;
    if p_shop_id is not null and p_shop_id <> v_record_shop then
      raise exception 'Boutique incohérente avec l’enregistrement.'
        using errcode = '23514';
    end if;
    if not public.is_shop_owner(v_record_shop) then
      raise exception 'Accès refusé : seul le propriétaire gère les membres de sa boutique.'
        using errcode = '42501';
    end if;

  else
    begin
      v_record_shop := (p_record ->> 'shop_id')::uuid;
    exception
      when others then
        raise exception 'Boutique invalide.' using errcode = '23514';
    end;
    if v_record_shop is null then
      raise exception 'Boutique obligatoire pour %.', p_table
        using errcode = '23514';
    end if;
    if p_shop_id is not null and p_shop_id <> v_record_shop then
      raise exception 'Boutique incohérente avec l’enregistrement.'
        using errcode = '23514';
    end if;
    if not public.is_shop_member(v_record_shop) then
      raise exception 'Accès refusé : vous n’êtes pas membre de cette boutique.'
        using errcode = '42501';
    end if;
  end if;

  -- Verrouille la ligne existante si elle est visible par l'appelant.
  execute format(
    'select to_jsonb(t) from public.%I t where t.id = $1 for update',
    p_table
  ) into v_existing using v_id;

  -- Dernière écriture gagnante : si le serveur est strictement plus récent,
  -- on renvoie la version serveur sans la modifier.
  if v_existing is not null then
    v_existing_updated := (v_existing ->> 'updated_at')::timestamptz;
    if v_existing_updated > v_incoming then
      return jsonb_build_object('status', 'conflict', 'record', v_existing);
    end if;
  end if;

  if v_existing is null then
    execute format(
      'insert into public.%I select * from jsonb_populate_record(null::public.%I, $1)',
      p_table, p_table
    ) using p_record;
  else
    execute format(
      'update public.%I t set (%s) = (select %s from jsonb_populate_record(null::public.%I, $1) r) where t.id = $2',
      p_table,
      (select string_agg(format('%I', c), ', ') from unnest(v_columns) as c),
      (select string_agg(format('r.%I', c), ', ') from unnest(v_columns) as c),
      p_table
    ) using p_record, v_id;
  end if;

  execute format(
    'select to_jsonb(t) from public.%I t where t.id = $1',
    p_table
  ) into v_saved using v_id;

  if v_saved is null then
    raise exception 'Écriture refusée par les règles de sécurité du serveur.'
      using errcode = '42501';
  end if;

  return jsonb_build_object('status', 'applied', 'record', v_saved);
end;
$$;

revoke all on function public.sync_push_record(text, uuid, jsonb) from public, anon;
grant execute on function public.sync_push_record(text, uuid, jsonb) to authenticated;

-- -----------------------------------------------------------------------------
-- 7. Rechargement du cache de schéma PostgREST (nouvelles tables / fonctions)
-- -----------------------------------------------------------------------------
notify pgrst, 'reload schema';
