import { describe, expect, it } from "vitest";
import { cleanPixels, edgeColour, type Pixels } from "@/features/company/logo-clean";

type C = [number, number, number, number?];
function pic(w: number, h: number, bg: C, boxes: [number, number, number, number, C][]): Pixels {
  const data = new Uint8ClampedArray(w * h * 4);
  const put = (x: number, y: number, c: C) => data.set([c[0], c[1], c[2], c[3] ?? 255], (y * w + x) * 4);
  for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) put(x, y, bg);
  for (const [x0, y0, bw, bh, c] of boxes)
    for (let y = y0; y < y0 + bh; y++) for (let x = x0; x < x0 + bw; x++) put(x, y, c);
  return { data, width: w, height: h };
}
const colours = (p: Pixels) => {
  const s = new Set<string>();
  for (let i = 0; i < p.width * p.height; i++)
    if (p.data[i * 4 + 3]! > 200) s.add([...p.data.subarray(i * 4, i * 4 + 3)].join());
  return s;
};

describe("logo clean-up", () => {
  it("black background: removed, margin cut, white words darkened, brand colour kept", () => {
    const r = cleanPixels(pic(60, 60, [2, 3, 6], [[15, 20, 10, 8, [255, 255, 255]], [30, 20, 10, 8, [94, 255, 64]]]));
    expect(r.changed).toBe(true);
    expect(r.pixels.width).toBeLessThan(32);
    expect(r.pixels.data[3]).toBeLessThan(30);
    expect(colours(r.pixels)).toEqual(new Set(["16,41,44", "94,255,64"]));
  });

  it("white background: removed, colours untouched", () => {
    const r = cleanPixels(pic(40, 40, [255, 255, 255], [[10, 10, 12, 12, [20, 60, 160]]]));
    expect(r.changed).toBe(true);
    expect(colours(r.pixels)).toEqual(new Set(["20,60,160"]));
  });

  it("white letters inside a coloured badge stay white", () => {
    const r = cleanPixels(pic(60, 60, [0, 0, 0], [[10, 10, 40, 40, [20, 90, 200]], [22, 22, 14, 14, [255, 255, 255]]]));
    expect(colours(r.pixels)).toEqual(new Set(["20,90,200", "255,255,255"]));
  });

  it("a strong colour behind the logo is kept unless asked", () => {
    const red = pic(40, 40, [210, 30, 40], [[10, 10, 12, 12, [255, 255, 255]]]);
    expect(cleanPixels(red)).toMatchObject({ changed: false, skipped: "coloured" });
    expect(cleanPixels(red, true).changed).toBe(true);
  });

  it("a photo background is left alone", () => {
    const p = pic(40, 40, [0, 0, 0], []);
    for (let i = 0; i < 1600; i++) p.data.set([(i * 37) % 256, (i * 91) % 256, (i * 53) % 256, 255], i * 4);
    expect(edgeColour(p)).toBeNull();
    expect(cleanPixels(p)).toMatchObject({ changed: false, skipped: "busy" });
  });

  it("an already transparent logo is only trimmed", () => {
    const r = cleanPixels(pic(40, 40, [0, 0, 0, 0], [[10, 10, 12, 12, [20, 60, 160]]]));
    expect(r.pixels.width).toBeLessThan(16);
    expect(colours(r.pixels)).toEqual(new Set(["20,60,160"]));
  });
});
