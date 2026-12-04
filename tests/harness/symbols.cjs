'use strict';
// Look up labels in the listing files the assembler produced (build/list).
//
// Tests assert on CPU addresses, because that is what a peek can read. Those
// addresses are copied from src/modules/equ.asm into harness/stevie.cjs, and a
// rename or a moved struct silently turns an assertion into a lie. A guard test
// therefore compares the copied addresses with what xas99 reported for the same
// label, which ties the harness to the image that is actually under test.

const fs = require('node:fs');
const path = require('node:path');

const LIST_DIR = path.resolve(__dirname, '..', '..', 'build', 'list');

// A symbol line in a .lst file looks like
//     tv.show.linelen..... >a23e :
// i.e. the label, dots up to a fixed column, then ">address". Labels are also
// emitted for every bank that references them, always with the same address.
const SYMBOL = /^\s+(\S+?)\.*\s+>([0-9a-f]{4})\s*:/;

let cache = null;

/** @returns {Map<string, {address: number, addresses: number[], files: string[]}>} */
function symbols() {
    if (cache) return cache;
    if (!fs.existsSync(LIST_DIR)) {
        throw new Error(`${LIST_DIR} is missing. Build the cartridge first (build/build.sh).`);
    }
    const found = new Map();
    for (const file of fs.readdirSync(LIST_DIR).sort()) {
        if (!file.endsWith('.lst')) continue;
        const text = fs.readFileSync(path.join(LIST_DIR, file), 'latin1');
        for (const line of text.split('\n')) {
            const match = SYMBOL.exec(line);
            if (!match) continue;
            const [, name, hex] = match;
            const address = parseInt(hex, 16);
            let entry = found.get(name);
            if (!entry) {
                entry = {address, addresses: [address], files: [file]};
                found.set(name, entry);
            } else if (!entry.addresses.includes(address)) {
                entry.addresses.push(address);
            }
        }
    }
    cache = found;
    return found;
}

/** Address of a label, or null when the listings do not define it. */
function symbolAddress(name) {
    const entry = symbols().get(name);
    if (!entry) return null;
    if (entry.addresses.length > 1) {
        throw new Error(`${name} is defined at more than one address (${
            entry.addresses.map((a) => '>' + a.toString(16)).join(', ')})`);
    }
    return entry.address;
}

module.exports = {symbols, symbolAddress, LIST_DIR};
