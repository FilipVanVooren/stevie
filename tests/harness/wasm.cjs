'use strict';
// Load js99er's WebAssembly scanline renderers outside a browser.
//
// The VDP classes keep VDP RAM, the palette and the canvas pixel buffer in one
// imported WebAssembly.Memory, so the harness must hand them a WasmService
// shaped object over the very same buffer (see src/app/services/wasm.service.ts
// for the browser original).

const fs = require('node:fs');
const path = require('node:path');

const PAGES = 21; // must match WasmService in js99er

let cached = null;

function loadWasmService(js99er) {
    if (cached) return cached;

    const file = path.join(js99er, 'src', 'assets', 'wasm', 'index.wasm');
    if (!fs.existsSync(file)) {
        throw new Error(`js99er VDP wasm missing: ${file}`);
    }
    const memory = new WebAssembly.Memory({initial: PAGES, maximum: PAGES});
    const module = new WebAssembly.Module(fs.readFileSync(file));
    const instance = new WebAssembly.Instance(module, {
        env: {
            memory,
            abort: (message, fileName, line, column) => {
                throw new Error(`VDP wasm abort at ${fileName}:${line}:${column} (msg ptr ${message})`);
            }
        }
    });

    cached = {
        getExports: () => instance.exports,
        getMemoryBuffer: () => memory.buffer,
        memory
    };
    return cached;
}

module.exports = {loadWasmService};
