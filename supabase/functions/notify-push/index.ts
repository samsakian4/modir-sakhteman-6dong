import { createClient } from "npm:@supabase/supabase-js@2";
import webpush from "npm:web-push@3.6.7";

// این تابع بعد از هر اعلان جدید (تریگر دیتابیس) صدا زده می‌شود و پوش را برای همه‌ی دستگاه‌های ثبت‌شده می‌فرستد.
// فقط شناسه‌ی اعلان را می‌گیرد و خودش از دیتابیس می‌خواند؛ هر اعلان فقط یک بار ارسال می‌شود (pushed_at).
const admin = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, { auth: { persistSession: false } });

const MONTHS = ["فروردین","اردیبهشت","خرداد","تیر","مرداد","شهریور","مهر","آبان","آذر","دی","بهمن","اسفند"];
const faDigits = (s: string | number) => String(s).replace(/\d/g, (d) => "۰۱۲۳۴۵۶۷۸۹"[+d]);
const faNum = (n: number) => Math.round(n).toLocaleString("fa-IR");
const toman = (n: number) => faNum(n) + " تومان";
const jdate = (iso?: string | null) => {
  if (!iso) return "";
  try {
    return new Date(String(iso).slice(0, 10) + "T00:00:00Z").toLocaleDateString("fa-IR", { calendar: "persian", year: "numeric", month: "long", day: "numeric", timeZone: "UTC" });
  } catch { return String(iso); }
};
const periodLabel = (p?: string | null) => {
  if (!p) return "";
  const [y, m] = p.split("-").map(Number);
  return (MONTHS[m - 1] || "") + " " + faDigits(y);
};
const json = (o: unknown, status = 200) => new Response(JSON.stringify(o), { status, headers: { "Content-Type": "application/json" } });

Deno.serve(async (req) => {
  try {
    const { id } = await req.json();
    if (!id || typeof id !== "string") return json({ ok: false, error: "bad id" }, 400);

    // فقط اولین فراخوانی اجازه‌ی ارسال دارد
    const { data: n } = await admin.from("notifications").update({ pushed_at: new Date().toISOString() }).eq("id", id).is("pushed_at", null).select().maybeSingle();
    if (!n) return json({ ok: true, skipped: true });

    const { data: cfg } = await admin.from("push_config").select("*").eq("id", 1).single();
    if (!cfg) return json({ ok: false, error: "no vapid config" }, 500);
    webpush.setVapidDetails(cfg.subject, cfg.vapid_public, cfg.vapid_private);

    const { data: subs } = await admin.from("push_subscriptions").select("*");
    if (!subs || subs.length === 0) return json({ ok: true, sent: 0 });

    // سهم هر واحد (برای شخصی‌سازی متن)
    const shareOf: Record<string, number> = {};
    if (n.kind === "expense_declared" && n.ref_id) {
      const { data } = await admin.from("expense_shares").select("unit_id,amount_due").eq("expense_id", n.ref_id);
      (data || []).forEach((r) => { shareOf[r.unit_id] = Number(r.amount_due); });
    }
    if (n.kind === "charge_issued" && n.period) {
      const { data } = await admin.from("fund_charges").select("unit_id,amount_due").eq("period", n.period);
      (data || []).forEach((r) => { shareOf[r.unit_id] = Number(r.amount_due); });
    }

    const t = n.title || "";
    const amt = Number(n.amount) || 0;
    const build = (unitId: string | null) => {
      const mine = unitId && shareOf[unitId] != null ? ` سهم واحد شما: ${toman(shareOf[unitId])}.` : "";
      switch (n.kind) {
        case "expense_declared":
          return { title: "هزینه جدید اعلام شد", body: `مدیر ساختمان هزینه «${t}» را به مبلغ ${toman(amt)} اعلام کرد.${mine}` };
        case "expense_paid":
          return { title: "پرداخت ثبت شد", body: `${n.unit_name || "یک واحد"} مبلغ ${toman(amt)} بابت هزینه «${t}» را در تاریخ ${jdate(n.event_date)} پرداخت کرد.` };
        case "fund_expense":
          return { title: "هزینه از صندوق پرداخت شد", body: `مدیر هزینه «${t}» به مبلغ ${toman(amt)} را در تاریخ ${jdate(n.event_date)} از صندوق ساختمان پرداخت کرد.` };
        case "charge_issued":
          return { title: "شارژ ماه صادر شد", body: `شارژ ${periodLabel(n.period)} صادر شد.${mine}` };
        case "charge_paid":
          return { title: "پرداخت شارژ ثبت شد", body: `${n.unit_name || "یک واحد"} مبلغ ${toman(amt)} شارژ ${periodLabel(n.period)} را در تاریخ ${jdate(n.event_date)} پرداخت کرد.` };
        default:
          return { title: "شش‌دنگ", body: t || "اعلان جدید" };
      }
    };

    let sent = 0, removed = 0, failed = 0;
    await Promise.all(subs.map(async (s) => {
      const m = build(s.unit_id);
      const payload = JSON.stringify({ title: m.title, body: m.body, tag: n.id, url: "/" });
      try {
        await webpush.sendNotification({ endpoint: s.endpoint, keys: { p256dh: s.p256dh, auth: s.auth } }, payload, { TTL: 86400 });
        sent++;
      } catch (e) {
        const code = (e as { statusCode?: number }).statusCode;
        if (code === 404 || code === 410) { await admin.from("push_subscriptions").delete().eq("endpoint", s.endpoint); removed++; }
        else { failed++; console.error("push failed", code, String(e)); }
      }
    }));
    return json({ ok: true, sent, removed, failed });
  } catch (e) {
    console.error(e);
    return json({ ok: false, error: String(e) }, 500);
  }
});

