'use strict';
// Peek and poke CPU-visible memory through the emulator's own address decoder,
// so SAMS mapping, cartridge banking and scratch pad all behave as the CPU sees
// them. Also exposes the raw SAMS page array for white-box checks.

function mem(machine) {
    return machine.memory();
}

/** 16-bit word at a CPU address (respects SAMS pages and banked cartridges). */
function peek16(machine, addr) {
    return mem(machine).readWord(addr & 0xffff, machine.console.getCPU());
}

/** 8-bit byte at a CPU address. */
function peek8(machine, addr) {
    return mem(machine).getByte(addr & 0xffff);
}

function poke16(machine, addr, value) {
    mem(machine).writeWord(addr & 0xffff, value & 0xffff, machine.console.getCPU());
    return machine;
}

// js99er only exposes word writes, so a byte poke is a read-modify-write of the
// enclosing word. That is fine for RAM, SAMS and the scratch pad; it would not
// be right for write-only device registers (use poke16 for those).
function poke8(machine, addr, value) {
    const cpu = machine.console.getCPU();
    const even = addr & 0xfffe;
    const word = mem(machine).readWord(even, cpu);
    const byte = value & 0xff;
    const next = (addr & 1) ? (word & 0xff00) | byte : (word & 0x00ff) | (byte << 8);
    mem(machine).writeWord(even, next, cpu);
    return machine;
}

/** Read `length` bytes of CPU memory. */
function read(machine, addr, length) {
    const out = new Uint8Array(length);
    for (let i = 0; i < length; i++) out[i] = peek8(machine, addr + i);
    return out;
}

/** ASCII text from CPU memory, stopped at NUL or `length`. */
function readText(machine, addr, length, terminator = 0x00) {
    let text = '';
    for (let i = 0; i < length; i++) {
        const byte = peek8(machine, addr + i);
        if (byte === terminator) break;
        text += String.fromCharCode(byte);
    }
    return text;
}

/**
 * 8-bit byte of VDP RAM.
 *
 * Stevie keeps the PAB it hands to the DSR in VDP memory, so a case that wants
 * the status byte the DSR actually wrote reads it here rather than trusting the
 * copy Stevie prints.
 */
function peekVdp8(machine, addr) {
    const ram = machine.vdp().getRAM();
    return ram[addr & (ram.length - 1)];
}

/** The SAMS card's raw 1 MB (or 4/16 MB) page array, or null without SAMS. */
function samsRam(machine) {
    const card = machine.console.getCardById('SAMS');
    return card ? card.ram : null;
}

/** Raw SAMS page contents: page numbers are 4 KB pages (page 0 = >2000 boot). */
function readSamsPage(machine, page, offset = 0, length = 4096) {
    const ram = samsRam(machine);
    if (!ram) throw new Error('No SAMS card in this machine');
    return ram.subarray((page << 12) + offset, (page << 12) + offset + length);
}

/** Which physical page is currently mapped to a CPU 4 KB block (>2000..>FFFF). */
function samsMapping(machine) {
    const card = machine.console.getCardById('SAMS');
    return card ? Array.from(card.map ?? []) : [];
}

module.exports = {peek8, peek16, poke8, poke16, read, readText, peekVdp8,
                  samsRam, readSamsPage, samsMapping};
