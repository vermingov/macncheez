// SPDX-License-Identifier: GPL-3.0-or-later
// Deterministic clock tests complement the translated browser pixel test.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');

let frame, refresh, visibility, next = 0;
const native = new Map(), animations = [];
const document = {
    hidden: false,
    timeline: {currentTime: 50},
    getAnimations: () => animations,
    addEventListener(name, fn) {
        assert.equal(name, 'visibilitychange');
        visibility = fn;
    }
};
const window = {
    requestAnimationFrame(fn) { native.set(++next, fn); return next; },
    cancelAnimationFrame(id) { native.delete(id); }
};
vm.runInNewContext(fs.readFileSync(__dirname + '/SoftwareFrames.js', 'utf8'), {
    window, document,
    setTimeout(fn) { return frame = fn; },
    clearTimeout() { frame = null; },
    setInterval(fn) { return refresh = fn; },
    clearInterval() { refresh = null; }
});

const calls = [];
const id = window.requestAnimationFrame(t => calls.push(t));
native.get(id)(34);
native.delete(id);
assert.equal(frame, null);
assert.deepEqual(calls, [34]);

window.requestAnimationFrame(t => {
    calls.push(t);
    window.cancelAnimationFrame(drop);
    window.requestAnimationFrame(next => calls.push(next));
});
const drop = window.requestAnimationFrame(() => calls.push('cancelled'));
const lateNative = native.get(drop);
frame();
lateNative(51);
assert.deepEqual(calls, [34, 50]);
document.hidden = true;
visibility();
assert.equal(frame, null);
assert.equal(refresh, null);
document.hidden = false;
document.timeline.currentTime = 200;
visibility();
frame();
assert.deepEqual(calls, [34, 50, 200]);
assert.equal(native.size, 0);

const held = {
    timeline: document.timeline, playState: 'running', pending: true,
    playbackRate: 2, startTime: null, currentTime: 20
};
let finished = 0;
const elapsed = {
    timeline: document.timeline, playState: 'finished', pending: false,
    playbackRate: 1, startTime: 0, currentTime: 200,
    effect: {getComputedTiming: () => ({endTime: 200})},
    finish() { finished++; this.currentTime = 200; }
};
animations.push(held, elapsed, {...held, playState: 'paused'}, {...held, timeline: {}});
refresh();
assert.equal(held.startTime, null);
assert.equal(finished, 0);
document.timeline.currentTime = 380;
elapsed.currentTime = 380;
refresh();
refresh();
assert.equal(held.startTime, 190);
assert.equal(finished, 1);
assert.equal(animations[2].startTime, null);
assert.equal(animations[3].startTime, null);
console.log('PASS delivery, cancellation, visibility and elapsed animation timing');
