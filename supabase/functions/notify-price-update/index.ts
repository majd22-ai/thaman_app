// Supabase Edge Function template: notify-price-update
// Sends deduplicated FCM push notifications to all active devices in the same shop_id.
// Secrets are read strictly from Deno.env (never stored in Flutter).

import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

interface PriceHistoryRecord {
  id: string;
  shop_id: string;
  product_name_snapshot: string;
  new_sell: number;
  currency: string;
  created_at: string;
}

Deno.serve(async (req) => {
  try {
    const payload = await req.json();
    const record: PriceHistoryRecord | undefined = payload?.record;
    if (!record?.id || !record?.shop_id) {
      return new Response(JSON.stringify({ error: "Invalid payload" }), { status: 400 });
    }

    const supabaseUrl = Deno.env.get("SUPABASE_URL")!;
    const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
    const fcmServerKey = Deno.env.get("FCM_SERVER_KEY");

    const supabase = createClient(supabaseUrl, serviceRoleKey);

    const { data: shop } = await supabase
      .from("shops")
      .select("name")
      .eq("id", record.shop_id)
      .single();

    const { data: tokens } = await supabase
      .from("device_tokens")
      .select("token")
      .eq("shop_id", record.shop_id);

    if (!tokens || tokens.length === 0) {
      return new Response(JSON.stringify({ sent: 0 }), { status: 200 });
    }

    const title = `تحديث سعر · ${shop?.name ?? "ثَمَن"}`;
    const body = `${record.product_name_snapshot}: ${Number(record.new_sell).toFixed(3)} ${record.currency}`;

    if (!fcmServerKey) {
      return new Response(
        JSON.stringify({ warning: "FCM_SERVER_KEY not configured", title, body, targets: tokens.length }),
        { status: 200 },
      );
    }

    // Deduplicate using collapse_key / message_id mapped to history record.id
    const results = await Promise.all(
      tokens.map((t) =>
        fetch("https://fcm.googleapis.com/fcm/send", {
          method: "POST",
          headers: {
            "Content-Type": "application/json",
            Authorization: `key=${fcmServerKey}`,
          },
          body: JSON.stringify({
            to: t.token,
            collapse_key: `price-${record.id}`,
            notification: { title, body },
            data: {
              history_id: record.id,
              shop_id: record.shop_id,
              product_name: record.product_name_snapshot,
              new_price: String(record.new_sell),
              currency: record.currency,
              updated_at: record.created_at,
            },
          }),
        }),
      ),
    );

    return new Response(JSON.stringify({ sent: results.length }), { status: 200 });
  } catch (err) {
    return new Response(JSON.stringify({ error: String(err) }), { status: 500 });
  }
});
