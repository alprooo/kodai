-- Existing POS data is assigned to Anugrah Foto at cutover.
create schema if not exists kodai_private;
revoke all on schema kodai_private from public;
grant usage on schema kodai_private to authenticated;

create type public.store_role as enum ('owner', 'manager', 'cashier');

create table public.stores (
  id uuid primary key default gen_random_uuid(),
  name text not null check (length(btrim(name)) between 1 and 100),
  time_zone text not null default 'Asia/Jakarta',
  currency text not null default 'IDR' check (currency = 'IDR'),
  address_line_1 text not null default '',
  address_line_2 text not null default '',
  phone_number text not null default '',
  upi_id text not null default '',
  footer_text text not null default '',
  created_at timestamptz not null default now()
);

create table public.store_memberships (
  store_id uuid not null references public.stores,
  user_id uuid not null references public.profiles on delete cascade,
  role public.store_role not null,
  primary key (store_id, user_id)
);
create index store_memberships_user_idx on public.store_memberships (user_id, store_id);

create table kodai_private.store_invitations (
  token_hash bytea primary key,
  store_id uuid not null references public.stores,
  email text not null,
  invited_by uuid not null,
  role public.store_role not null check (role <> 'owner'),
  expires_at timestamptz not null default (now() + interval '7 days'),
  accepted_at timestamptz
);
create index store_invitations_pending_email_idx
  on kodai_private.store_invitations (store_id, email) where accepted_at is null;

create table kodai_private.store_membership_audit (
  id bigint generated always as identity primary key,
  store_id uuid not null references public.stores,
  actor_id uuid not null,
  member_id uuid not null,
  role public.store_role not null,
  action text not null check (action in ('created', 'accepted', 'removed')),
  occurred_at timestamptz not null default now()
);

insert into public.stores (id, name, address_line_1)
values ('00000000-0000-4000-8000-000000000001', 'ANUGRAH FOTO', 'Ukui 1, Kab. Pelalawan, Riau');

-- Keep existing admin permissions. Assign the confirmed legacy owner explicitly
-- before public rollout, rather than guessing from account metadata.
insert into public.store_memberships (store_id, user_id, role)
select '00000000-0000-4000-8000-000000000001', id,
  case when role = 'admin' then 'manager'::public.store_role else 'cashier'::public.store_role end
from public.profiles;

alter table public.products add column store_id uuid references public.stores;
alter table public.transactions add column store_id uuid references public.stores,
  add column staff_name text;
alter table public.transaction_items add column store_id uuid references public.stores;
update public.products set store_id = '00000000-0000-4000-8000-000000000001';
update public.transactions t set store_id = '00000000-0000-4000-8000-000000000001',
  staff_name = coalesce(nullif(p.display_name, ''), 'Staf')
from public.profiles p where p.id = t.staff_id;
update public.transaction_items i set store_id = t.store_id
from public.transactions t where t.id = i.transaction_id;

alter table public.products alter column store_id set not null,
  drop constraint products_barcode_key,
  add unique (store_id, barcode), add unique (store_id, id);
alter table public.transactions alter column store_id set not null,
  alter column staff_name set not null,
  drop constraint transactions_client_transaction_id_key,
  add unique (store_id, client_transaction_id), add unique (store_id, id);
alter table public.transaction_items alter column store_id set not null,
  drop constraint transaction_items_product_id_fkey,
  drop constraint transaction_items_transaction_id_fkey,
  add foreign key (store_id, product_id) references public.products (store_id, id)
    on delete set null (product_id),
  add foreign key (store_id, transaction_id) references public.transactions (store_id, id);
create index transactions_store_date_idx on public.transactions (store_id, completed_at desc);
create index transactions_store_cashier_date_idx on public.transactions (store_id, staff_id, completed_at desc);
create index transaction_items_store_product_idx on public.transaction_items (store_id, product_id)
  where product_id is not null;

-- New accounts use email. Existing username records are preserved.
alter table public.profiles alter column username drop not null,
  alter column login_email drop not null;
create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  insert into public.profiles (id, display_name)
  values (new.id, left(coalesce(nullif(btrim(new.raw_user_meta_data ->> 'display_name'), ''),
    nullif(split_part(new.email, '@', 1), ''), 'Pengguna'), 100));
  return new;
end;
$$;

drop policy "users read own profile or admins read all" on public.profiles;
drop policy "authenticated users read products" on public.products;
drop policy "admins manage products" on public.products;
drop policy "authenticated users add products" on public.products;
drop policy "staff read own transactions or admins read all" on public.transactions;
drop policy "staff read own transaction items or admins read all" on public.transaction_items;
revoke execute on function public.is_admin() from public, anon, authenticated;
revoke execute on function public.complete_checkout(uuid, jsonb, text) from public, anon, authenticated;
revoke execute on function public.restock_product(uuid, integer) from public, anon, authenticated;
revoke execute on function public.restock_product_v2(uuid, integer) from public, anon, authenticated;
revoke execute on function public.import_products(jsonb) from public, anon, authenticated;

create function kodai_private.member_role(p_store_id uuid)
returns public.store_role language sql stable security definer set search_path = '' as $$
  select role from public.store_memberships
  where store_id = p_store_id and user_id = (select auth.uid());
$$;

create function kodai_private.verified_email()
returns text language sql stable security definer set search_path = '' as $$
  select lower(email) from auth.users
  where id = (select auth.uid()) and email_confirmed_at is not null;
$$;

alter table public.stores enable row level security;
alter table public.store_memberships enable row level security;
revoke all on public.profiles, public.stores, public.store_memberships, public.products,
  public.transactions, public.transaction_items from anon, authenticated;
grant select (id, display_name) on public.profiles to authenticated;
grant select, insert, update on public.store_memberships to service_role;
grant select (id, display_name, username, login_email),
  update (display_name, username, login_email) on public.profiles to service_role;
grant select on public.store_memberships, public.stores, public.products,
  public.transactions, public.transaction_items to authenticated;
grant update (name, address_line_1, address_line_2, phone_number, upi_id, footer_text)
  on public.stores to authenticated;
grant insert (id, store_id, barcode, name, price, stock), update (name, price), delete
  on public.products to authenticated;

create policy "Read own account" on public.profiles for select to authenticated
  using (id = (select auth.uid()));
create policy "Members read stores" on public.stores for select to authenticated
  using (kodai_private.member_role(id) is not null);
create policy "Managers edit store details" on public.stores for update to authenticated
  using (kodai_private.member_role(id) in ('owner', 'manager'))
  with check (kodai_private.member_role(id) in ('owner', 'manager'));
create policy "Read own memberships" on public.store_memberships for select to authenticated
  using (user_id = (select auth.uid()));
create policy "Members read store products" on public.products for select to authenticated
  using (kodai_private.member_role(store_id) is not null);
create policy "Members add store products" on public.products for insert to authenticated
  with check (kodai_private.member_role(store_id) is not null);
create policy "Managers edit store products" on public.products for update to authenticated
  using (kodai_private.member_role(store_id) in ('owner', 'manager'))
  with check (kodai_private.member_role(store_id) in ('owner', 'manager'));
create policy "Managers delete store products" on public.products for delete to authenticated
  using (kodai_private.member_role(store_id) in ('owner', 'manager'));
create policy "Read store sales by role" on public.transactions for select to authenticated
  using (
    kodai_private.member_role(store_id) in ('owner', 'manager')
    or (staff_id = (select auth.uid()) and kodai_private.member_role(store_id) = 'cashier')
  );
create policy "Read items from accessible sales" on public.transaction_items for select to authenticated
  using (exists (select 1 from public.transactions t
    where t.id = transaction_id and t.store_id = transaction_items.store_id));

create function kodai_private.create_store(
  p_id uuid, p_name text, p_time_zone text
) returns uuid language plpgsql security definer set search_path = '' as $$
declare v_user uuid := auth.uid();
begin
  if kodai_private.verified_email() is null then
    raise exception 'Verify your email before creating a store' using errcode = '42501';
  end if;
  if p_id is null or p_name is null or length(btrim(p_name)) not between 1 and 100
    or not exists (select 1 from pg_catalog.pg_timezone_names where name = p_time_zone) then
    raise exception 'Invalid store details' using errcode = '22023';
  end if;
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_id::text, 0));
  if exists (select 1 from public.stores where id = p_id) then
    if kodai_private.member_role(p_id) = 'owner' then return p_id; end if;
    raise exception 'Store identifier already in use' using errcode = '23505';
  end if;
  insert into public.stores (id, name, time_zone) values (p_id, btrim(p_name), p_time_zone);
  insert into public.store_memberships values (p_id, v_user, 'owner');
  insert into kodai_private.store_membership_audit (store_id, actor_id, member_id, role, action)
    values (p_id, v_user, v_user, 'owner', 'created');
  return p_id;
end;
$$;

create function kodai_private.invite_store_member(
  p_store_id uuid, p_email text, p_role public.store_role
) returns uuid language plpgsql security definer set search_path = '' as $$
declare
  v_role public.store_role;
  v_email text := lower(btrim(p_email));
  v_code uuid := gen_random_uuid();
begin
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('membership:' || p_store_id::text, 0));
  v_role := kodai_private.member_role(p_store_id);
  if v_role is null or p_role is null or p_role = 'owner'
    or (v_role <> 'owner' and (v_role <> 'manager' or p_role <> 'cashier')) then
    raise exception 'Cannot invite members with that role' using errcode = '42501';
  end if;
  if v_email is null or v_email !~ '^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+$'
    or length(v_email) > 320 then
    raise exception 'Invalid email' using errcode = '22023';
  end if;
  insert into kodai_private.store_invitations (token_hash, store_id, email, invited_by, role)
    values (sha256(convert_to(v_code::text, 'UTF8')), p_store_id, v_email, auth.uid(), p_role);
  return v_code;
end;
$$;

create function kodai_private.accept_store_invitation(p_code uuid)
returns uuid language plpgsql security definer set search_path = '' as $$
declare
  v_user uuid := auth.uid();
  v_email text := kodai_private.verified_email();
  v_invitation kodai_private.store_invitations;
  v_store_id uuid;
begin
  select store_id into v_store_id from kodai_private.store_invitations
    where token_hash = sha256(convert_to(p_code::text, 'UTF8'));
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('membership:' || v_store_id::text, 0));
  select * into v_invitation from kodai_private.store_invitations
    where token_hash = sha256(convert_to(p_code::text, 'UTF8')) for update;
  if not found or v_email is null or v_email <> v_invitation.email
    or v_invitation.expires_at <= now() or v_invitation.accepted_at is not null then
    raise exception 'Invitation is invalid, expired, or already accepted' using errcode = '42501';
  end if;
  if not exists (
    select 1 from public.store_memberships m
    where m.store_id = v_invitation.store_id and m.user_id = v_invitation.invited_by
      and (m.role = 'owner' or (m.role = 'manager' and v_invitation.role = 'cashier'))
  ) then raise exception 'Invitation is no longer valid' using errcode = '42501'; end if;
  insert into public.store_memberships values (v_invitation.store_id, v_user, v_invitation.role)
    on conflict do nothing;
  if found then
    insert into kodai_private.store_membership_audit (store_id, actor_id, member_id, role, action)
      values (v_invitation.store_id, v_user, v_user, v_invitation.role, 'accepted');
  end if;
  update kodai_private.store_invitations set accepted_at = now()
    where token_hash = v_invitation.token_hash;
  return v_invitation.store_id;
end;
$$;

create function kodai_private.store_team(p_store_id uuid)
returns table (user_id uuid, display_name text, role public.store_role)
language sql stable security definer set search_path = '' as $$
  select m.user_id, p.display_name, m.role from public.store_memberships m
    join public.profiles p on p.id = m.user_id
  where m.store_id = p_store_id and kodai_private.member_role(p_store_id) in ('owner', 'manager')
  order by m.role, p.display_name;
$$;

create function kodai_private.remove_store_member(p_store_id uuid, p_user_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare
  v_role public.store_role;
  v_removed public.store_role;
begin
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('membership:' || p_store_id::text, 0));
  v_role := kodai_private.member_role(p_store_id);
  if v_role is null or v_role = 'cashier' or p_user_id = auth.uid() then
    raise exception 'Cannot remove that member' using errcode = '42501';
  end if;
  delete from public.store_memberships where store_id = p_store_id and user_id = p_user_id
    and (role = 'cashier' or (role = 'manager' and v_role = 'owner'))
    returning role into v_removed;
  if not found then raise exception 'Cannot remove that member' using errcode = '42501'; end if;
  delete from kodai_private.store_invitations i
    where i.store_id = p_store_id and i.accepted_at is null
      and i.email = (select lower(email) from auth.users where id = p_user_id);
  insert into kodai_private.store_membership_audit (store_id, actor_id, member_id, role, action)
    values (p_store_id, auth.uid(), p_user_id, v_removed, 'removed');
end;
$$;

create function kodai_private.store_checkout(
  p_store_id uuid, p_client_transaction_id uuid, p_items jsonb
) returns public.transactions language plpgsql security definer set search_path = '' as $$
declare
  v_user uuid := auth.uid();
  v_sale public.transactions;
  v_item record;
  v_product public.products;
  v_total numeric(14,2) := 0;
  v_seen uuid[] := '{}';
begin
  if kodai_private.member_role(p_store_id) is null then
    raise exception 'Store access denied' using errcode = '42501';
  end if;
  if p_client_transaction_id is null then raise exception 'Missing checkout identifier'; end if;
  perform pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(p_store_id::text || ':' || p_client_transaction_id::text, 0));
  select * into v_sale from public.transactions
    where store_id = p_store_id and client_transaction_id = p_client_transaction_id;
  if found then
    if v_sale.staff_id <> v_user then
      raise exception 'Sale belongs to another cashier' using errcode = '42501';
    end if;
    return v_sale;
  end if;
  if p_items is null or jsonb_typeof(p_items) <> 'array' then raise exception 'Invalid sale items'; end if;
  if jsonb_array_length(p_items) not between 1 and 500 then raise exception 'Invalid sale size'; end if;

  -- Lock products in a stable order, even if two cashiers scan in different orders.
  for v_item in select * from jsonb_to_recordset(p_items) as x(product_id uuid, quantity integer)
    order by product_id
  loop
    if v_item.product_id is null or v_item.quantity is null or v_item.quantity < 1
      or v_item.product_id = any(v_seen) then raise exception 'Invalid sale item'; end if;
    v_seen := array_append(v_seen, v_item.product_id);
    select * into v_product from public.products
      where store_id = p_store_id and id = v_item.product_id for update;
    if not found then raise exception 'Product not found in this store'; end if;
    if v_item.quantity > v_product.stock then raise exception 'Insufficient stock for %', v_product.name; end if;
    v_total := v_total + v_product.price * v_item.quantity;
  end loop;

  insert into public.transactions (store_id, client_transaction_id, staff_id, staff_name, total, shop_name)
    select p_store_id, p_client_transaction_id, v_user, coalesce(nullif(p.display_name, ''), 'Staf'),
      v_total, s.name from public.stores s cross join public.profiles p
    where s.id = p_store_id and p.id = v_user returning * into v_sale;
  for v_item in select * from jsonb_to_recordset(p_items) as x(product_id uuid, quantity integer)
  loop
    update public.products set stock = stock - v_item.quantity
      where store_id = p_store_id and id = v_item.product_id returning * into v_product;
    insert into public.transaction_items (store_id, transaction_id, product_id, barcode, product_name, unit_price, quantity)
      values (p_store_id, v_sale.id, v_product.id, v_product.barcode, v_product.name, v_product.price, v_item.quantity);
  end loop;
  return v_sale;
end;
$$;

create function kodai_private.store_restock(p_store_id uuid, p_product_id uuid, p_quantity integer)
returns integer language plpgsql security definer set search_path = '' as $$
declare v_stock integer;
begin
  if kodai_private.member_role(p_store_id) is null then
    raise exception 'Store access denied' using errcode = '42501';
  end if;
  if p_quantity is null or p_quantity <= 0 then raise exception 'Quantity must be positive'; end if;
  update public.products set stock = stock + p_quantity
    where store_id = p_store_id and id = p_product_id returning stock into v_stock;
  if not found then raise exception 'Product not found in this store'; end if;
  return v_stock;
end;
$$;

create function public.create_store(p_id uuid, p_name text, p_time_zone text)
returns uuid language sql set search_path = '' as $$
  select kodai_private.create_store(p_id, p_name, p_time_zone);
$$;
create function public.invite_store_member(p_store_id uuid, p_email text, p_role public.store_role)
returns uuid language sql set search_path = '' as $$
  select kodai_private.invite_store_member(p_store_id, p_email, p_role);
$$;
create function public.accept_store_invitation(p_code uuid)
returns uuid language sql set search_path = '' as $$
  select kodai_private.accept_store_invitation(p_code);
$$;
create function public.store_team(p_store_id uuid)
returns table (user_id uuid, display_name text, role public.store_role)
language sql stable set search_path = '' as $$
  select * from kodai_private.store_team(p_store_id);
$$;
create function public.remove_store_member(p_store_id uuid, p_user_id uuid)
returns void language sql set search_path = '' as $$
  select kodai_private.remove_store_member(p_store_id, p_user_id);
$$;
create function public.store_checkout(p_store_id uuid, p_client_transaction_id uuid, p_items jsonb)
returns public.transactions language sql set search_path = '' as $$
  select * from kodai_private.store_checkout(p_store_id, p_client_transaction_id, p_items);
$$;
create function public.store_restock(p_store_id uuid, p_product_id uuid, p_quantity integer)
returns integer language sql set search_path = '' as $$
  select kodai_private.store_restock(p_store_id, p_product_id, p_quantity);
$$;

create function public.store_import_products(p_store_id uuid, p_products jsonb)
returns void language plpgsql set search_path = '' as $$
begin
  if coalesce(kodai_private.member_role(p_store_id) not in ('owner', 'manager'), true) then
    raise exception 'Store management required' using errcode = '42501';
  end if;
  insert into public.products (store_id, barcode, name, price, stock)
    select p_store_id, btrim(x.barcode), btrim(x.name), x.price, x.stock
    from jsonb_to_recordset(p_products) as x(barcode text, name text, price numeric, stock integer);
end;
$$;

create function public.store_sales(p_store_id uuid, p_from date, p_to date)
returns setof jsonb language sql stable set search_path = '' as $$
  select to_jsonb(t) || jsonb_build_object(
    'local_completed_at', t.completed_at at time zone s.time_zone,
    'transaction_items', coalesce((
      select jsonb_agg(to_jsonb(i) order by i.id) from public.transaction_items i
        where i.store_id = t.store_id and i.transaction_id = t.id
    ), '[]'::jsonb)
  )
  from public.transactions t join public.stores s on s.id = t.store_id
  where t.store_id = p_store_id
    and (p_from is null or t.completed_at >= p_from::timestamp at time zone s.time_zone)
    and (p_to is null or t.completed_at < p_to::timestamp at time zone s.time_zone)
  order by t.completed_at desc;
$$;

revoke execute on all functions in schema kodai_private from public, anon, authenticated;
grant execute on function kodai_private.member_role(uuid),
  kodai_private.create_store(uuid,text,text), kodai_private.invite_store_member(uuid,text,public.store_role),
  kodai_private.accept_store_invitation(uuid), kodai_private.store_team(uuid),
  kodai_private.remove_store_member(uuid,uuid), kodai_private.store_checkout(uuid,uuid,jsonb),
  kodai_private.store_restock(uuid,uuid,integer) to authenticated;

revoke execute on function public.create_store(uuid,text,text),
  public.invite_store_member(uuid,text,public.store_role), public.accept_store_invitation(uuid),
  public.store_team(uuid), public.remove_store_member(uuid,uuid), public.store_checkout(uuid,uuid,jsonb),
  public.store_restock(uuid,uuid,integer), public.store_import_products(uuid,jsonb),
  public.store_sales(uuid,date,date) from public, anon;
grant execute on function public.create_store(uuid,text,text),
  public.invite_store_member(uuid,text,public.store_role), public.accept_store_invitation(uuid),
  public.store_team(uuid), public.remove_store_member(uuid,uuid), public.store_checkout(uuid,uuid,jsonb),
  public.store_restock(uuid,uuid,integer), public.store_import_products(uuid,jsonb),
  public.store_sales(uuid,date,date) to authenticated;

-- Preserve issued QR URLs. Retire legacy uploads and issue new receipts from the private bucket.
drop policy "staff upload their receipt images" on storage.objects;
drop policy "staff read their receipt image metadata" on storage.objects;
drop policy "staff replace their receipt images" on storage.objects;
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('store-receipts', 'store-receipts', false, 5242880, array['image/png']);

create policy "Members access authorized receipts" on storage.objects for select to authenticated
  using (bucket_id = 'store-receipts' and exists (
    select 1 from public.transactions t where name = t.store_id::text || '/' || t.id::text || '.png'
  ));
create policy "Cashiers upload their own store receipts" on storage.objects for insert to authenticated
  with check (bucket_id = 'store-receipts' and exists (
    select 1 from public.transactions t where staff_id = (select auth.uid())
      and name = t.store_id::text || '/' || t.id::text || '.png'
  ));
create policy "Cashiers replace their own store receipts" on storage.objects for update to authenticated
  using (bucket_id = 'store-receipts' and exists (
    select 1 from public.transactions t where staff_id = (select auth.uid())
      and name = t.store_id::text || '/' || t.id::text || '.png'
  ))
  with check (bucket_id = 'store-receipts' and exists (
    select 1 from public.transactions t where staff_id = (select auth.uid())
      and name = t.store_id::text || '/' || t.id::text || '.png'
  ));

