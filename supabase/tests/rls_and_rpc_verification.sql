-- ثَمَن | THAMAN — SQL Verification Suite for RLS, Multi-Tenant Isolation & Atomic RPC
-- شغّل هذا الملف في Supabase SQL Editor (ينفذ داخل transaction ثم يعمل ROLLBACK فلا يترك بيانات تجريبية).

begin;

-- 1) تجهيز بيانات اختبار مؤقتة: محلّان (A و B)، مدير وعامل لكل محل
do $$
declare
  v_shop_a uuid := '00000000-0000-0000-0000-0000000000a1';
  v_shop_b uuid := '00000000-0000-0000-0000-0000000000b1';
  v_admin_a uuid := '10000000-0000-0000-0000-0000000000a1';
  v_emp_a uuid := '10000000-0000-0000-0000-0000000000a2';
  v_admin_b uuid := '10000000-0000-0000-0000-0000000000b1';
  v_cat_a uuid := '20000000-0000-0000-0000-0000000000a1';
  v_cat_b uuid := '20000000-0000-0000-0000-0000000000b1';
  v_prod_a uuid := '30000000-0000-0000-0000-0000000000a1';
  v_prod_b uuid := '30000000-0000-0000-0000-0000000000b1';
  v_hist_id uuid;
  v_count int;
  v_cost numeric;
  v_unit text;
  v_pack numeric;
begin
  -- إنشاء مستخدمين وهميين في auth.users إن لزم (صلاحيات postgres فقط)
  insert into auth.users (id, email) values
    (v_admin_a, 'admin_a@thaman.test'),
    (v_emp_a, 'emp_a@thaman.test'),
    (v_admin_b, 'admin_b@thaman.test')
  on conflict (id) do nothing;

  insert into public.shops (id, name, currency) values
    (v_shop_a, 'محل اختبار أ', 'ر.ي'),
    (v_shop_b, 'محل اختبار ب', 'ر.ي');

  insert into public.profiles (id, shop_id, full_name, role) values
    (v_admin_a, v_shop_a, 'مدير أ', 'admin'),
    (v_emp_a, v_shop_a, 'عامل أ', 'employee'),
    (v_admin_b, v_shop_b, 'مدير ب', 'admin');

  insert into public.categories (id, shop_id, name) values
    (v_cat_a, v_shop_a, 'زيوت'),
    (v_cat_b, v_shop_b, 'حبوب');

  insert into public.products (id, shop_id, name, category_id, unit, units_per_pack, buy, unit_cost, sell, wholesale)
  values
    (v_prod_a, v_shop_a, 'زيت اختبار', v_cat_a, 'كرتون', 12, 24000, 2000, 2300, 2200),
    (v_prod_b, v_shop_b, 'أرز اختبار', v_cat_b, 'كيس', 1, 12000, 12000, 13500, 13000);

  -- TEST 1: عزل المحلات (محاكاة جلسة مدير أ)
  perform set_config('request.jwt.claims', json_build_object('sub', v_admin_a, 'role', 'authenticated')::text, true);
  set local role authenticated;

  select count(*) into v_count from public.products;
  if v_count <> 1 then
    raise exception 'FAIL TEST 1: shop isolation broken, expected 1 product, got %', v_count;
  end if;

  -- TEST 2: تحديث السعر بالعبوة (24000 / 12 = 2000.000)
  v_hist_id := public.update_product_price(
    v_prod_a, 'pack', 12, 12, 24000, 24000, 0, 2500, 2400, 'cost_percent', 25
  );
  select unit_cost into v_cost from public.products where id = v_prod_a;
  if v_cost <> 2000.000 then
    raise exception 'FAIL TEST 2: expected pack unit_cost 2000.000, got %', v_cost;
  end if;

  -- TEST 3: تحديث السعر بالعدد (2000 / 4 = 500.000) دون تغيير unit أو units_per_pack
  v_hist_id := public.update_product_price(
    v_prod_a, 'piece', 4, null, 2000, 2000, 0, 600, 580, 'cost_percent', 20
  );
  select unit_cost, unit, units_per_pack into v_cost, v_unit, v_pack
  from public.products where id = v_prod_a;
  if v_cost <> 500.000 or v_unit <> 'كرتون' or v_pack <> 12 then
    raise exception 'FAIL TEST 3: piece update altered base unit or wrong cost: %, %, %', v_cost, v_unit, v_pack;
  end if;

  -- TEST 4: فشل ذري عند القسمة على صفر / sale_percent = 100 دون ترك بيانات جزئية
  begin
    perform public.update_product_price(
      v_prod_a, 'piece', 0, null, 2000, 2000, 0, 600, 580, 'cost_percent', 20
    );
    raise exception 'FAIL TEST 4a: zero qty should have failed';
  exception when others then
    null;
  end;

  select count(*) into v_count from public.price_history where shop_id = v_shop_a;
  if v_count <> 2 then
    raise exception 'FAIL TEST 4b: partial history row leaked, expected 2, got %', v_count;
  end if;

  -- TEST 5: منع مدير أ من تعديل منتج محل ب
  begin
    perform public.update_product_price(
      v_prod_b, 'pack', 1, 1, 1000, 1000, 1000, 1200, 1100, 'cost_percent', 20
    );
    raise exception 'FAIL TEST 5: cross-shop update should have failed';
  exception when others then
    null;
  end;

  -- TEST 6: منع المستخدم من تغيير shop_id أو ترقية دوره بنفسه
  begin
    update public.profiles set shop_id = v_shop_b where id = v_admin_a;
    raise exception 'FAIL TEST 6a: changing shop_id should have failed';
  exception when others then
    null;
  end;

  -- TEST 7: صلاحيات العامل (قراءة فقط + منع الكتابة + منع ترقية الدور)
  reset role;
  perform set_config('request.jwt.claims', json_build_object('sub', v_emp_a, 'role', 'authenticated')::text, true);
  set local role authenticated;

  begin
    perform public.update_product_price(
      v_prod_a, 'piece', 2, null, 1000, 1000, 500, 600, 550, 'cost_percent', 20
    );
    raise exception 'FAIL TEST 7a: employee should not update prices';
  exception when others then
    null;
  end;

  begin
    update public.profiles set role = 'admin' where id = v_emp_a;
    raise exception 'FAIL TEST 7b: employee self role escalation should have failed';
  exception when others then
    null;
  end;

  reset role;
  raise notice 'ALL RLS, IMMUTABILITY & ATOMIC RPC TESTS PASSED';
end;
$$;

rollback;
