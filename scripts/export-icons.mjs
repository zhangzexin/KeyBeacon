// Maintainers only. Normal builds use the checked-in iconset and ICO.
import { createRequire } from "node:module";
import { mkdirSync, readFileSync, writeFileSync } from "node:fs";

const sharp = createRequire(import.meta.url)("sharp");
const artwork = new URL("../Brand/KeyBeacon.svg", import.meta.url);
const svg = readFileSync(artwork);
const windowsSizes = [16, 20, 24, 32, 40, 48, 64, 96, 128, 256];
const macPoints = [16, 32, 128, 256, 512];

// Render each size once. Shared sizes contain the very same PNG on both OSes.
// Keep the Windows 0.1.2 rasterization for every existing size. Start the
// Retina-only sizes from higher-density vectors instead of enlarging a PNG.
const frames = new Map();
for (const size of new Set([...windowsSizes, ...macPoints.flatMap(n => [n, 2 * n])])) {
    const density = Math.max(144, size * 72 / 256);
    frames.set(size, await sharp(svg, { density }).resize(size, size).png().toBuffer());
}

const directory = Buffer.alloc(6 + 16 * windowsSizes.length);
directory.writeUInt16LE(1, 2); // ICO, not CUR
directory.writeUInt16LE(windowsSizes.length, 4);
let offset = directory.length;
const images = windowsSizes.map((size, i) => {
    const png = frames.get(size);
    const pos = 6 + 16 * i;
    directory[pos] = directory[pos + 1] = size === 256 ? 0 : size;
    directory.writeUInt16LE(1, pos + 4);
    directory.writeUInt16LE(32, pos + 6);
    directory.writeUInt32LE(png.length, pos + 8);
    directory.writeUInt32LE(offset, pos + 12);
    offset += png.length;
    return png;
});

// Let macOS iconutil encode the ICNS, including legacy small-icon formats.
const iconset = new URL("../Brand/KeyBeacon.iconset/", import.meta.url);
mkdirSync(iconset, { recursive: true });
for (const points of macPoints) {
    const name = `icon_${points}x${points}`;
    writeFileSync(new URL(`${name}.png`, iconset), frames.get(points));
    writeFileSync(new URL(`${name}@2x.png`, iconset), frames.get(points * 2));
}
writeFileSync(new URL("../Windows/assets/KeyBeacon.ico", import.meta.url), Buffer.concat([directory, ...images]));
