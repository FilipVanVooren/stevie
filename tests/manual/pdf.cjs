'use strict';
// Build docs/user-manual.pdf from docs/user-manual.md.
//
//   node tests/manual/pdf.cjs [output.pdf]
//
// The pipeline is markdown -> HTML -> headless Chrome's print-to-pdf, because
// the repo has no pandoc and Chrome renders the manual's SVG-free PNG
// screenshots, tables and anchor list faithfully with selectable text.
//
// The markdown converter below covers exactly the subset docs/user-manual.md
// uses — headings (#..###), pipe tables, fenced code blocks, - lists and
// 1. lists (with indented continuation lines), --- rules, paragraphs, and the
// inline **bold**, *italic*, `code`, [text](url) and ![alt](src) forms. Keep
// the manual inside that subset; anything else renders as plain text.
//
// Chrome: set CHROME_BIN to override discovery (macOS app path first, then
// google-chrome / chromium on PATH).

const fs = require('node:fs');
const path = require('node:path');
const os = require('node:os');
const {spawnSync} = require('node:child_process');

const ROOT = path.resolve(__dirname, '..', '..');
const MANUAL = path.join(ROOT, 'docs', 'user-manual.md');
const OUT = path.resolve(process.argv[2] || path.join(ROOT, 'docs', 'user-manual.pdf'));

// ---- markdown subset --------------------------------------------------------

function esc(s) {
    return s.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;');
}

/** GitHub's anchor slug — must match tests/manual/check.cjs. */
function slug(text) {
    return text.toLowerCase().replace(/[^\w\s-]/g, '').trim().replace(/\s+/g, '-');
}

function inline(s) {
    // Protect code spans first so their content survives bold/italic passes.
    const codes = [];
    s = s.replace(/`([^`]+)`/g, (_, code) => {
        codes.push(code);
        return `\u0000${codes.length - 1}\u0000`;
    });
    s = esc(s);
    // Images before links (![..](..) contains [..](..)).
    s = s.replace(/!\[([^\]]*)\]\(([^)\s]+)\)/g,
        (_, alt, src) => `<img src="${src}" alt="${alt}">`);
    s = s.replace(/\[([^\]]*)\]\(([^)\s]+)\)/g,
        (_, text, href) => `<a href="${href}">${text}</a>`);
    s = s.replace(/\*\*([^*]+)\*\*/g, '<strong>$1</strong>');
    s = s.replace(/\*([^*]+)\*/g, '<em>$1</em>');
    s = s.replace(/\u0000(\d+)\u0000/g, (_, i) => `<code>${esc(codes[Number(i)])}</code>`);
    return s;
}

function renderBlocks(chunk) {
    // Render an indented continuation chunk (list-item body): images become
    // their own paragraph, everything else joins into paragraphs.
    const out = [];
    let para = [];
    const flushPara = () => {
        if (para.length) { out.push(`<p>${para.join(' ')}</p>`); para = []; }
    };
    for (const line of chunk) {
        const img = /^!\[([^\]]*)\]\(([^)\s]+)\)$/.exec(line.trim());
        if (img) {
            flushPara();
            out.push(`<p><img src="${img[2]}" alt="${img[1]}"></p>`);
        } else if (line.trim() === '') {
            flushPara();
        } else {
            para.push(inline(line.trim()));
        }
    }
    flushPara();
    return out.join('\n');
}

function mdToHtml(md) {
    const lines = md.split('\n');
    const out = [];
    let i = 0;
    while (i < lines.length) {
        const line = lines[i];

        if (/^\s*```/.test(line)) {                       // fenced code
            const buf = [];
            i++;
            while (i < lines.length && !/^\s*```/.test(lines[i])) { buf.push(lines[i]); i++; }
            i++;                                          // closing fence
            out.push(`<pre><code>${esc(buf.join('\n'))}</code></pre>`);
            continue;
        }
        const h = /^(#{1,6})\s+(.*)$/.exec(line);
        if (h) {                                          // heading
            const level = h[1].length;
            const text = h[2].trim();
            out.push(`<h${level} id="${slug(text)}">${inline(text)}</h${level}>`);
            i++;
            continue;
        }
        if (/^---\s*$/.test(line)) {                      // rule
            out.push('<hr>');
            i++;
            continue;
        }
        if (line.trimStart().startsWith('|') && i + 1 < lines.length
            && /^\|[\s:|-]+\|$/.test(lines[i + 1].trim())) {   // table
            const rows = [];
            const header = line.trim();
            i += 2;                                       // skip header + separator
            while (i < lines.length && lines[i].trimStart().startsWith('|')) {
                rows.push(lines[i].trim());
                i++;
            }
            const cells = (row) => row.replace(/^\||\|$/g, '').split('|').map((c) => c.trim());
            let html = '<table>\n<thead>\n<tr>';
            for (const c of cells(header)) html += `<th>${inline(c)}</th>`;
            html += '</tr>\n</thead>\n<tbody>\n';
            for (const row of rows) {
                html += '<tr>';
                for (const c of cells(row)) html += `<td>${inline(c)}</td>`;
                html += '</tr>\n';
            }
            html += '</tbody>\n</table>';
            out.push(html);
            continue;
        }
        if (/^(\s*)([-]|\d+\.)\s+/.test(line)) {          // list — indents preserved, nested below
            const items = [];
            while (i < lines.length) {
                // A blank line between two items does not end the list.
                if (lines[i].trim() === '' && /^\s*(?:-|\d+\.)\s+/.test(lines[i + 1] || '')) { i++; continue; }
                const item = /^(\s*)(?:-|\d+\.)\s+(.*)$/.exec(lines[i]);
                if (!item) break;
                i++;
                // Indented continuation lines (and blanks before them) belong
                // to this item — the numbered block-marking steps use this.
                const cont = [];
                while (i < lines.length) {
                    const next = lines[i];
                    // A nested or sibling item belongs to the outer loop, not
                    // to this item's continuation (the Contents indent is a
                    // sub-list, §9's indented prose is a continuation).
                    if (/^\s*(?:-|\d+\.)\s+/.test(next)) break;
                    if (/^\s{2,}\S/.test(next)) { cont.push(next.replace(/^\s{2,}/, '')); i++; }
                    else if (next.trim() === '' && /^\s{2,}\S/.test(lines[i + 1] || '')) {
                        cont.push(''); i++;
                    } else break;
                }
                items.push({indent: item[1].length, ordered: /^\s*\d+\./.test(item[0]), text: item[2], cont});
            }
            const renderList = (list) => {
                const tag = list[0].ordered ? 'ol' : 'ul';
                let html = `<${tag}>\n`;
                let idx = 0;
                while (idx < list.length) {
                    const it = list[idx];
                    // The item's own line plus any leading prose continuation
                    // form one paragraph; images and later lines follow as blocks.
                    let cut = it.cont.findIndex((l) => l.trim() === '' || /^!\[/.test(l.trim()));
                    if (cut < 0) cut = it.cont.length;
                    const prose = it.cont.slice(0, cut).join(' ');
                    const rest = it.cont.slice(cut);
                    html += `<li><p>${inline(it.text + (prose ? ' ' + prose : ''))}</p>`;
                    if (rest.length) html += '\n' + renderBlocks(rest);
                    const children = [];
                    while (idx + 1 < list.length && list[idx + 1].indent > it.indent) {
                        children.push(list[++idx]);
                    }
                    if (children.length) html += '\n' + renderList(children);
                    html += '</li>\n';
                    idx++;
                }
                return html + `</${tag}>`;
            };
            out.push(renderList(items));
            continue;
        }
        if (line.trim() === '') { i++; continue; }
        // Paragraph: join until a blank or a structural line.
        const para = [line];
        i++;
        while (i < lines.length && lines[i].trim() !== ''
               && !/^(#{1,6}\s|```|---\s*$|\s*(?:-|\d+\.)\s|\|)/.test(lines[i])) {
            para.push(lines[i]);
            i++;
        }
        out.push(`<p>${para.map((l) => inline(l.trim())).join(' ')}</p>`);
    }
    return out.join('\n');
}

// ---- print stylesheet ---------------------------------------------------------

const CSS = `
@page { size: A4; margin: 17mm 16mm 19mm; }
html { -webkit-print-color-adjust: exact; }
body {
  font-family: "Helvetica Neue", Helvetica, Arial, sans-serif;
  font-size: 9.5pt; line-height: 1.45; color: #111;
  max-width: 100%; margin: 0;
}
h1 { font-size: 21pt; margin: 0 0 2pt; letter-spacing: -0.3pt; }
h1 + p { color: #444; margin-top: 0; }
h2 {
  font-size: 14pt; margin: 18pt 0 6pt; padding-bottom: 2pt;
  border-bottom: 1.5pt solid #333; page-break-after: avoid;
}
h3 { font-size: 11pt; margin: 12pt 0 4pt; page-break-after: avoid; }
p { margin: 5pt 0; }
ul, ol { margin: 5pt 0 5pt 0; padding-left: 16pt; }
li { margin: 2pt 0; }
code {
  font-family: Menlo, Consolas, "DejaVu Sans Mono", monospace;
  font-size: 8.6pt; background: #f2f2f2; padding: 0 2pt; border-radius: 2pt;
}
pre {
  background: #f6f6f6; border: 0.5pt solid #ddd; border-radius: 3pt;
  padding: 6pt 8pt; page-break-inside: avoid;
}
pre code { background: none; padding: 0; font-size: 8.4pt; }
table {
  border-collapse: collapse; width: 100%; margin: 6pt 0;
  font-size: 8.8pt; page-break-inside: avoid;
}
th, td { border: 0.5pt solid #999; padding: 2.5pt 5pt; text-align: left; vertical-align: top; }
th { background: #ececec; }
tr { page-break-inside: avoid; }
img { max-width: 100%; border: 0.5pt solid #bbb; margin: 4pt 0; page-break-inside: avoid; }
hr { border: none; border-top: 0.5pt solid #999; margin: 14pt 0; }
a { color: #111; text-decoration: none; }
`;

// ---- chrome --------------------------------------------------------------------

/** The full print document: head, stylesheet, base href for the images. */
function renderDocument(md, titleArg) {
    const title = titleArg || (/^#\s+(.+)$/m.exec(md) || [, 'Manual'])[1].trim();
    const docUrl = new URL(`file://${path.dirname(MANUAL)}/`).href;
    return `<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<title>${esc(title)}</title>
<base href="${docUrl}">
<style>${CSS}</style>
</head>
<body>
${mdToHtml(md)}
</body>
</html>
`;
}

function findChrome() {
    if (process.env.CHROME_BIN) return process.env.CHROME_BIN;
    const candidates = [
        '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome',
        '/Applications/Chromium.app/Contents/MacOS/Chromium',
        'google-chrome', 'google-chrome-stable', 'chromium', 'chromium-browser'
    ];
    for (const c of candidates) {
        if (c.startsWith('/')) { if (fs.existsSync(c)) return c; }
        else {
            const r = spawnSync('which', [c], {encoding: 'utf8'});
            if (r.status === 0 && r.stdout.trim()) return r.stdout.trim();
        }
    }
    throw new Error('No Chrome/Chromium found; set CHROME_BIN');
}

function main() {
    const md = fs.readFileSync(MANUAL, 'utf8');
    if (process.argv[2] === '--html') {          // debug: dump the HTML instead
        process.stdout.write(renderDocument(md));
        return;
    }
    const title = (/^#\s+(.+)$/m.exec(md) || [, 'Manual'])[1].trim();
    const html = renderDocument(md, title);
    const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), 'stevie-manual-'));
    const htmlFile = path.join(tmpDir, 'user-manual.html');
    fs.writeFileSync(htmlFile, html);

    const chrome = findChrome();
    const args = [
        '--headless=new', '--disable-gpu', '--no-sandbox',
        '--allow-file-access-from-files',
        '--virtual-time-budget=20000',
        '--no-pdf-header-footer',
        `--print-to-pdf=${OUT}`,
        `file://${htmlFile}`
    ];
    const r = spawnSync(chrome, args, {encoding: 'utf8', timeout: 120000});
    fs.rmSync(tmpDir, {recursive: true, force: true});
    if (r.status !== 0) {
        console.error('Chrome failed:', r.status, (r.stderr || '').slice(-800));
        process.exit(1);
    }
    const pdf = fs.readFileSync(OUT);
    if (pdf.subarray(0, 5).toString() !== '%PDF-') {
        console.error('Output is not a PDF:', OUT);
        process.exit(1);
    }
    console.log(`Wrote ${OUT} (${(pdf.length / 1024).toFixed(0)} KB) via ${path.basename(chrome)}`);
}

main();