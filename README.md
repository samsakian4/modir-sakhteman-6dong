# شش‌دنگ (Full Share) — پروژه‌ی نهایی

## ساختار
- `app/` — اپ کامل (index.html تک‌فایلی + sw.js + manifest + آیکن‌ها). مسیرها نسبی‌اند؛ روی هر هاست استاتیک یا زیرمسیر (مثل GitHub Pages) کار می‌کند.
- `supabase/functions/notify-push/index.ts` — Edge Function ارسال پوش (verify_jwt=false). کلیدهای VAPID را از جدول `push_config` می‌خواند، پس در کد هیچ کلید خصوصی‌ای نیست.

## قابلیت‌های این نسخه
- اعلان درون‌برنامه‌ای (زنگ + بج، toast، صفحه‌ی «هزینه‌ها و پرداخت‌ها») برای: اعلام هزینه، پرداخت واحد، هزینه از صندوق، صدور شارژ، دریافت شارژ
- پوش وب (sw.js) به همه‌ی دستگاه‌های ثبت‌شده‌ی ساختمان
- پیوست تصویر/PDF (حداکثر ۸MB) روی هزینه، پرداخت و دریافت شارژ؛ فقط مدیر می‌تواند اضافه/حذف کند

## Supabase (پروژه‌ی twkzifnwqstchmhqwfbu)
- جدول‌ها: `notifications`, `attachments`, `push_subscriptions`, `push_config` (+ جدول‌های قبلی اپ)
- RLS: درج/حذف اعلان و پیوست فقط مدیر؛ خواندن برای همه‌ی کاربران واردشده
- ترایگر روی `notifications` → pg_net → `notify-push`
- بکت خصوصی Storage با نام `attachments` (حد ۸MB، image/pdf)
- کلید عمومی VAPID داخل index.html است؛ کلید خصوصی فقط در `push_config`

اسکیمای کامل (جدول‌ها، RLS، توابع، ترایگر، بکت Storage) در `supabase/migrations/0001_schema.sql` است. کلیدهای VAPID در جدول `push_config` ساخته می‌شوند و در ریپو نیستند.

## راه‌اندازی
1. محتوای `app/` را روی هاست استاتیک آپلود کن.
2. در Supabase → Authentication → URL Configuration، Site URL و Redirect URL را روی آدرس هاست بگذار.
3. هر دستگاه یک بار در صفحه‌ی اعلان‌ها «فعال‌سازی اعلان» را بزند (آیفون: اول Add to Home Screen).
