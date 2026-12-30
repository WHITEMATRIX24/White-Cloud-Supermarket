import { expect, test } from 'bun:test';
import { describePackaging, similarity, sizeConflict } from './packaging-match';

function sample(top, bottom, margin) {
  const side = 24;
  const pixels = new Uint8ClampedArray(side * side * 4).fill(255);
  for (let y = margin; y < side - margin; y++) {
    for (let x = margin; x < side - margin; x++) {
      pixels.set(y < side / 2 ? top : bottom, 4 * (y * side + x));
    }
  }
  return describePackaging(pixels, side);
}

test('matching packaging outranks reversed bands despite padding and lighting', () => {
  const red = [230, 20, 20];
  const blue = [20, 20, 230];
  const receiving = sample(red, blue, 3);
  const match = sample([180, 20, 20], blue, 6);
  expect(similarity(receiving, match)).toBeGreaterThan(similarity(receiving, sample(blue, red, 3)));
});

test('empty photos remain unranked', () => {
  expect(similarity(describePackaging(new Uint8ClampedArray(256).fill(255), 8), undefined)).toBe(-1);
});

test('flag conflicting sizes, allow unit conversion and leave unknowns for review', () => {
  expect(sizeConflict('15.0000 g', 'KENT Glue Stick 35 Grm')).toBe(true);
  expect(sizeConflict('15 g', 'Glue Stick 9gms - Pack of 30')).toBe(true);
  expect(sizeConflict('15 g', 'KS-152 15 grams')).toBe(false);
  expect(sizeConflict('1 kg', '1000 g')).toBe(false);
  expect(sizeConflict('0.5 L', '500ml')).toBe(false);
  expect(sizeConflict('15 g', '15 ml')).toBe(true);
  expect(sizeConflict('15 g', 'KENT KS-152')).toBe(false);
});
