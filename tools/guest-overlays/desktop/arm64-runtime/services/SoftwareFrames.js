// SPDX-License-Identifier: GPL-3.0-or-later
// A software snapshot can paint without a remote layer display refresh.
// Keep native delivery when available, and give stalled visible documents
// a slower fallback clock. Never synthesize a click or change page styles.
// https://html.spec.whatwg.org/multipage/imagebitmap-and-animations.html#run-the-animation-frame-callbacks
(() => {
    const request = window.requestAnimationFrame.bind(window);
    const cancel = window.cancelAnimationFrame.bind(window);
    const callbacks = new Map();
    let timer = null;
    function schedule() {
        if (timer === null && callbacks.size && !document.hidden)
            timer = setTimeout(tick, 67);
    }
    function clear() {
        clearTimeout(timer);
        timer = null;
    }
    function tick() {
        clear();
        if (document.hidden) return;
        const now = document.timeline.currentTime ?? performance.now();
        // Nested requests belong to the next frame. An earlier callback
        // can still cancel a later callback in this batch.
        for (const id of [...callbacks.keys()]) {
            const cb = callbacks.get(id);
            if (!cb) continue;
            callbacks.delete(id);
            cancel(id);
            try { cb.call(window, now); }
            catch (e) { setTimeout(() => { throw e; }, 0); }
        }
        schedule();
    }
    window.requestAnimationFrame = function(callback) {
        if (typeof callback !== 'function') return request(callback);
        const id = request(timestamp => {
            if (!callbacks.delete(id)) return;
            if (!callbacks.size) clear();
            callback.call(window, timestamp);
        });
        callbacks.set(id, callback);
        schedule();
        return id;
    };
    window.cancelAnimationFrame = function(id) {
        const handle = id >>> 0;
        cancel(handle);
        callbacks.delete(handle);
        if (!callbacks.size) clear();
    };

    // https://www.w3.org/TR/web-animations-1/#setting-the-start-time-of-an-animation
    // https://www.w3.org/TR/web-animations-1/#finishing-an-animation
    // A missed compositor commit can leave a play task pending, or let
    // currentTime run past the end without applying the final keyframe.
    let pending = new WeakMap();
    function refresh() {
        const now = document.timeline.currentTime;
        if (document.hidden || typeof now !== 'number') return;
        for (const a of document.getAnimations()) {
            if (a.timeline !== document.timeline || a.playbackRate <= 0 ||
                typeof a.currentTime !== 'number') continue;
            if (a.playState === 'running' && a.pending && a.startTime === null) {
                const before = pending.get(a);
                if (!before || before.hold !== a.currentTime) {
                    pending.set(a, {time: now, hold: a.currentTime});
                } else if (now - before.time >= 150) {
                    a.startTime = before.time - before.hold / a.playbackRate;
                    pending.delete(a);
                }
                continue;
            }
            pending.delete(a);
            if (a.pending || a.playState !== 'finished') continue;
            const end = a.effect?.getComputedTiming().endTime;
            if (Number.isFinite(end) && a.currentTime > end + 100) a.finish();
        }
    }
    let watch = null;
    function visibility() {
        if (document.hidden) {
            clear();
            clearInterval(watch);
            watch = null;
            pending = new WeakMap();
        } else {
            schedule();
            if (watch === null) watch = setInterval(refresh, 120);
        }
    }
    document.addEventListener('visibilitychange', visibility);
    visibility();
})();
