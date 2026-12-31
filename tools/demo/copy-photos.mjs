// Copies the hotel photos once from a public photo store into the demo's own storage. Reads only from the source.
// Needs DEMO_SERVICE_KEY and PHOTOS_SOURCE (https://<project>.supabase.co). Safe to run again: existing photos are skipped.
import { createClient } from "@supabase/supabase-js";
const DEMO = "https://fbkxivaqufsmeuqplumj.supabase.co";
const src = (process.env.PHOTOS_SOURCE || "").replace(/\/+$/, "");
if (!/^https:\/\/[a-z]{20}\.supabase\.co$/.test(src) || src === DEMO) throw new Error("PHOTOS_SOURCE must be the source project's address");
const db = createClient(DEMO, process.env.DEMO_SERVICE_KEY, { auth: { persistSession: false } });
const paths = new Set();
for (const [table, col] of [["accommodation_photos", "path"], ["accommodations", "cover_path"]])
  for (let from = 0; ; from += 1000) {
    const { data, error } = await db.from(table).select(col).order("id").range(from, from + 999);
    if (error) throw error;
    data.forEach((r) => r[col] && !r[col].includes(":") && paths.add(r[col]));
    if (data.length < 1000) break;
  }
const queue = [...paths];
let ok = 0, skipped = 0;
const failed = [];
async function worker() {
  for (let p; (p = queue.pop()); ) {
    try {
      const r = await fetch(`${src}/storage/v1/object/public/hotel-photos/${p.split("/").map(encodeURIComponent).join("/")}`);
      if (!r.ok) throw new Error(`source ${r.status}`);
      const { error } = await db.storage.from("hotel-photos").upload(p, await r.arrayBuffer(), { contentType: r.headers.get("content-type") || "image/jpeg", upsert: false });
      if (error && /exist/i.test(error.message)) skipped++;
      else if (error) throw error;
      else ok++;
    } catch (e) { failed.push(`${p}: ${e.message}`); }
  }
}
await Promise.all(Array.from({ length: 8 }, worker));
console.log({ photos: paths.size, copied: ok, skipped, failed: failed.length });
failed.slice(0, 10).forEach((f) => console.log(f));
if (failed.length > paths.size * 0.05) process.exit(1);
