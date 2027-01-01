import { deflateSync } from "node:zlib";

// Invented crests for the made-up demo schools, drawn here so no logo lookup (which could resolve to a
// real school) ever runs. Returned as a data URL: the app loads it like any other `favicon_url`.

export type Crest = "chevron" | "stripes" | "diamond" | "ring";

const SIZE = 128;

const inShape: Record<Crest, (x: number, y: number) => boolean> = {
  chevron: (x, y) => [0, 30].some((offset) => Math.abs(y - (40 + offset) - Math.abs(x - 64) * 0.6) < 9),
  stripes: (x, y) => [40, 64, 88].some((centre) => Math.abs(x + (y - 64) * 0.5 - centre) < 7),
  diamond: (x, y) => {
    const d = Math.abs(x - 64) + Math.abs(y - 64);
    return d < 20 || (d > 32 && d < 44);
  },
  ring: (x, y) => {
    const r = Math.hypot(x - 64, y - 64);
    return r < 15 || (r > 30 && r < 43);
  },
};

const CRC_TABLE = Array.from({ length: 256 }, (_, n) => {
  let c = n;
  for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1;
  return c >>> 0;
});

const crc32 = (bytes: Buffer): number =>
  (bytes.reduce((c, b) => CRC_TABLE[(c ^ b) & 0xff] ^ (c >>> 8), 0xffffffff) ^ 0xffffffff) >>> 0;

function chunk(type: string, data: Buffer): Buffer {
  const body = Buffer.concat([Buffer.from(type), data]);
  const length = Buffer.alloc(4);
  length.writeUInt32BE(data.length);
  const crc = Buffer.alloc(4);
  crc.writeUInt32BE(crc32(body));
  return Buffer.concat([length, body, crc]);
}

export function crestDataUrl(crest: Crest, colour: string): string {
  const rgb = [1, 3, 5].map((i) => parseInt(colour.slice(i, i + 2), 16));
  const rows = Buffer.alloc(SIZE * (SIZE * 3 + 1)); // one filter byte (0) leads each row
  for (let y = 0; y < SIZE; y++) {
    for (let x = 0; x < SIZE; x++) {
      const pixel = inShape[crest](x, y) ? [255, 255, 255] : rgb;
      rows.set(pixel, y * (SIZE * 3 + 1) + 1 + x * 3);
    }
  }
  const header = Buffer.alloc(13);
  header.writeUInt32BE(SIZE, 0);
  header.writeUInt32BE(SIZE, 4);
  header.set([8, 2, 0, 0, 0], 8); // 8-bit RGB
  const png = Buffer.concat([
    Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]),
    chunk("IHDR", header),
    chunk("IDAT", deflateSync(rows)),
    chunk("IEND", Buffer.alloc(0)),
  ]);
  return `data:image/png;base64,${png.toString("base64")}`;
}
