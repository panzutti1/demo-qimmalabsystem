// Company logo clean-up on upload: a flat background (white, black, grey) is removed, the empty margin is cut and
// white lettering that stood on a dark background is darkened, so the logo reads on the white papers and tiles it is
// printed on. Pure pixel work (`cleanPixels`) + a small canvas wrapper (`cleanLogo`). A logo on a photo or a gradient
// is left as it is; a strong colour behind it is kept unless the person asks (`force`).

export type Pixels = { data: Uint8ClampedArray; width: number; height: number };
export type CleanResult = {
  pixels: Pixels;
  /** something was changed */
  changed: boolean;
  /** why it was left alone */
  skipped?: "busy" | "coloured" | "empty";
};

const INK: [number, number, number] = [16, 41, 44];
const NOISE = 20; // compression noise around a flat colour
const SAME = 26;

const lum = (r: number, g: number, b: number) => (0.2126 * r + 0.7152 * g + 0.0722 * b) / 255;
const spread = (r: number, g: number, b: number) => Math.max(r, g, b) - Math.min(r, g, b);

/** The flat colour along the picture's edge; "clear" when the edge is already transparent; null when it isn't flat. */
export function edgeColour(p: Pixels): [number, number, number] | "clear" | null {
  const { data, width: w, height: h } = p;
  const at: number[] = [];
  for (let x = 0; x < w; x++) at.push(x, (h - 1) * w + x);
  for (let y = 0; y < h; y++) at.push(y * w, y * w + w - 1);
  const solid = at.filter((i) => data[i * 4 + 3]! > 200);
  if (solid.length < at.length * 0.3) return "clear";
  const mid = (c: number) => {
    const v = solid.map((i) => data[i * 4 + c]!).sort((a, b) => a - b);
    return v[v.length >> 1]!;
  };
  const bg: [number, number, number] = [mid(0), mid(1), mid(2)];
  const same = solid.filter(
    (i) =>
      Math.max(
        Math.abs(data[i * 4]! - bg[0]),
        Math.abs(data[i * 4 + 1]! - bg[1]),
        Math.abs(data[i * 4 + 2]! - bg[2]),
      ) <= SAME,
  ).length;
  return same >= solid.length * 0.9 ? bg : null;
}

/** How far each pixel is from the background, and the furthest value within 2 px (so edges fade, flat parts don't). */
function distances(p: Pixels, bg: [number, number, number]) {
  const { data, width: w, height: h } = p;
  const d = new Float32Array(w * h);
  for (let i = 0; i < d.length; i++)
    d[i] = Math.max(
      Math.abs(data[i * 4]! - bg[0]),
      Math.abs(data[i * 4 + 1]! - bg[1]),
      Math.abs(data[i * 4 + 2]! - bg[2]),
    );
  const row = new Float32Array(w * h);
  const near = new Float32Array(w * h);
  const R = 2;
  for (let y = 0; y < h; y++)
    for (let x = 0; x < w; x++) {
      let m = 0;
      for (let k = Math.max(0, x - R); k <= Math.min(w - 1, x + R); k++) m = Math.max(m, d[y * w + k]!);
      row[y * w + x] = m;
    }
  for (let y = 0; y < h; y++)
    for (let x = 0; x < w; x++) {
      let m = 0;
      for (let k = Math.max(0, y - R); k <= Math.min(h - 1, y + R); k++) m = Math.max(m, row[k * w + x]!);
      near[y * w + x] = m;
    }
  return { d, near };
}

/** White / light grey shapes that stand on nothing (not letters inside a coloured badge) become dark ink. */
function darkenLight(out: Uint8ClampedArray, w: number, h: number): boolean {
  const n = w * h;
  const light = new Uint8Array(n);
  for (let i = 0; i < n; i++) {
    const r = out[i * 4]!,
      g = out[i * 4 + 1]!,
      b = out[i * 4 + 2]!;
    if (out[i * 4 + 3]! > 8 && spread(r, g, b) < 48 && lum(r, g, b) > 0.62) light[i] = 1;
  }
  let changed = false;
  const stack: number[] = [];
  for (let s = 0; s < n; s++) {
    if (light[s] !== 1) continue;
    const part: number[] = [];
    let open = 0,
      closed = 0;
    stack.push(s);
    light[s] = 2;
    while (stack.length) {
      const i = stack.pop()!;
      part.push(i);
      const x = i % w;
      for (const j of [x > 0 ? i - 1 : -1, x < w - 1 ? i + 1 : -1, i - w, i + w]) {
        if (j < 0 || j >= n) {
          open++;
          continue;
        }
        if (light[j] === 1) {
          light[j] = 2;
          stack.push(j);
        } else if (light[j] === 0) {
          if (out[j * 4 + 3]! <= 8) open++;
          else closed++;
        }
      }
    }
    if (open < closed) continue;
    changed = true;
    for (const i of part) {
      out[i * 4] = INK[0];
      out[i * 4 + 1] = INK[1];
      out[i * 4 + 2] = INK[2];
    }
  }
  return changed;
}

function trim(p: Pixels): Pixels {
  const { data, width: w, height: h } = p;
  let x0 = w,
    y0 = h,
    x1 = -1,
    y1 = -1;
  for (let y = 0; y < h; y++)
    for (let x = 0; x < w; x++)
      if (data[(y * w + x) * 4 + 3]! > 24) {
        x0 = Math.min(x0, x);
        x1 = Math.max(x1, x);
        y0 = Math.min(y0, y);
        y1 = Math.max(y1, y);
      }
  if (x1 < 0) return p;
  const pad = Math.max(1, Math.round(Math.max(x1 - x0, y1 - y0) * 0.02));
  x0 = Math.max(0, x0 - pad);
  y0 = Math.max(0, y0 - pad);
  x1 = Math.min(w - 1, x1 + pad);
  y1 = Math.min(h - 1, y1 + pad);
  const nw = x1 - x0 + 1,
    nh = y1 - y0 + 1;
  const out = new Uint8ClampedArray(nw * nh * 4);
  for (let y = 0; y < nh; y++)
    out.set(data.subarray(((y + y0) * w + x0) * 4, ((y + y0) * w + x0 + nw) * 4), y * nw * 4);
  return { data: out, width: nw, height: nh };
}

export function cleanPixels(p: Pixels, force = false): CleanResult {
  const { data, width: w, height: h } = p;
  const bg = edgeColour(p);
  if (!bg) return { pixels: p, changed: false, skipped: "busy" };
  const out = new Uint8ClampedArray(data);
  if (bg !== "clear") {
    const dark = lum(...bg) < 0.2;
    if (!force && !dark && spread(...bg) > 40) return { pixels: p, changed: false, skipped: "coloured" };
    const { d, near } = distances(p, bg);
    let kept = 0;
    for (let i = 0; i < w * h; i++) {
      const a = d[i]! <= NOISE ? 0 : Math.min(1, (d[i]! - NOISE) / (Math.max(near[i]!, 50) - NOISE));
      if (a > 0.5) kept++;
      out[i * 4 + 3] = Math.round(a * data[i * 4 + 3]!);
      if (a > 0)
        for (let c = 0; c < 3; c++) out[i * 4 + c] = (data[i * 4 + c]! - (1 - a) * bg[c]!) / a;
    }
    if (kept < w * h * 0.003) return { pixels: p, changed: false, skipped: "empty" };
    if (lum(...bg) < 0.62) darkenLight(out, w, h);
    return { pixels: trim({ data: out, width: w, height: h }), changed: true };
  }
  const inked = darkenLight(out, w, h);
  const cut = trim({ data: out, width: w, height: h });
  return { pixels: cut, changed: inked || cut.width !== w || cut.height !== h };
}

const MAX = 900;

/** Cleans an uploaded picture. SVG files are returned untouched (they scale and are normally transparent). */
export async function cleanLogo(
  file: Blob,
  force = false,
): Promise<{ file: File | null; skipped?: CleanResult["skipped"] | "svg" }> {
  if (file.type === "image/svg+xml") return { file: null, skipped: "svg" };
  const img = await createImageBitmap(file);
  const k = Math.min(1, MAX / Math.max(img.width, img.height));
  const w = Math.max(1, Math.round(img.width * k));
  const h = Math.max(1, Math.round(img.height * k));
  const cv = document.createElement("canvas");
  cv.width = w;
  cv.height = h;
  const cx = cv.getContext("2d", { willReadFrequently: true });
  if (!cx) return { file: null };
  cx.drawImage(img, 0, 0, w, h);
  img.close();
  const r = cleanPixels(cx.getImageData(0, 0, w, h), force);
  if (!r.changed) return { file: null, skipped: r.skipped };
  cv.width = r.pixels.width;
  cv.height = r.pixels.height;
  const o = cx.createImageData(r.pixels.width, r.pixels.height);
  o.data.set(r.pixels.data);
  cx.putImageData(o, 0, 0);
  const blob = await new Promise<Blob | null>((ok) => cv.toBlob(ok, "image/png"));
  return { file: blob ? new File([blob], "logo.png", { type: "image/png" }) : null };
}
