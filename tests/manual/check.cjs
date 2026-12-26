'use strict';
// Coherence checks for docs/user-manual.md — the mechanical half of the
// manual-review procedure in .agents/skills/user-manual/SKILL.md.
//
//   node tests/manual/check.cjs
//
// What it verifies (all against the working tree):
//   1. Every in-page link [..](#slug) resolves to a heading slug (GitHub
//      slug rules: lowercase, drop punctuation, spaces to hyphens).
//   2. Every section cross-reference (§N or §N.M) names a section that
//      exists among the numbered headings.
//   3. Every referenced image exists under docs/.
//   4. The version stamp is consistent: the two "describes version" mentions
//      in the manual and the cartridge-name example all agree, and all equal
//      the README's version line.
//   5. No exact duplicate rows inside any markdown table (the settings table
//      shipped a doubled FAVORITES row once already).
//   6. Every cfg.key.* defined in src/modules/data.cfg.asm appears in the
//      manual (as `KEY`), so a new setting cannot slip in undocumented.
//
// It cannot check meaning — whether a key really does what the manual says,
// or whether a screenshot matches its caption — those stay manual steps.

const fs = require('node:fs');
const path = require('node:path');

const ROOT = path.resolve(__dirname, '..', '..');
const MANUAL = path.join(ROOT, 'docs', 'user-manual.md');
const README = path.join(ROOT, 'README.md');
const CFG = path.join(ROOT, 'src', 'modules', 'data.cfg.asm');

/** GitHub's anchor slug for a heading text. */
function slug(text) {
    return text.toLowerCase()
               .replace(/[^\w\s-]/g, '')
               .trim()
               .replace(/\s+/g, '-');
}

const problems = [];
const notes = [];
function fail(check, detail) { problems.push(`[${check}] ${detail}`); }

const md = fs.readFileSync(MANUAL, 'utf8');
const lines = md.split('\n');

// ---- collect headings ----------------------------------------------------
const headings = [];           // {level, text, slug, num}
lines.forEach((line, i) => {
    const m = /^(#{1,6})\s+(.*)$/.exec(line);
    if (!m) return;
    const text = m[2].trim();
    const num = /^(\d+(?:\.\d+)?)[.\s]/.exec(text);
    headings.push({level: m[1].length, text, slug: slug(text), num: num ? num[1] : null, line: i + 1});
});
const slugSet = new Set(headings.map((h) => h.slug));
const numSet = new Set(headings.filter((h) => h.num).map((h) => h.num));

// ---- 1. in-page links -----------------------------------------------------
for (const m of md.matchAll(/\[[^\]]*\]\(#([^)\s]+)\)/g)) {
    if (!slugSet.has(m[1])) fail('link', `[#${m[1]}] does not match any heading slug`);
}

// ---- 2. section cross-references ------------------------------------------
for (const m of md.matchAll(/§(\d+(?:\.\d+)?)(?![\d.])/g)) {
    if (!numSet.has(m[1])) fail('ref', `§${m[1]} names no section (numbered headings: ${[...numSet].join(', ')})`);
}

// ---- 3. images -------------------------------------------------------------
const docDir = path.dirname(MANUAL);
const images = [...md.matchAll(/!\[[^\]]*\]\(([^)\s]+)\)/g)].map((m) => m[1]);
for (const src of images) {
    if (!fs.existsSync(path.join(docDir, src))) fail('image', `${src} does not exist`);
}
notes.push(`${images.length} image references, all present: ${[...new Set(images)].length} distinct files`);

// ---- 4. version stamp ------------------------------------------------------
const readme = fs.readFileSync(README, 'utf8');
const rv = /^Version\s+([0-9.]+)/m.exec(readme);
if (!rv) fail('version', 'README has no "Version x.y.z" line');
else {
    const want = rv[1];
    const stamps = [...md.matchAll(/describes version\s+\*{0,2}([0-9]+(?:\.[0-9]+)*)\*{0,2}/g)].map((m) => m[1]);
    const carts = [...md.matchAll(/STEVIE\s+([0-9]+(?:\.[0-9]+)*)-\d+/g)].map((m) => m[1]);
    if (stamps.length < 2) fail('version', `expected at least two "describes version" mentions (intro + closing), found ${stamps.length}`);
    for (const s of [...stamps, ...carts]) {
        if (s !== want) fail('version', `manual says ${s}, README says ${want}`);
    }
    notes.push(`version stamp consistent at ${want} (manual ×${stamps.length}, cart example ×${carts.length}, README)`);
}

// ---- 5. duplicate table rows ------------------------------------------------
{
    let table = [];
    const flush = () => {
        const seen = new Map();
        for (const row of table) {
            if (/^\|[\s:|-]+\|$/.test(row)) continue;          // separator
            if (seen.has(row)) fail('table', `duplicate row in table starting near line ${seen.get(row)}: ${row.slice(0, 70)}`);
            else seen.set(row, table.indexOf(row) + 1);
        }
        table = [];
    };
    lines.forEach((line, i) => {
        if (line.trimStart().startsWith('|')) {
            if (table.length === 0) notes.push(`table at line ${i + 1}: ${line.slice(0, 60)}...`);
            table.push(line.trim());
        } else if (table.length) { flush(); }
    });
    flush();
}

// ---- 6. settings keys --------------------------------------------------------
{
    const cfg = fs.readFileSync(CFG, 'utf8');
    const keys = [...new Set([...cfg.matchAll(/cfg\.key\.[a-z]+\s+stri\s+'([A-Z]+)'/g)].map((m) => m[1]))];
    for (const key of keys) {
        if (!md.includes('`' + key + '`')) fail('settings', `cfg key ${key} is not documented in the manual`);
    }
    notes.push(`${keys.length} cfg keys in data.cfg.asm, all documented`);
}

// ---- report -------------------------------------------------------------------
console.log('Manual coherence check:', MANUAL);
for (const n of notes) console.log('  note:', n);
if (problems.length) {
    console.log(`\n${problems.length} problem(s):`);
    for (const p of problems) console.log('  FAIL', p);
    process.exit(1);
}
console.log('\nOK — links, refs, images, version, tables and settings keys are coherent.');