// Supabase Edge Function: invite-employee
// تنشئ/تدعو حساب عامل وتربطه تلقائياً بمحل المدير المستدعي فقط (بدون الوثوق بأي shop_id من العميل).
// مفتاح SUPABASE_SERVICE_ROLE_KEY يُقرأ من Deno.env فقط ولا يُوضع داخل تطبيق Flutter أبداً.

import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

interface InviteRequest {
  full_name?: string;
  email?: string;
  role?: "admin" | "employee";
}

Deno.serve(async (req) => {
  if (req.method !== "POST") {
    return new Response(JSON.stringify({ error: "Method not allowed" }), { status: 405 });
  }

  try {
    const authHeader = req.headers.get("Authorization");
    if (!authHeader) {
      return new Response(JSON.stringify({ error: "يجب تسجيل الدخول أولاً" }), { status: 401 });
    }

    const supabaseUrl = Deno.env.get("SUPABASE_URL")!;
    const anonKey = Deno.env.get("SUPABASE_ANON_KEY")!;
    const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;

    // 1. التحقق من هوية المستدعي باستخدام رمز جلسته
    const userClient = createClient(supabaseUrl, anonKey, {
      global: { headers: { Authorization: authHeader } },
    });
    const {
      data: { user: caller },
      error: callerError,
    } = await userClient.auth.getUser();

    if (callerError || !caller) {
      return new Response(JSON.stringify({ error: "انتهت الجلسة أو الرمز غير صالح" }), { status: 401 });
    }

    // 2. التحقق من أن المستدعي Admin نشط وجلب shop_id من قاعدة البيانات نفسها
    const adminClient = createClient(supabaseUrl, serviceRoleKey);
    const { data: callerProfile, error: profileError } = await adminClient
      .from("profiles")
      .select("shop_id, role, is_active, full_name")
      .eq("id", caller.id)
      .single();

    if (profileError || !callerProfile || !callerProfile.is_active) {
      return new Response(JSON.stringify({ error: "حساب المدير غير مكتمل أو غير نشط" }), { status: 403 });
    }

    if (callerProfile.role !== "admin") {
      return new Response(JSON.stringify({ error: "إضافة العمال متاحة لصاحب المحل (Admin) فقط" }), { status: 403 });
    }

    // 3. التحقق من المدخلات
    const body = (await req.json()) as InviteRequest;
    const fullName = body.full_name?.trim() ?? "";
    const email = body.email?.trim().toLowerCase() ?? "";
    // الافتراضي دائماً employee، ويُسمح بـ admin فقط من قِبل Admin لنفس المحل
    const role = body.role === "admin" ? "admin" : "employee";

    if (!fullName || fullName.length > 80) {
      return new Response(JSON.stringify({ error: "اسم العامل مطلوب" }), { status: 400 });
    }
    if (!email || !email.includes("@")) {
      return new Response(JSON.stringify({ error: "البريد الإلكتروني غير صالح" }), { status: 400 });
    }

    // 4. دعوة المستخدم عبر Supabase Auth Admin API
    const { data: inviteData, error: inviteError } =
      await adminClient.auth.admin.inviteUserByEmail(email, {
        data: { full_name: fullName, shop_id: callerProfile.shop_id },
      });

    if (inviteError || !inviteData?.user) {
      return new Response(
        JSON.stringify({ error: inviteError?.message ?? "تعذر إنشاء دعوة المستخدم" }),
        { status: 400 },
      );
    }

    const newUserId = inviteData.user.id;

    // 5. ربط المستخدم الجديد بنفس محل المدير فقط
    const { error: insertError } = await adminClient.from("profiles").insert({
      id: newUserId,
      shop_id: callerProfile.shop_id,
      full_name: fullName,
      role,
      is_active: true,
    });

    if (insertError) {
      // تراجع ذري: حذف حساب Auth إذا فشل إنشاء profile حتى لا يبقى حساب ناقص
      await adminClient.auth.admin.deleteUser(newUserId);
      return new Response(
        JSON.stringify({ error: "تعذر ربط الحساب بالمحل: " + insertError.message }),
        { status: 500 },
      );
    }

    await adminClient.from("user_activities").insert({
      shop_id: callerProfile.shop_id,
      user_id: caller.id,
      user_name: callerProfile.full_name,
      description: `دعوة المستخدم ${fullName} (${role === "admin" ? "مدير" : "عامل"})`,
    });

    return new Response(
      JSON.stringify({
        user_id: newUserId,
        shop_id: callerProfile.shop_id,
        full_name: fullName,
        role,
        email,
      }),
      { status: 201 },
    );
  } catch (err) {
    return new Response(JSON.stringify({ error: String(err) }), { status: 500 });
  }
});
