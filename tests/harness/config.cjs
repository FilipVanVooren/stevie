'use strict';
// Resolve the locations and defaults the harness needs.
//
//   STEVIE_ROOT  this repository (…/stevie)
//   JS99ER_HOME  a checkout of https://github.com/Rasmus-M/js99er-angular with
//                its dependencies installed (npm install). Defaults to the
//                sibling checkout ../../js99er of this repository's parent.

const fs = require('node:fs');
const path = require('node:path');

const ROOT = path.resolve(__dirname, '..', '..'); // …/stevie

function js99erHome() {
    const dir = process.env.JS99ER_HOME
        ? path.resolve(process.env.JS99ER_HOME)
        : path.resolve(ROOT, '..', '..', 'js99er');
    const probe = path.join(dir, 'src', 'app', 'emulator', 'classes', 'ti994a.ts');
    if (!fs.existsSync(probe)) {
        throw new Error(
            `js99er checkout not found (looked for ${probe}).\n` +
            'Clone and install it, then point JS99ER_HOME at it:\n' +
            '  git clone https://github.com/Rasmus-M/js99er-angular.git ../js99er\n' +
            '  (cd ../js99er && npm install --legacy-peer-deps)');
    }
    if (!fs.existsSync(path.join(dir, 'node_modules', 'ts-node'))) {
        throw new Error(
            `js99er dependencies are not installed in ${dir}.\n` +
            'Run: (cd ' + dir + ' && npm install --legacy-peer-deps)');
    }
    return dir;
}

// VDP mode -> cartridge image produced by build/build.sh, and the hardware
// that can show that mode (see the comments in build/buildrpk.sh).
const MODES = {
    '2480': {image: 'stevie24_8.bin', vdp: 'F18A', rows: 24},
    '3080': {image: 'stevie30_8.bin', vdp: 'F18A', rows: 30},
    '4880': {image: 'stevie48_8.bin', vdp: 'PICO9918', rows: 48},
    '6080': {image: 'stevie60_8.bin', vdp: 'F18A', rows: 60}
};

const DEFAULT_MODE = process.env.STEVIE_TEST_MODE || '3080';

function modeInfo(mode = DEFAULT_MODE) {
    const info = MODES[mode];
    if (!info) {
        throw new Error(`Unknown VDP mode ${mode} (choose one of ${Object.keys(MODES).join(', ')})`);
    }
    return info;
}

function imagePath(mode = DEFAULT_MODE) {
    const file = path.join(ROOT, 'build', 'bin', modeInfo(mode).image);
    if (!fs.existsSync(file)) {
        throw new Error(`Cartridge image ${file} is missing. Build it with: build/build.sh ${mode}`);
    }
    return file;
}

module.exports = {ROOT, js99erHome, MODES, DEFAULT_MODE, modeInfo, imagePath};
