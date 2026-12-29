# إعداد الخلفية السحابية (Supabase) — ثَمَن | THAMAN

## 1. تطبيق مخطط قاعدة البيانات
نفّذ الملفين بالترتيب داخل **Supabase SQL Editor** أو عبر Supabase CLI:
1. `supabase/migrations/20261222000001_initial_schema.sql`
2. `supabase/migrations/20261222000002_hardening_and_categories.sql`

ثم اختبر العزل والصلاحيات والدالة الذرية بتنفيذ:
- `supabase/tests/rls_and_rpc_verification.sql` (يعمل داخل `BEGIN; ... ROLLBACK;` ولا يترك أي بيانات تجريبية).

يتضمن المخطط:
- جداول: `shops`, `profiles`, `categories`, `units`, `products`, `price_history`, `user_activities`, `device_tokens`
- عزل كامل لكل محل عبر `shop_id` وسياسات **Row Level Security (RLS)** + Triggers لمنع تغيير `shop_id` أو ترقية الصلاحيات ذاتياً
- صلاحيات **Admin** للكتابة والتعديل والحذف، وصلاحيات **Employee** للعرض والبحث فقط
- قفل العملة على الريال اليمني (`ر.ي`)
- دالة ذرية `update_product_price(...)` تحسب `unit_cost` داخل الخادم بنوع `numeric` وتدعم الشراء بالعبوة وبالعدد
- تفعيل **Realtime** على `products`, `price_history`, `categories`

## 2. تشغيل التطبيق بمتغيرات البيئة (بدون مفاتيح سرية داخل الكود)
```sh
flutter run --dart-define=SUPABASE_URL=https://YOUR_PROJECT.supabase.co --dart-define=SUPABASE_ANON_KEY=YOUR_ANON_KEY
```

> لا تضع `service_role` أو `FCM_SERVER_KEY` داخل تطبيق Flutter أبداً.
