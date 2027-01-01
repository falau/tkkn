// Run the exact WebAssembly bytes shipped in the offline page.
import { readFileSync } from 'node:fs';
import assert from 'node:assert/strict';

const page = readFileSync(process.argv[2] ?? 'web/dist/index.html', 'utf8');
const encoded = page.match(/const binary = '([\w+/=]+)'/)[1];
const { instance } = await WebAssembly.instantiate(Buffer.from(encoded, 'base64'));
const game = instance.exports;
const pixels = new Uint32Array(game.memory.buffer, game.screen(), 320 * 240);
const tap = key => { game.input(key, 1); game.input(key, 0); };
const frame = ms => { game.tick(ms); return game.status(); };
function checksum() {
    const field = new Uint8Array(game.memory.buffer, game.field(), pixels.length);
    return field.reduce((sum, byte) => (Math.imul(sum, 31) + byte) >>> 0, 0);
}

game.init(12345);
assert.equal(game.status(), 0);
assert.ok(pixels.some(p => p === 0xffffff), 'title should contain white text');
tap(13);
game.input(39, 1);
assert.equal(frame(0), 1);
assert.equal(checksum(), 0xed54526c);
for (let i=0; i<29; i++) frame(16);
game.input(39, 0);
frame(16);
assert.equal(checksum(), 0xcf8f706e);
tap(32);
assert.equal(frame(500), 4);
assert.ok(pixels.slice(110*320,130*320).includes(0xffffff), 'pause text');
tap(13);
for (let i=0; i<10000 && game.status()===1; i++) frame(16);
assert.equal(game.status(), 2);
tap(13);
assert.equal(game.status(), 3);
tap(13);
assert.equal(game.status(), 0);
for (const [command, count] of [['chicken',30],['hequil',100],['butterfly',200],['reset',50]]) {
    for (const char of command.toUpperCase()) tap(char.charCodeAt(0));
    assert.equal(game.difficulty(), count);
}


// Compare the composited text with the original 16-pixel strip boundaries.
// These offsets are relative to the game's bitmap at 0x410000.
const memory = new DataView(game.memory.buffer);
function set(address, value) {
    memory.setUint32(game.field() + address - 0x410000, value, true);
}
tap(13);
const strip = process.argv[3] && readFileSync(process.argv[3]);
const warnings = [[112,96],[32,80],[32,80],[32,80],[32,80],[208,48],[256,48],[0,112],[400,32],[304,96]];
for (const [i, [source, width]] of warnings.entries()) {
    set(0x40a4f4, i+1);
    set(0x40a4d0, 100);
    set(0x40a4dc, i+1);
    frame(16);
    const left = 32 + 8*(i+1);
    for (const [start, length, offset] of [[0,left,432],[320-width,width,source]]) {
        let white = 0;
        for (let y=0; y<16; y++) {
            for (let x=start; x<start+length; x++) {
                const color = pixels[y*320+x];
                if (color === 0xffffff) white++;
                // The game combines text and the colored playfield using bitwise OR.
                if (strip && !memory.getUint8(game.field() + (239-y)*320+x)) {
                    const expected = strip.readUInt32LE((y*544 + offset + x-start)*4);
                    assert.equal(color & 0xffffff, expected & 0xffffff);
                }
            }
        }
        assert.ok(white>10, 'missing banner at '+start+' for attack '+(i+1));
    }
}
console.log('WebAssembly passed original frames, input, results, difficulty and overlay checks.');
