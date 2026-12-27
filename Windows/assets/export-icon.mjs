// Maintainer tool only. Windows builds link the checked-in ICO.
import { createRequire } from "node:module";
import { readFileSync, writeFileSync } from "node:fs";

const sharp = createRequire(import.meta.url)("sharp");
const svg = readFileSync(new URL("./KeyBeacon.svg", import.meta.url));
const sizes = [16, 20, 24, 32, 40, 48, 64, 96, 128, 256];
const directory = Buffer.alloc(6 + 16 * sizes.length);
directory.writeUInt16LE(1, 2); // ICO, not CUR
directory.writeUInt16LE(sizes.length, 4);

const images = [];
let offset = directory.length;
for (const [i, size] of sizes.entries()) {
    const png = await sharp(svg, { density: 144 }).resize(size, size).png().toBuffer();
    const pos = 6 + 16 * i;
    directory[pos] = directory[pos + 1] = size === 256 ? 0 : size;
    directory.writeUInt16LE(1, pos + 4);
    directory.writeUInt16LE(32, pos + 6);
    directory.writeUInt32LE(png.length, pos + 8);
    directory.writeUInt32LE(offset, pos + 12);
    images.push(png);
    offset += png.length;
}
writeFileSync(new URL("./KeyBeacon.ico", import.meta.url), Buffer.concat([directory, ...images]));
