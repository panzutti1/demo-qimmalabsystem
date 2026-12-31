# نسخة الديمو

نسخة منفصلة بالكامل: كود لوحده وقاعدة Supabase لوحدها (`fbkxivaqufsmeuqplumj`). مفيش أي نشر على سيرفر العميل الأصلي.

- **بناء القاعدة:** Actions ← Set up demo ← Run workflow ← `build`. لو اتخربت: نفس الخطوة مع `reset` (بتمسح الديمو وتبنيه من جديد).
- **Secrets المطلوبة:** `DEMO_DB_PASSWORD` (كلمة سر قاعدة الديمو لوحدها)، `DEMO_PASSWORD` (12 حرف أو أكتر)، `DEMO_SERVICE_KEY` (لنقل الصور بس).
- **الحسابات:** `gm@valleyx.demo` مدير عام، `heba@valleyx.demo` مالية، `sara@valleyx.demo` مبيعات، `mahmoud@valleyx.demo` حجوزات، `menna@valleyx.demo` مشتريات. كلهم بنفس `DEMO_PASSWORD`.
- **البيانات:** الفنادق والصور والوصف حقيقية. الأسعار والعملاء والموردين والحجوزات وهمية.
- `supabase/migrations_history` ملفات قديمة بتقراها الاختبارات بس، مش بتتطبق على القاعدة.
