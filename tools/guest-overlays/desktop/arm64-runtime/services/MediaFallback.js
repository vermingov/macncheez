// SPDX-License-Identifier: GPL-3.0-or-later
// For WebKit builds compiled without HTML media. A failed src load reports
// MEDIA_ERR_SRC_NOT_SUPPORTED and rejects play promises after the error event.
// https://html.spec.whatwg.org/multipage/media.html#dedicated-media-source-failure-steps
(() => {
    if (typeof document.createElement('video').play === 'function') return;

    function prepare(node) {
        if (node.namespaceURI !== 'http://www.w3.org/1999/xhtml' ||
            (node.localName !== 'video' && node.localName !== 'audio') || 'play' in node) return node;

        let error = null, timer, source = null;
        const pending = [];

        function abort() {
            for (const fail of pending.splice(0)) fail(new DOMException('Playback cancelled', 'AbortError'));
        }

        function unsupported() {
            return new DOMException('Unsupported media source', 'NotSupportedError');
        }

        function load() {
            clearTimeout(timer);
            abort();
            source = node.getAttribute('src');
            error = null;
            if (source === null) return;
            timer = setTimeout(() => {
                const current = timer;
                node.dispatchEvent(new Event('loadstart'));
                if (current !== timer || source !== node.getAttribute('src')) return;
                error = Object.freeze({code: 4, MEDIA_ERR_SRC_NOT_SUPPORTED: 4, message: 'Unsupported media source'});
                const requests = pending.splice(0);
                node.dispatchEvent(new Event('error'));
                for (const fail of requests) fail(unsupported());
            }, 0);
        }

        function changed() {
            if (node.getAttribute('src') !== source) load();
        }

        function play() {
            changed();
            if (error) return Promise.reject(unsupported());
            return new Promise((_, fail) => pending.push(fail));
        }

        function src() {
            const value = node.getAttribute('src');
            if (value === null) return '';
            try { return new URL(value, node.baseURI).href; }
            catch { return value; }
        }

        const method = value => ({value, configurable: true, writable: true});
        Object.defineProperties(node, {
            src: {get: src, set(value) { node.setAttribute('src', value); load(); }, configurable: true},
            error: {get: () => error, configurable: true},
            networkState: {get: () => error ? 3 : source === null ? 0 : 2, configurable: true},
            readyState: {get: () => 0, configurable: true},
            paused: {get: () => true, configurable: true},
            load: method(load),
            play: method(play),
            pause: method(abort),
            canPlayType: method(() => '')
        });
        new MutationObserver(changed).observe(node, {attributes: true, attributeFilter: ['src']});
        changed();
        return node;
    }

    // Synchronous script creation, plus elements parsed from markup.
    for (const key of ['createElement', 'createElementNS']) {
        const create = Document.prototype[key];
        Document.prototype[key] = function(...args) { return prepare(Reflect.apply(create, this, args)); };
    }
    new MutationObserver(records => {
        for (const change of records) for (const node of change.addedNodes) {
            if (node.nodeType !== 1) continue;
            prepare(node);
            if (node.firstElementChild) node.querySelectorAll('audio,video').forEach(prepare);
        }
    }).observe(document, {subtree: true, childList: true});
})();
