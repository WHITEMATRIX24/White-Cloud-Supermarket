import assert from 'node:assert/strict';
import { readdirSync, readFileSync } from 'node:fs';
import { join } from 'node:path';
import { statusTone } from '../src/features/operations/components/status-badge';

const issues: string[] = [];
let scanned = 0;
const patterns = [
  /\b(?:Loading|Saving|Submitting|Recording|Checking|Refreshing|Uploading|Processing|Sending|Creating|Updating|Publishing|Approving|Rejecting|Preparing)(?: [a-zA-Z ]{1,55})?\?(?=['"<])/i,
  /\?\?\s*['"]\?['"]/,
  /\.join\(['"] \? ['"]\)/,
  /\uFFFD|\u00C2[\u00A0-\u00BF]|\u00E2\u20AC|\u00C3\u2014/
];
function walk(dir: string) {
  for (const entry of readdirSync(dir, { withFileTypes: true })) {
    const file = join(dir, entry.name);
    if (entry.isDirectory()) walk(file);
    else if (/\.tsx?$/.test(file)) {
      scanned++;
      readFileSync(file, 'utf8').split(/\r?\n/).forEach((line, index) => {
        if (patterns.some((pattern) => pattern.test(line))) issues.push(file + ':' + (index + 1) + ' ' + line.trim());
      });
    }
  }
}
walk('src/features/operations');
assert(scanned > 30, 'Expected to scan the operational source files');
assert.equal(statusTone('APPROVED'), 'success');
assert.equal(statusTone('PENDING'), 'warning');
assert.equal(statusTone('REJECTED'), 'destructive');
assert.equal(statusTone('PICKING'), 'info');
assert.equal(statusTone('UNKNOWN'), 'neutral');
assert.equal(issues.length, 0, issues.join('\n'));
console.log('PASS: targeted UI copy scan across ' + scanned + ' files; status colors and unknown-state fallback.');
