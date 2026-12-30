// Compact colour and layout histograms stay in the manager's browser.
// Ignore white margins added by the preview service and downweight the edges.
export function describePackaging(pixels: Uint8ClampedArray, side: number) {
  let left = side, top = side, right = -1, bottom = -1;
  for (let i = 0; i < side * side; i++) {
    const offset = i * 4;
    if (Math.min(pixels[offset], pixels[offset + 1], pixels[offset + 2]) > 238) continue;
    const x = i % side, y = Math.floor(i / side);
    left = Math.min(left, x);
    top = Math.min(top, y);
    right = Math.max(right, x);
    bottom = Math.max(bottom, y);
  }
  const width = right - left + 1, height = bottom - top + 1;
  if (width < 4 || height < 4) return null;
  const bins = new Float32Array(16 * 10);
  let total = 0;
  for (let y = top; y <= bottom; y++) {
    for (let x = left; x <= right; x++) {
      const i = (y * side + x) * 4;
      const r = pixels[i], g = pixels[i + 1], b = pixels[i + 2];
      const max = Math.max(r, g, b), range = max - Math.min(r, g, b);
      const hue = range === 0 ? 0 : max === r ? (g - b) / range :
        max === g ? 2 + (b - r) / range : 4 + (r - g) / range;
      const colour = max < 48 || range < 28 ? 12 + Math.floor(max / 64) :
        Math.round((hue + 6) * 2) % 12;
      const col = Math.floor(3 * (x - left) / width);
      const row = Math.floor(3 * (y - top) / height);
      const weight = (col === 1 ? 2 : 1) * (row === 1 ? 2 : 1);
      bins[colour] += weight;
      bins[(1 + row * 3 + col) * 16 + colour] += weight;
      total += 2 * weight;
    }
  }
  return bins.map(value => value / total);
}

export function previewFeatures(image: HTMLImageElement) {
  const canvas = document.createElement('canvas');
  canvas.width = canvas.height = 80;
  const context = canvas.getContext('2d');
  if (!context) return null;
  context.drawImage(image, 0, 0, 80, 80);
  return describePackaging(context.getImageData(0, 0, 80, 80).data, 80);
}

export function similarity(first?: Float32Array, second?: Float32Array) {
  if (!first || !second) return -1;
  return first.reduce((sum, value, index) => sum + Math.min(value, second[index]), 0);
}

function quantities(text: string) {
  const matches = text.matchAll(/(?:^|[^\d.])(\d+(?:\.\d+)?)\s*(kg|gms?|grms?|grams?|g|ml|litres?|l)\b/gi);
  return Array.from(matches, ([, value, unit]) => {
    const u = unit.toLowerCase();
    const volume = u === 'ml' || u.startsWith('l');
    const scale = u === 'kg' || u.startsWith('l') ? 1000 : 1;
    return String(Number(value) * scale) + (volume ? 'ml' : 'g');
  });
}

export function sizeConflict(registered: string | null, title: string) {
  const [expected] = quantities(registered ?? '');
  return !!expected && quantities(title).some(size => size !== expected);
}
