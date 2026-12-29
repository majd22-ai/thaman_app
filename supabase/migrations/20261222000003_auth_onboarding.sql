-- ثَمَن | THAMAN — Atomic Shop Owner Onboarding RPC
-- Migration: 20261222000003_auth_onboarding.sql
-- يُنشئ المحل + ملف صاحب المحل (admin) + وحدات القياس الأساسية في معاملة ذرية واحدة.

create or replace function public.register_shop_owner(
  p_shop_name text,
  p_full_name text
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_shop_id uuid;
  v_existing_shop uuid;
  v_clean_shop text := trim(coalesce(p_shop_name, ''));
  v_clean_name text := trim(coalesce(p_full_name, ''));
begin
  if v_uid is null then
    raise exception 'يجب تسجيل الدخول أولاً لإكمال إنشاء المحل';
  end if;

  if char_length(v_clean_shop) < 1 or char_length(v_clean_shop) > 80 then
    raise exception 'اسم المحل مطلوب (1 إلى 80 حرفاً)';
  end if;

  if char_length(v_clean_name) < 1 or char_length(v_clean_name) > 80 then
    raise exception 'اسم صاحب المحل مطلوب (1 إلى 80 حرفاً)';
  end if;

  -- منع إنشاء محل آخر لنفس المستخدم أو تغيير shop_id
  select shop_id into v_existing_shop
  from public.profiles
  where id = v_uid;

  if found then
    raise exception 'الحساب مرتبط بمحل بالفعل ولا يمكن إعادة تسجيله';
  end if;

  -- إنشاء المحل بعملة الريال اليمني فقط
  insert into public.shops (name, currency)
  values (v_clean_shop, 'ر.ي')
  returning id into v_shop_id;

  -- ربط المستخدم كمدير (admin) للمحل الجديد
  insert into public.profiles (id, shop_id, full_name, role, is_active)
  values (v_uid, v_shop_id, v_clean_name, 'admin', true);

  -- إضافة وحدات القياس الأساسية الافتراضية للمحل
  insert into public.units (shop_id, name, dimension, factor, is_system) values
    (v_shop_id, 'حبة', 'عبوات', 1, true),
    (v_shop_id, 'درزن', 'عبوات', 12, true),
    (v_shop_id, 'كرتون', 'عبوات', 12, true),
    (v_shop_id, 'شدة', 'عبوات', 6, true),
    (v_shop_id, 'كجم', 'وزن', 1000, true),
    (v_shop_id, 'جرام', 'وزن', 1, true),
    (v_shop_id, 'لتر', 'حجم', 1, true),
    (v_shop_id, 'ملليلتر', 'حجم', 0.001, true),
    (v_shop_id, 'جالون', 'حجم', 3.785, true),
    (v_shop_id, 'متر', 'طول', 1, true)
  on conflict (shop_id, name) do nothing;

  insert into public.user_activities (shop_id, user_id, user_name, description)
  values (v_shop_id, v_uid, v_clean_name, 'إنشاء حساب المحل: ' || v_clean_shop);

  return jsonb_build_object(
    'shop_id', v_shop_id,
    'shop_name', v_clean_shop,
    'user_id', v_uid,
    'full_name', v_clean_name,
    'role', 'admin',
    'currency', 'ر.ي'
  );
end;
$$;

revoke all on function public.register_shop_owner(text, text) from public, anon;
grant execute on function public.register_shop_owner(text, text) to authenticated;
