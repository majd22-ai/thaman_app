-- ثَمَن | THAMAN — Security Hardening, Categories Table, Immutable Guards & Atomic RPC v2
-- Migration: 20261222000002_hardening_and_categories.sql
-- ملاحظة: لا يتم تعديل Migration 000001؛ هذه Migration إضافية ومتدرجة.

-- =============================================================================
-- 1. جدول الأصناف (categories) المرتبط بكل محل
-- =============================================================================
create table if not exists public.categories (
  id uuid primary key default gen_random_uuid(),
  shop_id uuid not null references public.shops (id) on delete cascade,
  name text not null check (char_length(trim(name)) between 1 and 60),
  created_at timestamptz not null default now()
);

create index if not exists idx_categories_shop_id on public.categories (shop_id);
create unique index if not exists uq_categories_shop_name_lower
  on public.categories (shop_id, lower(trim(name)));

alter table public.categories enable row level security;

drop policy if exists "categories_select_same_shop" on public.categories;
create policy "categories_select_same_shop" on public.categories
  for select using (shop_id = public.current_shop_id());

drop policy if exists "categories_insert_admin" on public.categories;
create policy "categories_insert_admin" on public.categories
  for insert with check (shop_id = public.current_shop_id() and public.is_shop_admin());

drop policy if exists "categories_update_admin" on public.categories;
create policy "categories_update_admin" on public.categories
  for update using (shop_id = public.current_shop_id() and public.is_shop_admin())
  with check (shop_id = public.current_shop_id() and public.is_shop_admin());

drop policy if exists "categories_delete_admin" on public.categories;
create policy "categories_delete_admin" on public.categories
  for delete using (shop_id = public.current_shop_id() and public.is_shop_admin());

-- ربط products بجدول categories مع الحفاظ على العمود النصي category للتوافق
alter table public.products
  add column if not exists category_id uuid references public.categories (id) on delete set null;

create index if not exists idx_products_shop_category on public.products (shop_id, category_id);
create index if not exists idx_products_shop_name_lower on public.products (shop_id, lower(trim(name)));

-- =============================================================================
-- 2. قيود وفهارس مالية إضافية (numeric precision + Yemeni Rial check)
-- =============================================================================
create index if not exists idx_price_history_shop_method_created
  on public.price_history (shop_id, purchase_method, created_at desc);

alter table public.price_history
  drop constraint if exists chk_history_prices_non_negative;
alter table public.price_history
  add constraint chk_history_prices_non_negative check (
    old_buy >= 0 and new_buy >= 0 and
    old_unit_cost >= 0 and new_unit_cost >= 0 and
    old_sell >= 0 and new_sell >= 0 and
    old_wholesale >= 0 and new_wholesale >= 0 and
    currency = 'ر.ي'
  );

-- منع التلاعب بعلاقات المحل عبر category_id من محل آخر
create or replace function public.validate_product_category_shop()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.category_id is not null then
    if not exists (
      select 1 from public.categories c
      where c.id = new.category_id and c.shop_id = new.shop_id
    ) then
      raise exception 'الصنف المحدد لا ينتمي إلى نفس المحل';
    end if;
  end if;
  return new;
end;
$$;

drop trigger if exists trg_products_validate_category_shop on public.products;
create trigger trg_products_validate_category_shop
  before insert or update on public.products
  for each row execute function public.validate_product_category_shop();

-- =============================================================================
-- 3. حراس منع تغيير shop_id أو ترقية الصلاحيات ذاتياً (Triggers)
-- =============================================================================
create or replace function public.protect_profile_immutable_fields()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  -- يُسمح لمفتاح service_role / postgres أثناء المهام الإدارية فقط بتجاوز الفحص إذا لم يوجد auth.uid()
  if auth.uid() is null then
    return new;
  end if;

  if new.shop_id is distinct from old.shop_id then
    raise exception 'غير مسموح بتغيير معرّف المحل (shop_id) للمستخدم';
  end if;

  if new.role is distinct from old.role then
    if new.id = auth.uid() then
      raise exception 'لا يمكن للمستخدم تغيير صلاحيته أو ترقية دوره بنفسه';
    end if;
    if not public.is_shop_admin() then
      raise exception 'تغيير الصلاحيات متاح لصاحب المحل (Admin) فقط';
    end if;
  end if;

  if new.is_active is distinct from old.is_active and new.id = auth.uid() then
    raise exception 'لا يمكن تعطيل حسابك الحالي بنفسك';
  end if;

  return new;
end;
$$;

drop trigger if exists trg_protect_profile_immutable_fields on public.profiles;
create trigger trg_protect_profile_immutable_fields
  before update on public.profiles
  for each row execute function public.protect_profile_immutable_fields();

create or replace function public.prevent_shop_id_change()
returns trigger
language plpgsql
as $$
begin
  if new.shop_id is distinct from old.shop_id then
    raise exception 'غير مسموح بنقل السجل بين المحلات (shop_id غير قابل للتغيير)';
  end if;
  return new;
end;
$$;

drop trigger if exists trg_products_immutable_shop on public.products;
create trigger trg_products_immutable_shop
  before update on public.products
  for each row execute function public.prevent_shop_id_change();

drop trigger if exists trg_categories_immutable_shop on public.categories;
create trigger trg_categories_immutable_shop
  before update on public.categories
  for each row execute function public.prevent_shop_id_change();

drop trigger if exists trg_units_immutable_shop on public.units;
create trigger trg_units_immutable_shop
  before update on public.units
  for each row execute function public.prevent_shop_id_change();

drop trigger if exists trg_device_tokens_immutable_shop on public.device_tokens;
create trigger trg_device_tokens_immutable_shop
  before update on public.device_tokens
  for each row execute function public.prevent_shop_id_change();

-- منع حذف أو تعديل سجلات التاريخ والنشاط من حسابات التطبيق
revoke update, delete on table public.price_history from anon, authenticated;
revoke update, delete on table public.user_activities from anon, authenticated;
revoke insert, update, delete on table public.shops from anon;
revoke all on table public.products, public.categories, public.units, public.profiles,
  public.price_history, public.user_activities, public.device_tokens from anon;

-- =============================================================================
-- 4. تقوية سياسة units وتقسيمها لسياسات صريحة + إضافة categories إلى Realtime
-- =============================================================================
drop policy if exists "units_write_admin" on public.units;
drop policy if exists "units_insert_admin" on public.units;
drop policy if exists "units_update_admin" on public.units;
drop policy if exists "units_delete_admin" on public.units;

create policy "units_insert_admin" on public.units
  for insert with check (shop_id = public.current_shop_id() and public.is_shop_admin());
create policy "units_update_admin" on public.units
  for update using (shop_id = public.current_shop_id() and public.is_shop_admin())
  with check (shop_id = public.current_shop_id() and public.is_shop_admin());
create policy "units_delete_admin" on public.units
  for delete using (shop_id = public.current_shop_id() and public.is_shop_admin());

-- =============================================================================
-- 5. تقوية RPC update_product_price (حساب تكلفة الوحدة بالخادم + numeric + ذرية كاملة)
-- =============================================================================
create or replace function public.update_product_price(
  p_product_id uuid,
  p_purchase_method public.purchase_method,
  p_purchased_qty numeric,
  p_units_per_pack numeric,
  p_total_purchase_amount numeric,
  p_new_buy numeric,
  p_new_unit_cost numeric,
  p_new_sell numeric,
  p_new_wholesale numeric,
  p_profit_method public.profit_method,
  p_profit_percent numeric
)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_shop_id uuid;
  v_user_name text;
  v_currency text;
  v_old public.products%rowtype;
  v_history_id uuid;
  v_unit_cost numeric(12, 3);
  v_effective_qty numeric(12, 3);
  v_effective_pack numeric(12, 3);
  v_total_buy numeric(12, 3);
  v_sell numeric(12, 3);
  v_wholesale numeric(12, 3);
  v_profit_value numeric(12, 3);
begin
  -- 1. التحقق من هوية المستخدم وصلاحياته وانتمائه للمحل
  if v_uid is null then
    raise exception 'يجب تسجيل الدخول أولاً';
  end if;

  if not public.is_shop_admin() then
    raise exception 'هذه العملية متاحة لصاحب المحل (Admin) فقط';
  end if;

  v_shop_id := public.current_shop_id();
  if v_shop_id is null then
    raise exception 'المستخدم غير مرتبط بمحل نشط';
  end if;

  -- 2. التحقق الصارم من القيم المالية والكميات (numeric)
  if p_purchase_method is null or p_profit_method is null then
    raise exception 'طريقة الشراء وطريقة الربح مطلوبتان';
  end if;

  if p_total_purchase_amount is null or p_total_purchase_amount < 0
     or p_total_purchase_amount > 999999999 then
    raise exception 'إجمالي مبلغ الشراء غير صالح';
  end if;

  if p_new_sell is null or p_new_sell < 0 or p_new_sell > 999999999
     or p_new_wholesale is null or p_new_wholesale < 0 or p_new_wholesale > 999999999 then
    raise exception 'أسعار البيع يجب أن تكون غير سالبة وضمن النطاق المسموح';
  end if;

  if p_profit_percent is null or p_profit_percent < 0 then
    raise exception 'قيمة/نسبة الربح لا يمكن أن تكون سالبة';
  end if;

  if p_profit_method = 'sale_percent' and p_profit_percent >= 100 then
    raise exception 'نسبة الربح من سعر البيع يجب أن تكون أقل من 100%';
  end if;

  -- 3. قفل صف المنتج والتحقق من تبعيته لنفس المحل (Atomic Lock)
  select * into v_old
  from public.products
  where id = p_product_id and shop_id = v_shop_id
  for update;

  if not found then
    raise exception 'المنتج غير موجود في هذا المحل';
  end if;

  -- 4. حساب تكلفة الوحدة داخل الخادم باستخدام numeric لمنع التلاعب
  v_total_buy := round(p_total_purchase_amount, 3);
  v_sell := round(p_new_sell, 3);
  v_wholesale := round(p_new_wholesale, 3);
  v_profit_value := round(p_profit_percent, 3);

  if p_purchase_method = 'pack' then
    if p_units_per_pack is null or p_units_per_pack <= 0 then
      raise exception 'عدد الوحدات داخل العبوة يجب أن يكون أكبر من صفر';
    end if;
    v_effective_pack := round(p_units_per_pack, 3);
    v_effective_qty := coalesce(nullif(round(p_purchased_qty, 3), 0), v_effective_pack);
    v_unit_cost := round(v_total_buy / v_effective_pack, 3);
  else
    -- الشراء بالعدد (الحبة): لا يغيّر units_per_pack ولا الوحدة الأساسية للمنتج
    if p_purchased_qty is null or p_purchased_qty <= 0 then
      raise exception 'عدد الحبات المشتراة يجب أن يكون أكبر من صفر';
    end if;
    v_effective_pack := null;
    v_effective_qty := round(p_purchased_qty, 3);
    v_unit_cost := round(v_total_buy / v_effective_qty, 3);
  end if;

  if v_unit_cost > 999999999 then
    raise exception 'تكلفة الوحدة المحسوبة خارج النطاق المسموح';
  end if;

  select full_name into v_user_name from public.profiles where id = v_uid;
  select currency into v_currency from public.shops where id = v_shop_id;
  v_currency := coalesce(v_currency, 'ر.ي');

  -- 5. تحديث المنتج + إدراج سجل الأسعار + إدراج نشاط المستخدم في معاملة ذرية واحدة
  update public.products
  set
    buy = v_total_buy,
    unit_cost = v_unit_cost,
    sell = v_sell,
    wholesale = v_wholesale,
    units_per_pack = case
      when p_purchase_method = 'pack' then v_effective_pack
      else units_per_pack
    end,
    profit_percent = v_profit_value,
    updated_at = now()
  where id = p_product_id and shop_id = v_shop_id;

  insert into public.price_history (
    shop_id, product_id, product_name_snapshot, currency,
    user_id, user_name, purchase_method, purchased_qty,
    units_per_pack, total_purchase_amount,
    old_buy, new_buy, old_unit_cost, new_unit_cost,
    old_sell, new_sell, old_wholesale, new_wholesale,
    profit_method, profit_percent, old_unit, new_unit
  )
  values (
    v_shop_id, v_old.id, v_old.name, v_currency,
    v_uid, coalesce(v_user_name, 'مستخدم'),
    p_purchase_method, v_effective_qty,
    v_effective_pack, v_total_buy,
    v_old.buy, v_total_buy,
    v_old.unit_cost, v_unit_cost,
    v_old.sell, v_sell,
    v_old.wholesale, v_wholesale,
    p_profit_method, v_profit_value,
    v_old.unit, v_old.unit
  )
  returning id into v_history_id;

  insert into public.user_activities (shop_id, user_id, user_name, description)
  values (
    v_shop_id, v_uid, coalesce(v_user_name, 'مستخدم'),
    'تحديث أسعار ' || v_old.name || ' (' ||
      case when p_purchase_method = 'pack' then 'بوحدة التعبئة' else 'بالعدد' end || ')'
  );

  return v_history_id;
end;
$$;

-- =============================================================================
-- 6. تقييد صلاحيات تنفيذ جميع دوال SECURITY DEFINER
-- =============================================================================
revoke all on function public.current_shop_id() from public, anon;
grant execute on function public.current_shop_id() to authenticated;

revoke all on function public.current_user_role() from public, anon;
grant execute on function public.current_user_role() to authenticated;

revoke all on function public.is_shop_admin() from public, anon;
grant execute on function public.is_shop_admin() to authenticated;

revoke all on function public.validate_product_category_shop() from public, anon;
revoke all on function public.protect_profile_immutable_fields() from public, anon;

revoke all on function public.update_product_price(
  uuid, public.purchase_method, numeric, numeric, numeric,
  numeric, numeric, numeric, numeric, public.profit_method, numeric
) from public, anon;
grant execute on function public.update_product_price(
  uuid, public.purchase_method, numeric, numeric, numeric,
  numeric, numeric, numeric, numeric, public.profit_method, numeric
) to authenticated;

-- تفعيل Realtime على categories أيضاً (products و price_history مفعّلة في 000001)
do $$
begin
  alter publication supabase_realtime add table public.categories;
exception
  when duplicate_object then null;
end;
$$;
