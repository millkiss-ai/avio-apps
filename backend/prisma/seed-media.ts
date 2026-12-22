import { deflateSync } from 'node:zlib';

/**
 * Tiny dependency-free PNG generator used to seed demo gallery photos.
 * Produces a small (few KB) gradient image as a `data:image/png;base64,...` URL.
 */

const CRC_TABLE = (() => {
  const table = new Uint32Array(256);
  for (let n = 0; n < 256; n++) {
    let c = n;
    for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1;
    table[n] = c >>> 0;
  }
  return table;
})();

function crc32(buffer: Buffer): number {
  let c = 0xffffffff;
  for (let i = 0; i < buffer.length; i++) c = CRC_TABLE[(c ^ buffer[i]) & 0xff] ^ (c >>> 8);
  return (c ^ 0xffffffff) >>> 0;
}

function chunk(type: string, data: Buffer): Buffer {
  const length = Buffer.alloc(4);
  length.writeUInt32BE(data.length, 0);
  const typeBuffer = Buffer.from(type, 'ascii');
  const crc = Buffer.alloc(4);
  crc.writeUInt32BE(crc32(Buffer.concat([typeBuffer, data])), 0);
  return Buffer.concat([length, typeBuffer, data, crc]);
}

type Rgb = [number, number, number];

function fromHex(hex: string): Rgb {
  const value = hex.replace('#', '');
  return [
    parseInt(value.slice(0, 2), 16),
    parseInt(value.slice(2, 4), 16),
    parseInt(value.slice(4, 6), 16),
  ];
}

function mix(a: Rgb, b: Rgb, t: number): Rgb {
  const k = Math.max(0, Math.min(1, t));
  return [a[0] + (b[0] - a[0]) * k, a[1] + (b[1] - a[1]) * k, a[2] + (b[2] - a[2]) * k];
}

function clamp255(value: number): number {
  return Math.max(0, Math.min(255, Math.round(value)));
}

export function gradientPhotoDataUrl(
  palette: [string, string, string],
  variant: number,
  width = 300,
  height = 380,
): string {
  const [c1, c2, c3] = palette.map(fromHex);
  const stride = width * 4 + 1;
  const raw = Buffer.alloc(stride * height);
  const mode = ((variant % 4) + 4) % 4;

  for (let y = 0; y < height; y++) {
    const row = y * stride;
    raw[row] = 0;
    const v = y / (height - 1);
    for (let x = 0; x < width; x++) {
      const u = x / (width - 1);
      let rgb: Rgb;

      if (mode === 0) {
        // Diagonal three-stop gradient with a soft glow.
        const t = Math.min(1, u * 0.55 + v * 0.75);
        rgb = t < 0.5 ? mix(c1, c2, t * 2) : mix(c2, c3, (t - 0.5) * 2);
        const dx = u - 0.72;
        const dy = v - 0.26;
        const glow = Math.max(0, 1 - Math.sqrt(dx * dx + dy * dy) / 0.34);
        rgb = mix(rgb, [255, 255, 255], glow * 0.22);
      } else if (mode === 1) {
        // Horizon with a sun.
        if (v < 0.62) {
          rgb = mix(c1, c2, v / 0.62);
        } else {
          rgb = mix(c3, c2, ((v - 0.62) / 0.38) * 0.55);
        }
        const dx = u - 0.5;
        const dy = v - 0.43;
        const d = Math.sqrt(dx * dx + dy * dy);
        if (d < 0.17) rgb = mix(rgb, [255, 236, 205], Math.min(1, (1 - d / 0.17) * 1.4));
      } else if (mode === 2) {
        // Radial burst with a light streak.
        const dx = u - 0.5;
        const dy = v - 0.5;
        const d = Math.min(1, Math.sqrt(dx * dx + dy * dy) * 1.5);
        rgb = d < 0.55 ? mix(c3, c2, d / 0.55) : mix(c2, c1, (d - 0.55) / 0.45);
        if (Math.abs(u - v) < 0.045) rgb = mix(rgb, [255, 255, 255], 0.25);
      } else {
        // Soft wavy bands.
        const band = (Math.sin((u + v) * Math.PI * 5) + 1) / 2;
        rgb = mix(mix(c1, c2, v), c3, band * 0.35);
      }

      const vx = u - 0.5;
      const vy = v - 0.5;
      const vignette = 1 - Math.min(0.32, (vx * vx + vy * vy) * 0.9);
      const offset = row + 1 + x * 4;
      raw[offset] = clamp255(rgb[0] * vignette);
      raw[offset + 1] = clamp255(rgb[1] * vignette);
      raw[offset + 2] = clamp255(rgb[2] * vignette);
      raw[offset + 3] = 255;
    }
  }

  const ihdr = Buffer.alloc(13);
  ihdr.writeUInt32BE(width, 0);
  ihdr.writeUInt32BE(height, 4);
  ihdr[8] = 8; // bit depth
  ihdr[9] = 6; // RGBA
  const signature = Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]);
  const png = Buffer.concat([
    signature,
    chunk('IHDR', ihdr),
    chunk('IDAT', deflateSync(raw, { level: 9 })),
    chunk('IEND', Buffer.alloc(0)),
  ]);
  return `data:image/png;base64,${png.toString('base64')}`;
}
