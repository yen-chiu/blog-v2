// Enforce a ratchet against explicitly reviewed pre-existing SCSS lint debt.
// Never suppress syntax errors, invalid configurations, or new diagnostics.
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const root = fileURLToPath(new URL('../', import.meta.url));
const baseline = JSON.parse(fs.readFileSync(new URL('./stylelint-baseline.json', import.meta.url), 'utf8'));
const reportPath = process.argv[2];
if (!reportPath) throw new Error('Usage: node tools/check-stylelint-baseline.mjs <stylelint-json-report>');
const report = JSON.parse(fs.readFileSync(reportPath, 'utf8'));
if (!Array.isArray(report) || report.length === 0) throw new Error('Missing Stylelint results');

const key = (file, rule, message) => JSON.stringify([file, rule, message]);
const allowed = new Map();
for (const entry of baseline.diagnostics) {
  const k = key(entry.file, entry.rule, entry.text);
  if (allowed.has(k) || !Number.isInteger(entry.count) || entry.count < 1) throw new Error('Invalid baseline entry');
  allowed.set(k, entry.count);
}

let known = 0;
let fresh = 0;
for (const result of report) {
  if (!result.source || !Array.isArray(result.warnings)) throw new Error('Invalid Stylelint result');
  if (result.invalidOptionWarnings?.length || result.parseErrors?.length) {
    console.error('Invalid configuration or parse error:', result.source, result.invalidOptionWarnings, result.parseErrors);
    fresh++;
  }
  const file = path.relative(root, result.source).split(path.sep).join('/');
  if (!file.startsWith('_sass/') || !file.endsWith('.scss')) throw new Error('Unexpected source: ' + file);
  for (const warning of result.warnings) {
    const k = key(file, warning.rule, warning.text);
    const remaining = allowed.get(k) || 0;
    if (!warning.rule || /^(CssSyntaxError|parseError)$/i.test(warning.rule) || /Unknown rule|Invalid option/i.test(warning.text)) {
      fresh++;
      console.error('CONFIG/SYNTAX', file, warning.line, warning.text);
    } else if (remaining > 0) {
      allowed.set(k, remaining - 1);
      known++;
    } else {
      fresh++;
      console.error('NEW', file, warning.line, warning.text);
    }
  }
}
const resolved = [...allowed.values()].reduce((a,b)=>a+b,0);
console.log('Stylelint baseline: ' + known + ' existing, ' + fresh + ' new/config/syntax, ' + resolved + ' resolved.');
if (fresh > 0) process.exitCode = 1;
